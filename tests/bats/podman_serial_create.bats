#!/usr/bin/env bats
#
# Older rootless podman breaks the ID mapping of containers that are created at the
# same time, so with podman the installer creates them one service at a time before
# "docker compose up". podman-create.yml is run as it is, under ansible-playbook,
# with a docker stub that writes down what it is asked to do.

function setup() {
    load "$HOME/shell-testing/test_helper/bats-support/load"
    load "$HOME/shell-testing/test_helper/bats-assert/load"

    if ! command -v ansible-playbook >/dev/null 2>&1; then
        skip "ansible-playbook is not available"
    fi

    T="$(mktemp -d "${BATS_TEST_TMPDIR:-/tmp}/serial.XXXXXX")"
    CALLS="$T/calls"
    : >"$CALLS"
    cat >"$T/docker" <<STUB
#!/usr/bin/env bash
# Drop "--host <socket>": every call has it.
shift 2
printf '%s\n' "\$*" >>"$CALLS"
case "\$*" in
    *"config --services") printf 'ovos_messagebus\novos_core\novos_listener\n' ;;
    "ps "*"service=ovos_core") [ -f "$T/leftover" ] && echo 0badc0de || true ;;
    *"up --no-start --no-deps --pull never ovos_core") [ ! -f "$T/create-fails" ] ;;
esac
STUB
    chmod +x "$T/docker"

    python3 - "$PWD/ansible/roles/ovos_containers/tasks/podman-create.yml" "$T/tasks.yml" <<'PY'
import sys, yaml
tasks = yaml.safe_load(open(sys.argv[1]))
# Becoming the installer user needs root: what the tasks run is under test.
for key in ("become", "become_user"):
    tasks[0].pop(key)
yaml.safe_dump(tasks, open(sys.argv[2], "w"), sort_keys=False)
PY
    cat >"$T/play.yml" <<YAML
- hosts: localhost
  gather_facts: false
  tasks:
    - ansible.builtin.import_tasks: $T/tasks.yml
YAML
}

function teardown() {
    if [ -n "${T:-}" ]; then
        rm -rf "$T"
    fi
}

# play <pull policy> <services as a JSON list>
function play() {
    run ansible-playbook -i localhost, -c local "$T/play.yml" -e "{
        \"ovos_containers_docker_binary\": \"$T/docker\",
        \"ovos_containers_docker_host\": \"unix:///nonexistent/podman.sock\",
        \"ovos_containers_docker_timeout\": \"10\",
        \"ovos_containers_compose_project_name\": \"ovos\",
        \"ovos_containers_composition_directory\": \"$T\",
        \"ovos_containers_compose_retries\": 1, \"ovos_containers_compose_retry_delay\": 0,
        \"ovos_containers_docker_pull_policy\": \"$1\",
        \"ovos_containers_podman_create_files\": [\"docker-compose.yml\", \"docker-compose.skills.yml\"],
        \"ovos_containers_podman_create_services\": $2
    }"
}

function creates() {
    grep -F ' up ' "$CALLS" | sed 's/.* up /up /'
}

@test "podman serial create: every service is created by a call of its own" {
    play always '[]'
    assert_success
    run creates
    assert_output "up --no-start --no-deps --pull never ovos_messagebus
up --no-start --no-deps --pull never ovos_core
up --no-start --no-deps --pull never ovos_listener"
}

@test "podman serial create: compose gets the project and the files of the up that follows" {
    play always '[]'
    assert_success
    run grep -F "ovos_listener" "$CALLS"
    assert_line "compose --project-name ovos --project-directory $T --file $T/docker-compose.yml --file $T/docker-compose.skills.yml up --no-start --no-deps --pull never ovos_listener"
}

@test "podman serial create: images are pulled before the first container is created" {
    play always '[]'
    assert_success
    run awk '/ pull$/ { print "pull" } / up / { print "create"; exit }' "$CALLS"
    assert_output "pull
create"
}

@test "podman serial create: the missing pull policy is passed on" {
    play missing '[]'
    assert_success
    run grep -E ' pull --policy missing$' "$CALLS"
    assert_success
}

@test "podman serial create: the never pull policy pulls nothing" {
    play never '[]'
    assert_success
    run grep -F ' pull' "$CALLS"
    assert_failure
}

@test "podman serial create: named services are the only ones pulled and created" {
    play always '["ovos_skill_homeassistant"]'
    assert_success
    run grep -E ' pull ovos_skill_homeassistant$' "$CALLS"
    assert_success
    run creates
    assert_output "up --no-start --no-deps --pull never ovos_skill_homeassistant"
    run grep -F "config --services" "$CALLS"
    assert_failure
}

@test "podman serial create: a container that was never started is removed first" {
    : >"$T/leftover"
    play always '[]'
    assert_success
    run grep -E '^rm ' "$CALLS"
    assert_output "rm 0badc0de"
    run awk '/^rm / { print "remove" } / up / { print "create"; exit }' "$CALLS"
    assert_output "remove
create"
}

@test "podman serial create: only never-started containers of this project are looked for" {
    play always '[]'
    assert_success
    run grep -E '^ps ' "$CALLS"
    assert_output "ps --all --quiet --filter status=created --filter label=com.docker.compose.project=ovos --filter label=com.docker.compose.service=ovos_messagebus
ps --all --quiet --filter status=created --filter label=com.docker.compose.project=ovos --filter label=com.docker.compose.service=ovos_core
ps --all --quiet --filter status=created --filter label=com.docker.compose.project=ovos --filter label=com.docker.compose.service=ovos_listener"
}

@test "podman serial create: nothing is removed when there is no leftover" {
    play always '[]'
    assert_success
    run grep -E '^rm ' "$CALLS"
    assert_failure
}

@test "podman serial create: a container that cannot be created fails the install" {
    : >"$T/create-fails"
    play always '[]'
    assert_failure
}

@test "podman serial create: each compose up is preceded by it, and does not pull again" {
    run python3 - "$PWD/ansible/roles/ovos_containers/tasks/composer.yml" <<'PY'
import sys, yaml
tasks = yaml.safe_load(open(sys.argv[1]))
ups = 0
for index, task in enumerate(tasks):
    module = task.get("community.docker.docker_compose_v2")
    if not module or module.get("state", "present") != "present":
        continue
    ups += 1
    before = tasks[index - 1]
    assert before.get("ansible.builtin.include_tasks") == "podman-create.yml", task["name"]
    assert "ovos_containers_runtime_selected == 'podman'" in str(before["when"]), task["name"]
    assert module["pull"] == "{{ ovos_containers_compose_up_pull_policy }}", task["name"]
assert ups == 3, ups
PY
    assert_success
}

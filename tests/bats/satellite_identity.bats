#!/usr/bin/env bats
#
# hivemind-bus-client 1.3.0a1 and later write the shared _identity.json only with
# "hivemind-client --shared set-identity", and refuse the bare command when the file
# does not exist. Older releases (what testing resolves) have no --shared. The tasks
# that write the identity of a satellite are run as they are, under ansible-playbook,
# with a hivemind-client stub that behaves like one or the other.

function setup() {
    load "$HOME/shell-testing/test_helper/bats-support/load"
    load "$HOME/shell-testing/test_helper/bats-assert/load"

    if ! command -v ansible-playbook >/dev/null 2>&1; then
        skip "ansible-playbook is not available"
    fi

    # bats removes BATS_TEST_TMPDIR itself
    T="$BATS_TEST_TMPDIR"
    CALLS="$T/calls"
    : >"$CALLS"
    mkdir -p "$T/venv/bin"
}

# client <new|old>: a hivemind-client that writes down how set-identity was called
function client() {
    local help="Usage: hivemind-client" check
    if [ "$1" = new ]; then
        help="Usage: hivemind-client [--app TEXT] [--shared]"
        check='[ "$1" = --shared ] || { echo "refusing to create the shared file" >&2; exit 1; }'
    else
        check='[ "$1" != --shared ] || { echo "No such option: --shared" >&2; exit 2; }'
    fi
    cat >"$T/venv/bin/hivemind-client" <<STUB
#!/bin/sh
if [ "\$1" = --help ]; then
    echo "$help"
    exit 0
fi
$check
echo "\$*" >>"$CALLS"
STUB
    chmod +x "$T/venv/bin/hivemind-client"
}

# play <task file, relative to ansible/roles>
function play() {
    python3 - "$PWD/ansible/roles/$1" "$T/tasks.yml" "$T/venv/bin" <<'PY'
import sys, yaml

names = ("Check whether hivemind-client has --shared", "Generate _identity.json")
tasks = [t for t in yaml.safe_load(open(sys.argv[1])) if t.get("name") in names]
for task in tasks:
    # Becoming the installer user needs root, and there is no container to exec
    # into: what the tasks run is under test.
    task.pop("become", None)
    task.pop("become_user", None)
    exec_args = task.pop("community.docker.docker_container_exec", None)
    if exec_args:
        task["ansible.builtin.command"] = {"cmd": exec_args["command"]}
        task["environment"] = {"PATH": sys.argv[3]}
yaml.safe_dump(tasks, open(sys.argv[2], "w"), sort_keys=False)
PY
    cat >"$T/play.yml" <<YAML
- hosts: localhost
  gather_facts: false
  tasks:
    - ansible.builtin.import_tasks: $T/tasks.yml
YAML
    run ansible-playbook -i localhost, -c local "$T/play.yml" -e "{
        \"ovos_installer_profile\": \"satellite\",
        \"ovos_installer_user\": \"nobody\",
        \"ovos_installer_satellite_key\": \"a-key\",
        \"ovos_installer_satellite_password\": \"a-password\",
        \"ovos_installer_listener_host\": \"hub.example.org\",
        \"ovos_installer_listener_port\": 5678,
        \"ovos_installer_site_id\": \"kitchen\",
        \"ovos_virtualenv_path\": \"$T/venv\",
        \"ovos_containers_container_hivemind_cli\": \"hivemind_cli\"
    }"
}

args="set-identity --key a-key --password a-password --host hub.example.org --port 5678 --siteid kitchen"

@test "satellite identity: a virtualenv install passes --shared to a client that has it" {
    client new
    play ovos_virtualenv/tasks/venv.yml
    assert_success
    run cat "$CALLS"
    assert_output "--shared $args"
}

@test "satellite identity: a virtualenv install leaves --shared out for an older client" {
    client old
    play ovos_virtualenv/tasks/venv.yml
    assert_success
    run cat "$CALLS"
    assert_output "$args"
}

@test "satellite identity: a containers install passes --shared to a client that has it" {
    client new
    play ovos_containers/tasks/composer.yml
    assert_success
    run cat "$CALLS"
    assert_output "--shared $args"
}

@test "satellite identity: a containers install leaves --shared out for an older client" {
    client old
    play ovos_containers/tasks/composer.yml
    assert_success
    run cat "$CALLS"
    assert_output "$args"
}

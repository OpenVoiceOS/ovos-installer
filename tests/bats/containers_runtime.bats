#!/usr/bin/env bats
#
# The containers role picks Docker or rootless podman. These run the real tasks of
# ansible/roles/ovos_containers/tasks/runtime-select.yml and runtime.yml against
# stand-ins for the docker and podman commands, so what is checked is the decision
# the installer makes on a host, not the text of the YAML.

function setup() {
    load "$HOME/shell-testing/test_helper/bats-support/load"
    load "$HOME/shell-testing/test_helper/bats-assert/load"

    if ! command -v ansible-playbook >/dev/null 2>&1; then
        skip "ansible-playbook is not available"
    fi

    STUBS="$(mktemp -d)"
    export STUBS
    # docker: DOCKER_VERSION is what "--version" prints, DOCKER_COMPOSE_RC the status
    # of "compose version". With DOCKER_MISSING the command does not exist at all.
    cat >"$STUBS/docker" <<'STUB'
#!/bin/sh
if [ "$1" = "--version" ]; then
    printf '%s\n' "$DOCKER_VERSION"
    [ -n "$DOCKER_STDERR" ] && printf '%s\n' "$DOCKER_STDERR" >&2
    exit 0
fi
if [ "$1" = "compose" ] && [ "$2" = "version" ]; then
    exit "${DOCKER_COMPOSE_RC:-0}"
fi
exit 1
STUB
    printf '#!/bin/sh\nprintf "podman version 5.0.0\\n"\n' >"$STUBS/podman"
    chmod +x "$STUBS/docker" "$STUBS/podman"

    cat >"$STUBS/select.yml" <<'YAML'
- hosts: localhost
  gather_facts: false
  tasks:
    - name: Run the runtime selection
      ansible.builtin.include_role:
        name: ovos_containers
        tasks_from: runtime-select.yml
    - name: Say what it picked
      ansible.builtin.debug:
        msg: "RUNTIME={{ ovos_containers_runtime_selected }} DOCKER_SETUP={{ ovos_containers_docker_setup_required }}"
YAML
    cat >"$STUBS/prepare.yml" <<'YAML'
- hosts: localhost
  gather_facts: false
  tasks:
    - name: Run the runtime selection and the podman preparation
      ansible.builtin.include_role:
        name: ovos_containers
        tasks_from: runtime.yml
YAML
}

function teardown() {
    rm -rf "$STUBS"
}

# select [runtime]: run the selection with the stand-ins; DOCKER_*/NO_PODMAN come from the test.
function select_runtime() {
    local docker="$STUBS/docker" podman="$STUBS/podman"
    [ "${DOCKER_MISSING:-false}" = "true" ] && docker="$STUBS/no-such-docker"
    [ "${PODMAN_MISSING:-false}" = "true" ] && podman="$STUBS/no-such-podman"
    run ansible-playbook "${@:2}" -i localhost, -c local "$STUBS/select.yml" -e "{
        \"ansible_become\": false,
        \"ovos_containers_docker_binary\": \"$docker\",
        \"ovos_containers_podman_binary\": \"$podman\",
        \"ovos_containers_runtime\": \"${1:-auto}\"${EXTRA_VARS:+, $EXTRA_VARS}
    }"
}

@test "containers runtime: a real Docker Engine keeps being used, even with podman installed" {
    DOCKER_VERSION="Docker version 27.3.1, build ce12230" select_runtime
    assert_success
    assert_output --partial "RUNTIME=docker DOCKER_SETUP=False"
}

@test "containers runtime: the podman-docker shim means podman, with no Docker setup" {
    DOCKER_VERSION="podman version 4.9.3" \
        DOCKER_STDERR="Emulate Docker CLI using podman. Create /etc/containers/nodocker to quiet msg." select_runtime
    assert_success
    assert_output --partial "RUNTIME=podman DOCKER_SETUP=False"
}

@test "containers runtime: no docker and podman installed means podman" {
    DOCKER_MISSING=true select_runtime
    assert_success
    assert_output --partial "RUNTIME=podman DOCKER_SETUP=False"
}

@test "containers runtime: neither installed means Docker, and Docker gets installed" {
    DOCKER_MISSING=true PODMAN_MISSING=true select_runtime
    assert_success
    assert_output --partial "RUNTIME=docker DOCKER_SETUP=True"
}

@test "containers runtime: Docker without the compose plugin still gets its setup" {
    DOCKER_VERSION="Docker version 27.3.1" DOCKER_COMPOSE_RC=1 select_runtime
    assert_success
    assert_output --partial "RUNTIME=docker DOCKER_SETUP=True"
}

@test "containers runtime: ovos_containers_runtime=docker over a podman shim stops, there is no Docker Engine behind it" {
    DOCKER_VERSION="Emulate Docker CLI using podman. Create /etc/containers/nodocker to quiet msg." select_runtime docker
    assert_failure
    assert_output --partial "is podman-docker (a podman shim)"
    assert_output --partial "OVOS_INSTALLER_CONTAINER_RUNTIME=podman"
}

@test "containers runtime: ovos_containers_runtime=podman overrides a real Docker Engine" {
    DOCKER_VERSION="Docker version 27.3.1" select_runtime podman
    assert_success
    assert_output --partial "RUNTIME=podman DOCKER_SETUP=False"
}

@test "containers runtime: podman without a working docker compose stops before it changes anything" {
    # The tasks that follow enable lingering and start user units, so this is only run
    # where the check must fail first.
    DOCKER_VERSION="podman version 4.9.3" DOCKER_COMPOSE_RC=1 run ansible-playbook -i localhost, -c local "$STUBS/prepare.yml" -e "{
        \"ansible_become\": false,
        \"ovos_containers_docker_binary\": \"$STUBS/docker\",
        \"ovos_containers_podman_binary\": \"$STUBS/podman\",
        \"ovos_containers_runtime\": \"auto\"
    }"
    assert_failure
    assert_output --partial "Podman is the container runtime, but it cannot be driven here"
    assert_output --partial "does not work"
}

@test "containers runtime: forced podman without podman installed stops with a clear reason" {
    DOCKER_VERSION="Docker version 27.3.1" run ansible-playbook -i localhost, -c local "$STUBS/prepare.yml" -e "{
        \"ansible_become\": false,
        \"ovos_containers_docker_binary\": \"$STUBS/docker\",
        \"ovos_containers_podman_binary\": \"$STUBS/no-such-podman\",
        \"ovos_containers_runtime\": \"podman\"
    }"
    assert_failure
    assert_output --partial "podman: not found"
}

# Who owns the config the containers read, and which socket the uninstall looks for,
# both follow the runtime: the role defaults are templated, so they are evaluated here.
function evaluate_defaults() {
    cat >"$STUBS/defaults.yml" <<'YAML'
- hosts: localhost
  gather_facts: false
  vars_files:
    - "{{ repo }}/ansible/roles/ovos_config/defaults/main.yml"
    - "{{ repo }}/ansible/roles/ovos_containers/defaults/main.yml"
  tasks:
    - name: Say what the defaults resolve to
      ansible.builtin.debug:
        msg: "OWNER={{ ovos_config_container_dir_owner }}:{{ ovos_config_container_dir_group }} SOCKET={{ ovos_containers_docker_socket_path }} HOST={{ ovos_config_messagebus_host }}"
YAML
    run ansible-playbook -i localhost, -c local "$STUBS/defaults.yml" -e "{
        \"repo\": \"$PWD\",
        \"ansible_become\": false,
        \"ovos_installer_uid\": 2345,
        \"ovos_installer_gid\": 2346,
        \"ovos_installer_method\": \"containers\",
        $1
    }"
}

@test "containers runtime: with Docker the config belongs to uid 1000 and the uninstall looks at docker.sock" {
    evaluate_defaults '"ovos_containers_runtime_selected": "docker"'
    assert_success
    assert_output --partial "OWNER=1000:1000"
    assert_output --partial "SOCKET=/var/run/docker.sock"
}

@test "containers runtime: with podman the config belongs to the installer user, whatever its uid" {
    evaluate_defaults '"ovos_containers_runtime_selected": "podman"'
    assert_success
    assert_output --partial "OWNER=2345:2346"
    assert_output --partial "SOCKET=/run/user/2345/podman/podman.sock"
}

@test "containers runtime: an explicit container uid and gid win over both" {
    evaluate_defaults '"ovos_containers_runtime_selected": "podman", "ovos_installer_container_runtime_uid": 4000, "ovos_installer_container_runtime_gid": 4001'
    assert_success
    assert_output --partial "OWNER=4000:4001"
}

# Docker Engine cannot map the installer user onto the image user (uid 1000), so with
# another uid the audio socket is out of reach. The check runs before anything changes.
@test "containers runtime: Docker with a uid other than 1000 warns that the audio is out of reach" {
    DOCKER_VERSION="Docker version 27.3.1, build ce12230" EXTRA_VARS='"ovos_installer_uid": 2345, "ovos_installer_user": "zoé"' select_runtime auto
    assert_success
    assert_output --partial "WARNING: Docker Engine runs the OVOS images as uid 1000"
    assert_output --partial "uid 2345"
    assert_output --partial "OVOS_INSTALLER_CONTAINER_RUNTIME=podman"
    assert_output --partial " RUNTIME=docker DOCKER_SETUP"
}

@test "containers runtime: the uid check stops the install when asked to" {
    DOCKER_VERSION="Docker version 27.3.1, build ce12230" EXTRA_VARS='"ovos_installer_uid": 2345, "ovos_installer_container_docker_uid_strict": true' select_runtime auto
    assert_failure
    assert_output --partial "Docker Engine runs the OVOS images as uid 1000"
}

@test "containers runtime: Docker with uid 1000 is fine" {
    DOCKER_VERSION="Docker version 27.3.1, build ce12230" EXTRA_VARS='"ovos_installer_uid": 1000' select_runtime auto
    assert_success
    assert_output --partial " RUNTIME=docker DOCKER_SETUP"
}

@test "containers runtime: podman with a uid other than 1000 is fine, that is what the mapping is for" {
    DOCKER_VERSION="Emulate Docker CLI using podman. Create /etc/containers/nodocker to quiet msg." EXTRA_VARS='"ovos_installer_uid": 2345' select_runtime auto
    assert_success
    assert_output --partial " RUNTIME=podman DOCKER_SETUP"
}

@test "containers runtime: Docker with another uid is fine for the server profile, which has no audio" {
    DOCKER_VERSION="Docker version 27.3.1, build ce12230" EXTRA_VARS='"ovos_installer_uid": 2345, "ovos_installer_profile": "server", "ovos_installer_container_docker_uid_strict": true' select_runtime auto
    assert_success
    assert_output --partial " RUNTIME=docker DOCKER_SETUP"
    refute_output --partial "Docker Engine runs the OVOS images"
}

@test "containers runtime: an uninstall is never stopped by the uid check" {
    DOCKER_VERSION="Docker version 27.3.1, build ce12230" EXTRA_VARS='"ovos_installer_uid": 2345, "ovos_installer_is_cleaning": true, "ovos_installer_container_docker_uid_strict": true' select_runtime auto
    assert_success
}

# The reason for the warning, on a real Docker Engine (the CI runners have one, and run as
# uid 1001): the image user cannot open a 0700 directory of another user, which is what
# /run/user/<uid>/pulse is. Skipped where docker is missing, only a podman shim, or the
# host user is uid 1000.
@test "containers runtime: on a real Docker Engine, uid 1000 cannot open another user's 0700 directory" {
    command -v docker >/dev/null 2>&1 || skip "docker is not installed"
    docker --version 2>&1 | grep -qi podman && skip "docker is a podman shim"
    docker info >/dev/null 2>&1 || skip "the Docker daemon is not reachable"
    [ "$(id -u)" != "1000" ] || skip "the host user is uid 1000"

    local dir
    dir="$(mktemp -d)"
    chmod 0700 "$dir"
    # busybox is small; --pull=missing keeps a rerun offline-friendly.
    run docker run --rm --pull=missing --user 1000:1000 -v "$dir:/d:ro" busybox ls /d
    rm -rf "$dir"
    assert_failure
    assert_output --partial "Permission denied"
}

# run_tasks FILE JSON: play one task file of the role with these variables.
function run_tasks() {
    cat >"$STUBS/one.yml" <<YAML
- hosts: localhost
  gather_facts: false
  tasks:
    - name: Run the task file
      ansible.builtin.include_role:
        name: ovos_containers
        tasks_from: $1
    - name: Say what it decided
      ansible.builtin.debug:
        msg: "{{ $2 }}"
YAML
    run ansible-playbook -i localhost, -c local "$STUBS/one.yml" -e "{\"ansible_become\": false, $3}"
}

# After a reboot the user manager runs podman-restart.service. Podman 4.3 to 5.7 ship it
# with "--filter restart-policy=always", which skips the unless-stopped of the compose
# files; 5.8 and later use should-start-on-boot, which covers both.
@test "containers runtime: the podman 4.x and 5.0-5.7 restart unit needs a drop-in" {
    run_tasks podman-restart-decide.yml ovos_containers_podman_restart_dropin_required \
        '"ovos_containers_podman_restart_unit": "[Service]\nExecStart=/usr/bin/podman start --all --filter restart-policy=always\n"'
    assert_success
    assert_output --regexp "msg: true([^a-z0-9]|$)"
}

@test "containers runtime: the podman 5.8 restart unit already brings unless-stopped back" {
    run_tasks podman-restart-decide.yml ovos_containers_podman_restart_dropin_required \
        '"ovos_containers_podman_restart_unit": "[Service]\nExecStart=/usr/bin/podman start --all --filter should-start-on-boot=true\n"'
    assert_success
    assert_output --regexp "msg: false([^a-z0-9]|$)"
}

@test "containers runtime: a missing restart unit stops the install with the reason" {
    run_tasks podman-restart-decide.yml ovos_containers_podman_restart_dropin_required \
        '"ovos_containers_podman_restart_unit": "", "ovos_installer_user": "zoé"'
    assert_failure
    assert_output --partial "podman-restart.service is not installed for user zoé"
}

# A container started by rootless podman cannot lower its OOM score below the one of the
# user's systemd manager, so the message bus gets that score instead of -500.
@test "containers runtime: the message bus takes the OOM score of the user's manager under rootless podman" {
    run_tasks podman-oom-decide.yml ovos_containers_podman_oom_score_adj \
        '"ovos_containers_user_manager_oom_score_adj": "200\n"'
    assert_success
    assert_output --regexp "msg: 200([^a-z0-9]|$)"
}

@test "containers runtime: a manager score below -500 keeps -500, and an unreadable one means 0" {
    run_tasks podman-oom-decide.yml ovos_containers_podman_oom_score_adj \
        '"ovos_containers_user_manager_oom_score_adj": "-900"'
    assert_success
    assert_output --regexp "msg: -500([^a-z0-9]|$)"

    run_tasks podman-oom-decide.yml ovos_containers_podman_oom_score_adj '"unused": 1'
    assert_success
    assert_output --regexp "msg: 0([^a-z0-9]|$)"
}

@test "containers runtime: the message bus listens on every interface for containers unless told otherwise" {
    evaluate_defaults '"ovos_containers_runtime_selected": "podman"'
    assert_success
    assert_output --partial "HOST=0.0.0.0"

    evaluate_defaults '"ovos_containers_runtime_selected": "podman", "ovos_installer_messagebus_host": "127.0.0.1"'
    assert_success
    assert_output --partial "HOST=127.0.0.1"

    evaluate_defaults '"ovos_installer_method": "virtualenv"'
    assert_success
    assert_output --partial "HOST=127.0.0.1"
}

# --check skips "command" tasks unless they say otherwise; a skipped probe reads as rc=0
# with no output, which made a podman shim look like Docker.
@test "containers runtime: the selection is the same under --check" {
    DOCKER_VERSION="Emulate Docker CLI using podman. Create /etc/containers/nodocker to quiet msg." \
        EXTRA_VARS='"ovos_installer_uid": 2345' select_runtime auto --check
    assert_success
    assert_output --partial " RUNTIME=podman DOCKER_SETUP"
}

@test "containers runtime: under --check the Docker modules still point at the podman socket" {
    cat >"$STUBS/check.yml" <<'YAML'
- hosts: localhost
  gather_facts: false
  tasks:
    - name: Run the runtime selection and the podman preparation
      ansible.builtin.include_role:
        name: ovos_containers
        tasks_from: runtime.yml
    - name: Say where the Docker modules go
      ansible.builtin.debug:
        msg: "HOST={{ ovos_containers_docker_host }}"
YAML
    DOCKER_VERSION="Emulate Docker CLI using podman. Create /etc/containers/nodocker to quiet msg." \
        run ansible-playbook --check -i localhost, -c local "$STUBS/check.yml" -e "{
        \"ansible_become\": false,
        \"ovos_containers_docker_binary\": \"$STUBS/docker\",
        \"ovos_containers_podman_binary\": \"$STUBS/podman\",
        \"ovos_containers_xdg_runtime_dir\": \"/run/user/2345\"
    }"
    assert_success
    assert_output --partial "HOST=unix:///run/user/2345/podman/podman.sock"
}

# The pinned ovos-docker release may predate the explicit mapping: the installer writes it.
@test "containers runtime: podman gets the host user mapped onto the image user in every compose file" {
    mkdir -p "$STUBS/compose"
    printf 'x-podman: &podman\n  userns_mode: keep-id\n  init: true\nx-hardened: &hardened\n    userns_mode: keep-id\n' >"$STUBS/compose/docker-compose.yml"
    printf 'services:\n  a:\n    userns_mode: host\n    image: x\n' >"$STUBS/compose/docker-compose.skills.yml"
    # shellcheck disable=SC2016
    printf 'x-podman: &podman\n  userns_mode: "keep-id:uid=${OVOS_USER_UID:-1000},gid=${OVOS_USER_GID:-1000}"\n' >"$STUBS/compose/docker-compose.server.yml"
    printf 'userns_mode: keep-id\n' >"$STUBS/compose/notes.yml"

    run_tasks podman-userns.yml ovos_containers_userns_files.files '"ovos_containers_composition_directory": "'"$STUBS"'/compose"'
    assert_success

    # shellcheck disable=SC2016
    run grep -c 'userns_mode: "keep-id:uid=${OVOS_USER_UID:-1000},gid=${OVOS_USER_GID:-1000}"' "$STUBS/compose/docker-compose.yml"
    assert_output "2"
    run grep -c "keep-id$" "$STUBS/compose/docker-compose.yml"
    assert_output "0"
    run grep -F "userns_mode: host" "$STUBS/compose/docker-compose.skills.yml"
    assert_success
    run grep -F "userns_mode: keep-id" "$STUBS/compose/notes.yml"
    assert_success

    # A second run changes nothing.
    run_tasks podman-userns.yml ovos_containers_userns_files.files '"ovos_containers_composition_directory": "'"$STUBS"'/compose"'
    assert_success
    assert_output --regexp "changed=0"
}

@test "containers runtime: rootless podman needs lingering, a live bus is not enough" {
    printf '#!/bin/sh\necho no\n' >"$STUBS/loginctl"
    chmod +x "$STUBS/loginctl"
    run_tasks podman-linger.yml ovos_containers_linger_state.stat.exists \
        '"ovos_containers_loginctl_binary": "'"$STUBS"'/loginctl", "ovos_containers_linger_path": "'"$STUBS"'/no-such-linger-file", "ovos_installer_user": "zoé"'
    assert_failure
    assert_output --partial "Lingering is not enabled for user zoé"

    : >"$STUBS/linger-zoe"
    run_tasks podman-linger.yml ovos_containers_linger_state.stat.exists \
        '"ovos_containers_linger_path": "'"$STUBS"'/linger-zoe"'
    assert_success
}

# systemd names the linger file "zo\303\251" for zoé, so the plain path does not exist.
@test "containers runtime: lingering that logind reports counts, whatever the file is called" {
    printf '#!/bin/sh\necho yes\n' >"$STUBS/loginctl"
    chmod +x "$STUBS/loginctl"
    run_tasks podman-linger.yml "'done'" \
        '"ovos_containers_loginctl_binary": "'"$STUBS"'/loginctl", "ovos_containers_linger_path": "'"$STUBS"'/no-such-linger-file", "ovos_installer_user": "zoé"'
    assert_success
}

# A compose file checked out by git, patched the way podman-userns.yml patches it.
function patched_repo() {
    local repo="$STUBS/work/ovos-docker"
    mkdir -p "$repo"
    printf 'services:\n  bus:\n    image: bus\n    userns_mode: keep-id\n' >"$repo/docker-compose.yml"
    git -C "$repo" init -q
    git -C "$repo" add .
    git -C "$repo" -c user.name=test -c user.email=test@example.invalid commit -qm init
    # shellcheck disable=SC2016 # the variables are for compose to expand
    printf 'services:\n  bus:\n    image: %s\n    userns_mode: "keep-id:uid=${OVOS_USER_UID:-1000},gid=${OVOS_USER_GID:-1000}"\n' "$1" >"$repo/docker-compose.yml"
}

@test "containers runtime: the installer's own compose patch may be discarded" {
    patched_repo bus
    run_tasks podman-repo-guard.yml "'EDITED=' ~ (ovos_containers_repo_operator_edited | join(',')) ~ '.'" \
        '"ovos_containers_working_directory": "'"$STUBS"'/work", "ovos_containers_repo_definitions": [{"dest": "ovos-docker", "state": true}]'
    assert_success
    assert_output --partial "EDITED=."
}

@test "containers runtime: an operator's edit to a compose file is not discarded" {
    patched_repo my-own-bus
    run_tasks podman-repo-guard.yml "'EDITED=' ~ (ovos_containers_repo_operator_edited | join(',')) ~ '.'" \
        '"ovos_containers_working_directory": "'"$STUBS"'/work", "ovos_containers_repo_definitions": [{"dest": "ovos-docker", "state": true}]'
    assert_success
    assert_output --partial "EDITED=ovos-docker."
}

@test "containers runtime: a user mapping the operator chose is not discarded" {
    patched_repo bus
    local file="$STUBS/work/ovos-docker/docker-compose.yml"
    printf 'services:\n  bus:\n    image: bus\n    userns_mode: "keep-id:uid=2000"\n' >"$file"
    run_tasks podman-repo-guard.yml "'EDITED=' ~ (ovos_containers_repo_operator_edited | join(',')) ~ '.'" \
        '"ovos_containers_working_directory": "'"$STUBS"'/work", "ovos_containers_repo_definitions": [{"dest": "ovos-docker", "state": true}]'
    assert_success
    assert_output --partial "EDITED=ovos-docker."
}

@test "containers runtime: a mode change by the operator is not discarded" {
    patched_repo bus
    git -C "$STUBS/work/ovos-docker" config core.fileMode true
    chmod +x "$STUBS/work/ovos-docker/docker-compose.yml"
    run_tasks podman-repo-guard.yml "'EDITED=' ~ (ovos_containers_repo_operator_edited | join(',')) ~ '.'" \
        '"ovos_containers_working_directory": "'"$STUBS"'/work", "ovos_containers_repo_definitions": [{"dest": "ovos-docker", "state": true}]'
    assert_success
    assert_output --partial "EDITED=ovos-docker."
}

# Removing a network disconnects the containers on it, a user's own STT server included.
@test "containers runtime: the uninstall keeps a network that a kept container uses" {
    local role="$BATS_TEST_DIRNAME/../../ansible/roles/ovos_containers"
    awk '/^- name: Select networks and volumes to remove/{on=1; print; next} on && /^- name:/{exit} on' \
        "$role/tasks/uninstall.yml" >"$STUBS/select-networks.yml"
    cat >"$STUBS/networks.yml" <<YAML
- hosts: localhost
  gather_facts: false
  vars:
    ovos_containers_uninstall_project_names: [ovos]
    ovos_containers_uninstall_compose_project_label: com.docker.compose.project
    ovos_containers_uninstall_name_excludes: [ovos_stt]
    ovos_containers_uninstall_volume_exceptions: []
    ovos_containers_uninstall_target_ids: [bus]
    ovos_containers_host_info:
      containers:
        - {Id: bus, NetworkSettings: {Networks: {ovos_internal: {}}}}
        - {Id: stt, NetworkSettings: {Networks: {ovos_default: {}}}}
      networks:
        - {Name: ovos_default, Labels: {com.docker.compose.project: ovos}}
        - {Name: ovos_internal, Labels: {com.docker.compose.project: ovos}}
      volumes: []
  tasks:
    - name: Run the selection
      ansible.builtin.import_tasks: select-networks.yml
    - name: Say what it picked
      ansible.builtin.debug:
        msg: "REMOVE={{ ovos_containers_uninstall_target_networks | join(',') }}."
YAML
    run ansible-playbook -i localhost, -c local "$STUBS/networks.yml"
    assert_success
    assert_output --partial "REMOVE=ovos_internal."
}

# "systemctl --user cat" prints the vendor unit and then every drop-in, ours included:
# only the vendor text says whether the drop-in is still needed.
@test "containers runtime: our own drop-in does not hide that the vendor unit needs it" {
    local unit
    unit="[Service]\nExecStart=/usr/bin/podman start --all --filter restart-policy=always\n# /home/zoé/.config/systemd/user/podman-restart.service.d/10-ovos-unless-stopped.conf\n[Service]\nExecStart=\nExecStart=/usr/bin/podman start --all --filter restart-policy=unless-stopped\n"
    run_tasks podman-restart-decide.yml ovos_containers_podman_restart_dropin_required \
        "\"ovos_containers_podman_restart_unit\": \"$unit\""
    assert_success
    assert_output --regexp "msg: true([^a-z0-9]|$)"
}

@test "containers runtime: once the vendor unit covers unless-stopped the drop-in is not needed, whatever is left of it" {
    local unit
    unit="[Service]\nExecStart=/usr/bin/podman start --all --filter should-start-on-boot=true\n# /home/zoé/.config/systemd/user/podman-restart.service.d/10-ovos-unless-stopped.conf\n[Service]\nExecStart=\nExecStart=/usr/bin/podman start --all --filter restart-policy=unless-stopped\n"
    run_tasks podman-restart-decide.yml ovos_containers_podman_restart_dropin_required \
        "\"ovos_containers_podman_restart_unit\": \"$unit\""
    assert_success
    assert_output --regexp "msg: false([^a-z0-9]|$)"
}

@test "containers runtime: the message bus address is the wildcard or the loopback, the healthcheck probes localhost" {
    run_ovos_config_tasks() {
        cat >"$STUBS/cfg.yml" <<'YAML'
- hosts: localhost
  gather_facts: false
  vars_files:
    - "{{ repo }}/ansible/roles/ovos_config/defaults/main.yml"
  tasks:
    - name: Run the address assert
      ansible.builtin.include_role:
        name: ovos_config
        tasks_from: assert-messagebus.yml
YAML
        run ansible-playbook -i localhost, -c local "$STUBS/cfg.yml" -e "{\"repo\": \"$PWD\", \"ansible_become\": false, \"ovos_installer_method\": \"containers\", $1}"
    }

    run_ovos_config_tasks '"ovos_installer_messagebus_host": "127.0.0.1"'
    assert_success
    run_ovos_config_tasks '"ovos_installer_x": 1'
    assert_success
    run_ovos_config_tasks '"ovos_installer_messagebus_host": "192.168.1.20"'
    assert_failure
    assert_output --partial "must be 0.0.0.0 (every interface) or 127.0.0.1"
}

# podman stops with "path ~/.config exists and it is not owned by the current user" when
# that directory is root's (or another uid's). The installer creates ~/.config/systemd/user
# as root, so it gives the directories back. Here the user is the one running the test, so
# what is checked is that every directory exists, is the user's and keeps its files.
@test "containers runtime: the installer user gets the directories podman looks in, and keeps what is inside" {
    local home="$STUBS/home"
    mkdir -p "$home/.config" "$home/.local/share"
    chmod 0700 "$home/.local" "$home/.local/share"
    printf 'keep\n' >"$home/.config/mine.conf"

    run_tasks podman-home-ownership.yml "'done'" \
        '"ovos_installer_user": "'"$(id -un)"'", "ovos_installer_group": "'"$(id -gn)"'", "ovos_installer_user_home": "'"$home"'"'
    assert_success

    for dir in .config .config/systemd .config/systemd/user .local .local/share; do
        [ -d "$home/$dir" ]
        [ "$(stat -c %u "$home/$dir" 2>/dev/null || stat -f %u "$home/$dir")" = "$(id -u)" ]
    done
    run cat "$home/.config/mine.conf"
    assert_output "keep"
    # A private ~/.local stays private: the task changes owners, not modes.
    [ "$(stat -c %a "$home/.local" 2>/dev/null || stat -f %Lp "$home/.local")" = "700" ]
    [ "$(stat -c %a "$home/.local/share" 2>/dev/null || stat -f %Lp "$home/.local/share")" = "700" ]
}

# Rootless podman pulls through a temporary directory as the user (/var/tmp by default, or
# what containers.conf image_copy_tmp_dir says): one that is not usable makes every
# pull fail. Found on a hardened host that needed "chmod 1777 /var/tmp". The directory is the
# one "podman info" reports; TMPFAKE is the stand-in's answer.
function tmp_check() {
    cat >"$STUBS/podman-tmp" <<'STUB'
#!/bin/sh
[ "$1" = "info" ] && [ -n "$TMPDIR" ] && printf '%s\n' "$TMPDIR" && exit 0
[ "$1" = "info" ] && [ -n "$TMPFAKE" ] && printf '%s\n' "$TMPFAKE" && exit 0
exit "${TMPFAKE_RC:-1}"
STUB
    chmod +x "$STUBS/podman-tmp"
    run_tasks podman-tmp-check.yml "'done'" \
        '"ovos_installer_user": "zoé", "ovos_containers_podman_binary": "'"$STUBS"'/podman-tmp"'"${1:+, $1}"
}

@test "containers runtime: podman stops early, with the fix, when it cannot write to its temporary directory" {
    mkdir -p "$STUBS/vartmp"
    chmod 0555 "$STUBS/vartmp"
    TMPFAKE="$STUBS/vartmp" tmp_check
    chmod 0755 "$STUBS/vartmp"
    if [ "$(id -u)" = "0" ]; then skip "root can write anywhere"; fi
    assert_failure
    assert_output --partial "cannot create files"
    assert_output --partial "chmod 1777"
    assert_output --partial "image_copy_tmp_dir"
    assert_output --partial "$STUBS/vartmp"
}

@test "containers runtime: a writable temporary directory is fine for podman" {
    mkdir -p "$STUBS/vartmp"
    TMPFAKE="$STUBS/vartmp" tmp_check
    assert_success
}

# The directory is the one podman uses, not the installer's default: a /var/tmp that is
# fine does not hide an image_copy_tmp_dir that is not.
@test "containers runtime: the directory checked is the one podman reports" {
    mkdir -p "$STUBS/vartmp" "$STUBS/mine"
    chmod 0555 "$STUBS/mine"
    TMPFAKE="$STUBS/mine" tmp_check '"ovos_containers_podman_image_tmp_dir": "'"$STUBS"'/vartmp"'
    chmod 0755 "$STUBS/mine"
    if [ "$(id -u)" = "0" ]; then skip "root can write anywhere"; fi
    assert_failure
    assert_output --partial "$STUBS/mine"
}

# Images are pulled by podman.service, which does not inherit the TMPDIR of the shell that
# runs the installer; the podman command does, and would name a directory nothing pulls into.
@test "containers runtime: a TMPDIR in the environment does not change the directory checked" {
    mkdir -p "$STUBS/shelltmp" "$STUBS/service"
    chmod 0555 "$STUBS/service"
    TMPDIR="$STUBS/shelltmp" TMPFAKE="$STUBS/service" tmp_check
    chmod 0755 "$STUBS/service"
    if [ "$(id -u)" = "0" ]; then skip "root can write anywhere"; fi
    assert_failure
    assert_output --partial "$STUBS/service"
    refute_output --partial "TMPDIR"
}

@test "containers runtime: without an answer from podman the default directory is checked" {
    mkdir -p "$STUBS/vartmp"
    chmod 0555 "$STUBS/vartmp"
    TMPFAKE_RC=1 tmp_check '"ovos_containers_podman_image_tmp_dir": "'"$STUBS"'/vartmp"'
    chmod 0755 "$STUBS/vartmp"
    if [ "$(id -u)" = "0" ]; then skip "root can write anywhere"; fi
    assert_failure
    assert_output --partial "$STUBS/vartmp"
}

# A writable file, or a directory the user cannot enter, would pass "test -w" alone.
@test "containers runtime: a regular file is not a temporary directory" {
    : >"$STUBS/afile"
    TMPFAKE="$STUBS/afile" tmp_check
    assert_failure
    assert_output --partial "cannot create files"
}

@test "containers runtime: a directory the user cannot enter is not a temporary directory" {
    mkdir -p "$STUBS/noenter"
    chmod 0666 "$STUBS/noenter"
    TMPFAKE="$STUBS/noenter" tmp_check
    chmod 0755 "$STUBS/noenter"
    if [ "$(id -u)" = "0" ]; then skip "root can enter anywhere"; fi
    assert_failure
}

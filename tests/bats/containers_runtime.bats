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
    run ansible-playbook -i localhost, -c local "$STUBS/select.yml" -e "{
        \"ansible_become\": false,
        \"ovos_containers_docker_binary\": \"$docker\",
        \"ovos_containers_podman_binary\": \"$podman\",
        \"ovos_containers_runtime\": \"${1:-auto}\"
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

@test "containers runtime: ovos_containers_runtime=docker overrides the podman shim" {
    DOCKER_VERSION="podman version 4.9.3" select_runtime docker
    assert_success
    assert_output --partial "RUNTIME=docker"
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
        msg: "OWNER={{ ovos_config_container_dir_owner }}:{{ ovos_config_container_dir_group }} SOCKET={{ ovos_containers_docker_socket_path }}"
YAML
    run ansible-playbook -i localhost, -c local "$STUBS/defaults.yml" -e "{
        \"repo\": \"$PWD\",
        \"ansible_become\": false,
        \"ovos_installer_uid\": 2345,
        \"ovos_installer_gid\": 2346,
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

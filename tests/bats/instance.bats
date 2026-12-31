#!/usr/bin/env bats

function setup() {
    load "$HOME/shell-testing/test_helper/bats-support/load"
    load "$HOME/shell-testing/test_helper/bats-assert/load"
    load ../../utils/constants.sh
    load ../../utils/common.sh
    LOG_FILE="$BATS_TEST_TMPDIR/ovos-installer.log"
    RUN_AS_HOME="/home/testuser"
}

@test "function_detect_existing_instance_docker_exists" {
    function uname() {
        if [[ "$1" == "-s" ]]; then
            echo "Linux"
            return 0
        fi
        command uname "$@"
    }
    function docker() {
        # A compose stack the installer deployed carries the project label.
        if [[ "$1" == "ps" ]]; then
            if [[ "$*" == *"label=com.docker.compose.project=ovos"* ]]; then
                echo "ovos-ovos_core-1"
            fi
        fi
    }
    export -f uname docker
    detect_existing_instance
    assert_equal "$EXISTING_INSTANCE" "true"
    assert_equal "$INSTANCE_TYPE" "containers"
    unset uname docker
}

@test "function_detect_existing_instance_ignores_unrelated_ovos_containers" {
    # Standalone ovos-tts-server / ovos-stt-server containers are not an
    # instance the installer deployed, see issue #561.
    RUN_AS_HOME="$BATS_TEST_TMPDIR/testuser4"
    function uname() {
        if [[ "$1" == "-s" ]]; then
            echo "Linux"
            return 0
        fi
        command uname "$@"
    }
    function docker() {
        if [[ "$1" == "ps" ]]; then
            if [[ "$*" == *"label=com.docker.compose.project="* ]]; then
                return 0
            fi
            printf '%s\n' "ovos-tts-server" "ovos-stt-server" "ovos_tts_plugin"
        fi
    }
    function podman() {
        return 0
    }
    export -f uname docker podman
    detect_existing_instance
    assert_equal "$EXISTING_INSTANCE" "false"
    unset uname docker podman
}

@test "function_detect_existing_instance_detects_hivemind_compose_project" {
    RUN_AS_HOME="$BATS_TEST_TMPDIR/testuser4"
    function uname() {
        if [[ "$1" == "-s" ]]; then
            echo "Linux"
            return 0
        fi
        command uname "$@"
    }
    function docker() {
        if [[ "$1" == "ps" ]]; then
            if [[ "$*" == *"label=com.docker.compose.project=hivemind"* ]]; then
                echo "hivemind-hivemind_listener-1"
            fi
        fi
    }
    export -f uname docker
    detect_existing_instance
    assert_equal "$EXISTING_INSTANCE" "true"
    assert_equal "$INSTANCE_TYPE" "containers"
    unset uname docker
}

@test "function_detect_existing_instance_detects_unlabelled_legacy_names" {
    # Started outside compose, so no project label to match on.
    RUN_AS_HOME="$BATS_TEST_TMPDIR/testuser4"
    function uname() {
        if [[ "$1" == "-s" ]]; then
            echo "Linux"
            return 0
        fi
        command uname "$@"
    }
    function docker() {
        if [[ "$1" == "ps" ]]; then
            if [[ "$*" == *"label=com.docker.compose.project="* ]]; then
                return 0
            fi
            printf '%s\n' "ovos_messagebus"
        fi
    }
    export -f uname docker
    detect_existing_instance
    assert_equal "$EXISTING_INSTANCE" "true"
    assert_equal "$INSTANCE_TYPE" "containers"
    unset uname docker
}

@test "function_detect_existing_instance_docker_non_exists" {
    function uname() {
        if [[ "$1" == "-s" ]]; then
            echo "Linux"
            return 0
        fi
        command uname "$@"
    }
    function docker() {
        return 0
    }
    export -f uname docker
    detect_existing_instance
    assert_equal "$EXISTING_INSTANCE" "false"
    unset uname docker
}

@test "function_detect_existing_instance_podman_exists" {
    function uname() {
        if [[ "$1" == "-s" ]]; then
            echo "Linux"
            return 0
        fi
        command uname "$@"
    }
    function docker() {
        return 0
    }
    function podman() {
        if [[ "$1" == "ps" ]]; then
            echo "ovos_messagebus"
        fi
    }
    export -f uname docker podman
    detect_existing_instance
    assert_equal "$EXISTING_INSTANCE" "true"
    unset uname docker podman
}

@test "function_detect_existing_instance_podman_non_exists" {
    function uname() {
        if [[ "$1" == "-s" ]]; then
            echo "Linux"
            return 0
        fi
        command uname "$@"
    }
    function docker() {
        return 0
    }
    function podman() {
        return 0
    }
    export -f uname docker podman
    detect_existing_instance
    assert_equal "$EXISTING_INSTANCE" "false"
    unset uname docker podman
}

@test "function_detect_existing_instance_venv_exists" {
    RUN_AS_HOME="$BATS_TEST_TMPDIR/testuser"
    run mkdir -p "$RUN_AS_HOME/.venvs/ovos/bin"
    run touch "$RUN_AS_HOME/.venvs/ovos/pyvenv.cfg"
    run touch "$RUN_AS_HOME/.venvs/ovos/bin/ovos-core"
    run chmod +x "$RUN_AS_HOME/.venvs/ovos/bin/ovos-core"
    function docker() {
        return 0
    }
    function podman() {
        return 0
    }
    export -f docker podman
    detect_existing_instance
    assert_equal "$EXISTING_INSTANCE" "true"
    unset docker podman
}

@test "function_detect_existing_instance_venv_non_exists" {
    RUN_AS_HOME="$BATS_TEST_TMPDIR/testuser2"
    function docker() {
        return 0
    }
    function podman() {
        return 0
    }
    export -f docker podman
    detect_existing_instance
    assert_equal "$EXISTING_INSTANCE" "false"
    unset docker podman
}

@test "function_detect_existing_instance_skips_container_runtime_checks_on_macos" {
    docker_called="false"
    podman_called="false"

    function uname() {
        if [[ "$1" == "-s" ]]; then
            echo "Darwin"
            return 0
        fi
        command uname "$@"
    }
    function docker() {
        docker_called="true"
        echo "docker should not be called on macOS" >&2
        return 99
    }
    function podman() {
        podman_called="true"
        echo "podman should not be called on macOS" >&2
        return 99
    }

    export -f uname docker podman
    detect_existing_instance
    assert_equal "$EXISTING_INSTANCE" "false"
    assert_equal "${INSTANCE_TYPE:-}" ""
    assert_equal "$docker_called" "false"
    assert_equal "$podman_called" "false"
    unset uname docker podman
}

function teardown() {
    rm -f "$LOG_FILE"
}

@test "function_detect_existing_instance_reports_unreachable_container_runtime" {
    RUN_AS_HOME="$BATS_TEST_TMPDIR/testuser3"
    function uname() {
        if [[ "$1" == "-s" ]]; then
            echo "Linux"
            return 0
        fi
        command uname "$@"
    }
    function docker() {
        # Daemon down: the CLI exists but "docker ps" fails.
        if [[ "$1" == "ps" ]]; then
            echo "Cannot connect to the Docker daemon" >&2
            return 1
        fi
    }
    function podman() {
        return 0
    }
    export -f uname docker podman
    detect_existing_instance
    assert_equal "$EXISTING_INSTANCE" "false"
    assert_equal "$CONTAINER_RUNTIME_PROBE_FAILED" "Docker"
    unset uname docker podman
}

@test "function_detect_existing_instance_warns_when_container_runtime_is_unreachable" {
    RUN_AS_HOME="$BATS_TEST_TMPDIR/testuser3"
    function uname() {
        if [[ "$1" == "-s" ]]; then
            echo "Linux"
            return 0
        fi
        command uname "$@"
    }
    function docker() {
        if [[ "$1" == "ps" ]]; then
            return 1
        fi
    }
    function podman() {
        if [[ "$1" == "ps" ]]; then
            return 125
        fi
    }
    export -f uname docker podman
    run detect_existing_instance
    assert_success
    assert_output --partial "Unable to query Docker and Podman"
    unset uname docker podman
}

@test "function_detect_existing_instance_does_not_warn_when_runtimes_answer" {
    RUN_AS_HOME="$BATS_TEST_TMPDIR/testuser3"
    function uname() {
        if [[ "$1" == "-s" ]]; then
            echo "Linux"
            return 0
        fi
        command uname "$@"
    }
    function docker() {
        return 0
    }
    function podman() {
        return 0
    }
    export -f uname docker podman
    run detect_existing_instance
    assert_success
    refute_output --partial "Unable to query"
    detect_existing_instance
    assert_equal "$CONTAINER_RUNTIME_PROBE_FAILED" ""
    unset uname docker podman
}

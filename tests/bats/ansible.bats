#!/usr/bin/env bats

function setup() {
    load "$HOME/shell-testing/test_helper/bats-support/load"
    load "$HOME/shell-testing/test_helper/bats-assert/load"
    load ../../utils/constants.sh
    load ../../utils/common.sh
    LOG_FILE="$BATS_TEST_TMPDIR/ovos-installer.log"
}

@test "function_install_ansible" {
    PYTHON="3.9"
    PIP_COMMAND="uv pip"
    RUN_AS_HOME=/home/$USER
    VENV_PATH="${RUN_AS_HOME}/.venvs/${INSTALLER_VENV_NAME}"
    function ansible-galaxy() {
        return 0
    }
    function uv() {
        return 0
    }
    function ver() {
        printf "%03d%03d%03d" 3 9 0
    }
    export -f ansible-galaxy uv ver
    run install_ansible
    assert_success
    unset ansible-galaxy uv ver
}

@test "function_install_ansible_reuses_cached_python_packages_when_enabled" {
    PYTHON="3.11"
    PIP_COMMAND="uv pip"
    RUN_AS_HOME=/home/$USER
    VENV_PATH="${RUN_AS_HOME}/.venvs/${INSTALLER_VENV_NAME}"
    REUSE_CACHED_ARTIFACTS="true"

    function ansible-galaxy() {
        return 0
    }
    function uv() {
        return 1
    }
    function ver() {
        printf "%03d%03d%03d" 3 11 0
    }
    function python_packages_match_versions() {
        return 0
    }

    export -f ansible-galaxy uv ver python_packages_match_versions
    run install_ansible
    assert_success
    unset ansible-galaxy uv ver python_packages_match_versions REUSE_CACHED_ARTIFACTS
}

# install_with_interpreter <version of the installer virtualenv's Python>
function install_with_interpreter() {
    VENV_PATH="$BATS_TEST_TMPDIR/venv"
    mkdir -p "$VENV_PATH/bin"
    printf '#!/bin/sh\necho %s\n' "$1" >"$VENV_PATH/bin/python3"
    chmod +x "$VENV_PATH/bin/python3"
    PYTHON="3.11"
    PIP_COMMAND="record_pip"
    RUN_AS_HOME="$BATS_TEST_TMPDIR"
    function record_pip() { printf '%s\n' "$*" >"$BATS_TEST_TMPDIR/pip"; }
    function ansible-galaxy() { return 0; }
    export -f record_pip ansible-galaxy
    run install_ansible
    unset -f record_pip ansible-galaxy
}

@test "function_install_ansible_picks_releases_for_the_interpreter_that_runs_it" {
    # PYTHON is what the OVOS virtualenv was asked for: 3.11 by default on any host.
    install_with_interpreter 3.9
    assert_success
    run cat "$BATS_TEST_TMPDIR/pip"
    assert_output --partial "ansible-core==2.15.13"
    assert_output --partial "requests==2.32.5"
}

@test "function_ansible_core_version_for_follows_the_python_that_runs_it" {
    local pair
    for pair in 3.9:2.15 3.10:2.17 3.11:2.17 3.12:2.21 3.13:2.22 3.14:2.22 3.15:2.22; do
        run ansible_core_version_for "${pair%:*}"
        assert_success
        assert_output --regexp "^${pair#*:}\.[0-9]+$"
    done
}

# onnx_check <method> <profile> <python>
function onnx_check() {
    METHOD="$1" PROFILE="$2" PYTHON="$3" run require_python_with_onnxruntime
}

@test "function_require_python_with_onnxruntime_stops_what_cannot_install" {
    local profile
    for profile in ovos listener satellite; do
        onnx_check virtualenv "$profile" 3.15
        assert_failure "$EXIT_OS_NOT_SUPPORTED"
        assert_output --partial "OVOS_VENV_PYTHON=3.11"
    done
}

@test "function_require_python_with_onnxruntime_lets_what_works_through" {
    onnx_check virtualenv ovos 3.14
    assert_success
    onnx_check virtualenv server 3.15
    assert_success
    onnx_check containers ovos 3.15
    assert_success
}

function teardown() {
    rm -f "$LOG_FILE"
}

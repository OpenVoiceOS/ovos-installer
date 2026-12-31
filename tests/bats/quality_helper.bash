#!/usr/bin/env bash
# What every quality_*.bats file and code_quality.bats set up and clean up.

function setup() {
    load "$HOME/shell-testing/test_helper/bats-support/load"
    load "$HOME/shell-testing/test_helper/bats-assert/load"
    load ../../utils/constants.sh
    load ../../utils/common.sh
    LOG_FILE="$BATS_TEST_TMPDIR/ovos-installer.log"
    # Read by the sourced utilities and by the tests.
    # shellcheck disable=SC2034
    RASPBERRYPI_MODEL="N/A"
}

function teardown() {
    rm -f "$LOG_FILE"
    unset RUN_AS RUN_AS_UID SUDO_USER SUDO_UID USER_ID SOUND_SERVER
}

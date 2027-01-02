#!/usr/bin/env bats

function setup() {
    load "$HOME/shell-testing/test_helper/bats-support/load"
    load "$HOME/shell-testing/test_helper/bats-assert/load"
    load ../../utils/constants.sh
    load ../../utils/common.sh
    LOG_FILE="$BATS_TEST_TMPDIR/ovos-installer.log"
    DT_FILE="$BATS_TEST_TMPDIR/model"
    RASPBERRYPI_MODEL=""
}

@test "function_is_raspeberrypi_soc_detected" {
    function iw() {
        exit 0
    }
    run echo "Raspberry Pi 4 Model B Rev 1.5" >"$DT_FILE"
    run is_raspeberrypi_soc
    run assert_equal "$RASPBERRYPI_MODEL" "Raspberry Pi 4 Model B Rev 1.5"
}

@test "function_is_raspeberrypi_soc_file_exists_but_not_rpi" {
    function iw() {
        exit 0
    }
    run echo "Fake Board Name 0.0" >"$DT_FILE"
    run is_raspeberrypi_soc
    run assert_equal "$RASPBERRYPI_MODEL" "N/A"
}

@test "function_is_raspeberrypi_soc_not_detected" {
    function iw() {
        exit 0
    }
    DT_FILE=/sys/fake/model
    run is_raspeberrypi_soc
    run assert_equal "$RASPBERRYPI_MODEL" "N/A"
}

# Ask required_packages() what it would install on one distribution.
function packages_for() {
    DISTRO_NAME="$1"
    RASPBERRYPI_MODEL="Raspberry Pi 3 Model B Rev 1.2"
    local recorder="$BATS_TEST_TMPDIR/packages.$$"
    : >"$recorder"
    eval "
        function install_debian_packages() { printf '%s\n' \"\$@\" >'$recorder'; }
        function install_fedora_packages() { printf '%s\n' \"\$@\" >'$recorder'; }
        function install_rhel_packages() { printf '%s\n' \"\$@\" >'$recorder'; }
        function install_opensuse_packages() { printf '%s\n' \"\$@\" >'$recorder'; }
        function install_arch_packages() { printf '%s\n' \"\$@\" >'$recorder'; }
    "
    required_packages >/dev/null 2>&1
    cat "$recorder"
    rm -f "$recorder"
}

@test "raspberrypi_packages_use_debian_names" {
    # libgpiod3 avrdude needs libusb-0.1, which Debian 13 does not ship (#590).
    run packages_for debian
    assert_line "libusb-0.1-4"
    assert_line "libhidapi-libusb0"
    assert_line "libftdi1-2"
    assert_line "gpiod"
    assert_line "libelf1"
    assert_line "i2c-tools"
}

@test "raspberrypi_packages_use_fedora_names" {
    run packages_for fedora
    assert_line "libusb-compat-0.1"
    assert_line "hidapi"
    assert_line "libftdi"
    refute_line "libusb-0.1-4"
}

@test "raspberrypi_packages_leave_libftdi_out_on_enterprise_linux" {
    # It is only in EPEL there, and one unknown name fails the whole transaction.
    run packages_for almalinux
    assert_line "hidapi"
    refute_line "libftdi"
}

@test "raspberrypi_packages_use_opensuse_names" {
    run packages_for opensuse-tumbleweed
    assert_line "libusb-0_1-4"
    assert_line "libftdi1-2"
    refute_line "libusb-0.1-4"
}

@test "raspberrypi_packages_use_arch_names" {
    run packages_for arch
    assert_line "libusb-compat"
    assert_line "libftdi"
    refute_line "libusb-0.1-4"
}

@test "raspberrypi_packages_are_skipped_without_a_board" {
    DISTRO_NAME="debian"
    RASPBERRYPI_MODEL="N/A"
    local recorder="$BATS_TEST_TMPDIR/packages.none"
    : >"$recorder"
    eval "function install_debian_packages() { printf '%s\n' \"\$@\" >'$recorder'; }"
    required_packages >/dev/null 2>&1
    run cat "$recorder"
    # No board, so no board-specific packages at all.
    assert_output ""
    rm -f "$recorder"
}

function teardown() {
    rm -f "$DT_FILE" "$LOG_FILE"
}

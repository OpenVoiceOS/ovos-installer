#!/usr/bin/env bash
# The system packages only a Raspberry Pi needs.
#
# Linux only: nothing calls this on macOS, so a pull request that changes this
# file skips the macOS jobs (.github/scripts/platform_changes.sh). utils/common.sh
# still loads it there, so keep it to function definitions.

# Print the packages for one distribution, one per line.
# Usage: raspberrypi_packages <distro>
function raspberrypi_packages() {
    local distro="${1:-}"

    printf '%s\n' i2c-tools iw

    # The avrdude bundle used for Mark 1 detection links against libgpiod, hidapi,
    # libftdi, libelf and, in the libgpiod3 flavour, libusb-0.1. None of them can be
    # counted on, and they are named differently on every family.
    case "$distro" in
    debian | ubuntu | raspbian | linuxmint | zorin | neon | pop | elementary)
        # gpiod brings the libgpiod of the release, whose name changes between releases
        printf '%s\n' gpiod libhidapi-libusb0 libusb-0.1-4 libftdi1-2 libelf1
        ;;
    fedora)
        printf '%s\n' hidapi libusb-compat-0.1 libftdi
        ;;
    almalinux | rocky | centos)
        # only EPEL has libftdi here, and it is not enabled at this step
        printf '%s\n' hidapi libusb-compat-0.1
        ;;
    opensuse-tumbleweed | opensuse-leap | opensuse-slowroll)
        printf '%s\n' libhidapi-libusb0 libusb-0_1-4 libftdi1-2
        ;;
    arch | manjaro | endeavouros | cachyos)
        printf '%s\n' hidapi libusb-compat libftdi
        ;;
    esac
}

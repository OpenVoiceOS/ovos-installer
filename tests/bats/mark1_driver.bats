#!/usr/bin/env bats
#
# On the alpha channel the Mark 1 gets a kernel driver, which owns the serial port of the
# faceplate. The user space setup of the other channels writes to the same port, so only one
# of them can be installed. These run the real tasks of the role on a temporary root.

function setup() {
    load "$HOME/shell-testing/test_helper/bats-support/load"
    load "$HOME/shell-testing/test_helper/bats-assert/load"
    load ../../utils/constants.sh
    load ../../utils/common.sh
    LOG_FILE="$(mktemp)"

    if ! command -v ansible-playbook >/dev/null 2>&1; then
        skip "ansible-playbook is not available"
    fi

    SITE="$(cd "$BATS_TEST_DIRNAME/../../ansible" && pwd)"
    DIR="$(mktemp -d)"
    UNITS="$DIR/home/.config/systemd/user"
    mkdir -p "$DIR/boot/firmware" "$DIR/opt" "$DIR/bin" "$DIR/roles" "$UNITS/default.target.wants"
    printf '%s\n' 'arm_64bit=1' 'dtparam=audio=on' >"$DIR/boot/firmware/config.txt"
    echo 'console=serial0,115200 console=tty1 root=PARTUUID=1 rootwait' >"$DIR/boot/firmware/cmdline.txt"

    # The shared role has its own tests. Here it only says what it was asked to do.
    cp -r "$SITE/roles/ovos_hardware_mark1" "$DIR/roles/"
    mkdir -p "$DIR/roles/ovos_dkms/tasks"
    local action
    for action in install uninstall; do
        printf '%s\n' "- ansible.builtin.shell: echo '$action {{ ovos_dkms_module }} {{ ovos_dkms_src_path | basename }}' >>$DIR/calls" \
            >"$DIR/roles/ovos_dkms/tasks/$action.yml"
    done
    # These need root, a user session or the hardware.
    python3 - "$DIR/roles/ovos_hardware_mark1/tasks" <<'PY'
import pathlib
import re
import sys

for path in pathlib.Path(sys.argv[1]).glob("*.yml"):
    tasks = re.split(r"(?m)^(?=- name: )", path.read_text())
    path.write_text("".join(t for t in tasks if "ansible.builtin.user:" not in t and "become_user:" not in t
                            and "Assert the Mark 1 serial device exists" not in t))
PY
    sed -i -E '/^ *(owner|group): /d' "$DIR"/roles/ovos_hardware_mark1/tasks/*.yml
}

function teardown() {
    rm -rf "$DIR" "$LOG_FILE"
}

# $1: channel, $2: cleaning (true/false)
function run_role() {
    : >"$DIR/calls"
    touch "$DIR/avrdude"
    cat >"$DIR/play.yml" <<YAML
- hosts: localhost
  gather_facts: false
  vars:
    ovos_installer_channel: $1
    ovos_installer_cleaning: $2
    ovos_installer_user: nobody
    ovos_installer_uid: 65534
    ovos_installer_user_home: $DIR/home
    ovos_installer_package_tracking_dir: $DIR/tracking
    ovos_installer_boot_default_path: $DIR/boot
    ovos_installer_boot_firmware_path: $DIR/boot/firmware
    ovos_hardware_mark1_working_directory: $DIR/opt
    ovos_hardware_mark1_avrdude_binary: $DIR/avrdude
  roles: [{ role: ovos_hardware_mark1, tags: [uninstall] }]
  handlers:
    - { name: Set Reboot, ansible.builtin.debug: { msg: x } }
    - { name: Reload Systemd User, ansible.builtin.debug: { msg: x } }
YAML
    local tags=()
    [ "$2" = false ] || tags=(--tags uninstall)
    ANSIBLE_ROLES_PATH="$DIR/roles" run ansible-playbook -i localhost, -c local "${tags[@]}" "$DIR/play.yml"
}

@test "mark1 driver: the alpha channel replaces the user space setup with the driver" {
    touch "$UNITS/mark1.service" "$DIR/opt/initialize.sh" "$DIR/opt/alsa.configured"
    ln -s ../mark1.service "$UNITS/default.target.wants/mark1.service"
    run_role alpha false
    assert_success

    run cat "$DIR/calls"
    assert_output "install mark1-faceplate/1.1 mycroft-mark1-dkms"
    run find "$UNITS" "$DIR/opt" -name 'mark1.service' -o -name 'initialize.sh' -o -name 'alsa.configured'
    assert_output ""
    # install.sh of the driver stops without miniuart-bt.
    run cat "$DIR/boot/firmware/config.txt"
    assert_output "$(printf '%s\n' 'arm_64bit=1' 'dtparam=audio=on' 'enable_uart=1' 'dtoverlay=miniuart-bt')"
}

@test "mark1 driver: the other channels keep the user space setup, and remove the driver" {
    local channel
    for channel in stable testing; do
        run_role "$channel" false
        assert_success
        run cat "$DIR/calls"
        assert_output "uninstall mark1-faceplate/1.1 mycroft-mark1-dkms"
        assert [ -e "$UNITS/mark1.service" ]
        assert [ -e "$DIR/opt/initialize.sh" ]
        run grep '^dtoverlay=' "$DIR/boot/firmware/config.txt"
        assert_output "$(printf '%s\n' dtoverlay=miniuart-bt dtoverlay=proto-codec)"
    done
}

@test "mark1 driver: a system that boots from /boot keeps the user space setup" {
    mv "$DIR/boot/firmware/config.txt" "$DIR/boot/firmware/cmdline.txt" "$DIR/boot/"
    rmdir "$DIR/boot/firmware"
    run_role alpha false
    assert_success
    run cat "$DIR/calls"
    assert_output --partial uninstall
    assert [ -e "$UNITS/mark1.service" ]
}

@test "mark1 driver: no setup leaves the serial console on the port of the faceplate" {
    local channel
    for channel in alpha testing; do
        echo 'console=serial0,115200 console=tty1 root=PARTUUID=1 rootwait' >"$DIR/boot/firmware/cmdline.txt"
        run_role "$channel" false
        assert_success
        run cat "$DIR/boot/firmware/cmdline.txt"
        assert_output "console=tty1 root=PARTUUID=1 rootwait"
    done
}

@test "mark1 driver: the uninstall removes the driver, the unit and the overlays" {
    run_role testing false
    assert_success
    run_role alpha true
    assert_success
    run cat "$DIR/calls"
    assert_output "uninstall mark1-faceplate/1.1 mycroft-mark1-dkms"
    assert [ ! -e "$UNITS/mark1.service" ]
    run grep '^dtoverlay=' "$DIR/boot/firmware/config.txt"
    assert_failure
}

@test "mark1 driver: setup.sh --uninstall selects the role" {
    run bash -c "sed -n '/role: ovos_hardware_mark1/,/when:/p' '$SITE/site.yml' | grep -c -- '- uninstall'"
    assert_output 1
}

@test "mark1 driver: the driver is pinned to a commit" {
    run grep -E '^ovos_hardware_mark1_driver_version: [0-9a-f]{40}$' "$SITE/roles/ovos_hardware_mark1/defaults/main.yml"
    assert_success
}

@test "mark1 driver: a bound driver is a Mark 1, without a probe that needs its reset line" {
    DETECTED_DEVICES=()
    MARK1_DRIVER_PATH="$DIR/mark1-faceplate"
    mkdir -p "$MARK1_DRIVER_PATH/serial0-0"
    function setup_avrdude() { touch "$DIR/probed"; }
    detect_mark1_device
    run has_detected_device atmega328p
    assert_success
    assert [ ! -e "$DIR/probed" ]

    # A loaded driver that is not bound does not count.
    rmdir "$MARK1_DRIVER_PATH/serial0-0"
    DETECTED_DEVICES=()
    AVRDUDE_BINARY_PATH=false detect_mark1_device
    run has_detected_device atmega328p
    assert_failure
    assert [ -e "$DIR/probed" ]
}

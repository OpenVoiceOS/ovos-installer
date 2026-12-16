#!/usr/bin/env bats
#
# The SJ201 LED ring needs the on-board audio off. These run the real tasks on a
# temporary config.txt: the uninstall must give back what the install took, and no more.

function setup() {
    load "$HOME/shell-testing/test_helper/bats-support/load"
    load "$HOME/shell-testing/test_helper/bats-assert/load"

    if ! command -v ansible-playbook >/dev/null 2>&1; then
        skip "ansible-playbook is not available"
    fi

    TASKS="$(cd "$BATS_TEST_DIRNAME/../../ansible/roles/ovos_hardware_mark2/tasks" && pwd)"
    DIR="$(mktemp -d)"
}

function teardown() {
    rm -rf "$DIR"
}

function run_tasks() {
    cat >"$DIR/play.yml" <<YAML
- hosts: localhost
  gather_facts: false
  vars:
    ovos_hardware_mark2_boot_config_path: $DIR/config.txt
    ovos_hardware_mark2_leds_audio_off_line: dtparam=audio=off
    ovos_hardware_mark2_leds_audio_marker: "# ovos-installer: on-board audio turned off for the SJ201 LED ring"
  tasks:
    - name: Run the task file
      ansible.builtin.import_tasks: $TASKS/$1
  handlers:
    - name: Set Reboot
      ansible.builtin.debug:
        msg: reboot
YAML
    run ansible-playbook -i localhost, -c local "$DIR/play.yml"
    assert_success
}

@test "mark2 leds: audio that was on is turned off, and back on by the uninstall" {
    printf 'arm_64bit=1\ndtparam=audio=on\nenable_uart=1\n' >"$DIR/config.txt"
    cp "$DIR/config.txt" "$DIR/before"

    run_tasks leds-audio.yml
    run grep -x "dtparam=audio=off" "$DIR/config.txt"
    assert_success
    run grep -x "dtparam=audio=on" "$DIR/config.txt"
    assert_failure

    cp "$DIR/config.txt" "$DIR/once"
    run_tasks leds-audio.yml
    run cmp "$DIR/config.txt" "$DIR/once"
    assert_success

    run_tasks leds-audio-restore.yml
    run cmp "$DIR/config.txt" "$DIR/before"
    assert_success
}

@test "mark2 leds: audio that was already off stays off after the uninstall" {
    printf 'arm_64bit=1\ndtparam=audio=off\n' >"$DIR/config.txt"
    cp "$DIR/config.txt" "$DIR/before"

    run_tasks leds-audio.yml
    run_tasks leds-audio-restore.yml
    run cmp "$DIR/config.txt" "$DIR/before"
    assert_success
}

@test "mark2 leds: a config.txt with CRLF line endings gets its audio back" {
    printf 'arm_64bit=1\r\ndtparam=audio=on\r\nenable_uart=1\r\n' >"$DIR/config.txt"

    run_tasks leds-audio.yml
    run grep -c "^dtparam=audio=off" "$DIR/config.txt"
    assert_output "1"

    run_tasks leds-audio-restore.yml
    run grep -c "^dtparam=audio=on" "$DIR/config.txt"
    assert_output "1"
    run grep -c "ovos-installer" "$DIR/config.txt"
    assert_output "0"
}

@test "mark2 leds: other parameters on the audio line survive both ways" {
    printf 'dtparam=audio=on,i2c_arm_baudrate=400000\n' >"$DIR/config.txt"
    cp "$DIR/config.txt" "$DIR/before"

    run_tasks leds-audio.yml
    run grep -x "dtparam=audio=off,i2c_arm_baudrate=400000" "$DIR/config.txt"
    assert_success

    run_tasks leds-audio-restore.yml
    run cmp "$DIR/config.txt" "$DIR/before"
    assert_success
}

@test "mark2 leds: the driver is pinned, and only a finished install is skipped" {
    local role="$TASKS/.."
    run grep -E "^ovos_hardware_mark2_leds_version: [0-9a-f]{40}$" "$role/defaults/main.yml"
    assert_success
    run grep -F '.installed-{{ ovos_hardware_mark2_leds_version }}' "$TASKS/leds.yml"
    assert_success
    run grep -F "(ovos_hardware_mark2_boot_config_path | dirname) == '/boot/firmware'" "$TASKS/install.yml"
    assert_success
}

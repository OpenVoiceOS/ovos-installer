#!/usr/bin/env bats
#
# The Mark II boot splash. These run the real tasks against a temporary directory, with a
# stand-in for plymouth-set-default-theme that behaves like the real one: it only names a
# theme whose files are still there.

function setup() {
    load "$HOME/shell-testing/test_helper/bats-support/load"
    load "$HOME/shell-testing/test_helper/bats-assert/load"

    if ! command -v ansible-playbook >/dev/null 2>&1; then
        skip "ansible-playbook is not available"
    fi

    TASKS="$(cd "$BATS_TEST_DIRNAME/../../ansible/roles/ovos_hardware_mark2/tasks" && pwd)"
    DIR="$(mktemp -d)"
    mkdir -p "$DIR/bin" "$DIR/systemd"
    printf 'console=tty1 root=/dev/sda2 quiet splash\n' >"$DIR/cmdline.txt"
    printf 'disable_splash=1\n' >"$DIR/config.txt"
    cat >"$DIR/bin/plymouth-set-default-theme" <<STUB
#!/bin/sh
if [ "\$1" = "--reset" ]; then
    echo reset >>"$DIR/calls"
elif [ -e "$DIR/theme/ovos.plymouth" ]; then
    echo ovos
else
    echo text
fi
STUB
    chmod +x "$DIR/bin/plymouth-set-default-theme"
}

function teardown() {
    rm -rf "$DIR"
}

# run_tasks FILE: FILE is a task file; systemd_service is swapped for debug, so nothing
# touches the systemd of the machine running the test.
function run_tasks() {
    awk '{ sub(/ansible.builtin.systemd_service:/, "ansible.builtin.debug:") }
         /name: "\{\{ ovos_hardware_mark2_splash_getty_unit \}\}"/ { sub(/name:.*/, "msg: getty") }
         /^    enabled: / { next }
         { print }' "$1" >"$DIR/tasks.yml"
    cat >"$DIR/play.yml" <<YAML
- hosts: localhost
  gather_facts: false
  environment:
    PATH: "$DIR/bin:{{ lookup('env', 'PATH') }}"
  vars:
    ovos_hardware_mark2_systemd_system_dir: $DIR/systemd
    ovos_hardware_mark2_boot_config_path: $DIR/config.txt
    ovos_hardware_mark2_splash_enabled: true
    ovos_hardware_mark2_splash_gui: false
    ovos_hardware_mark2_splash_theme: ovos
    ovos_hardware_mark2_splash_theme_dir: $DIR/theme
    ovos_hardware_mark2_splash_cmdline_path: $DIR/cmdline.txt
    ovos_hardware_mark2_splash_cmdline_options: [quiet, splash]
    ovos_hardware_mark2_splash_getty_unit: getty@tty1.service
    ovos_hardware_mark2_splash_quit_dropin: $DIR/systemd/quit.conf
    ovos_hardware_mark2_splash_shutdown_units: [plymouth-reboot]
    ovos_hardware_mark2_splash_shutdown_dropin_name: after.conf
  tasks:
    - name: Run the task file
      ansible.builtin.import_tasks: $DIR/tasks.yml
  handlers:
    - name: Reload Systemd
      ansible.builtin.debug:
        msg: reload
    - name: Set Reboot
      ansible.builtin.debug:
        msg: reboot
YAML
    cp "$TASKS/splash-remove.yml" "$DIR/splash-remove.yml"
    run ansible-playbook -i localhost, -c local "$DIR/play.yml"
    assert_success
}

@test "mark2 splash: a Mark II without the GUI and without the splash keeps its boot options" {
    cp "$DIR/cmdline.txt" "$DIR/cmdline.before"
    cp "$DIR/config.txt" "$DIR/config.before"

    run_tasks "$TASKS/splash.yml"
    run cmp "$DIR/cmdline.txt" "$DIR/cmdline.before"
    assert_success
    run cmp "$DIR/config.txt" "$DIR/config.before"
    assert_success
}

@test "mark2 splash: removing an installed splash resets the theme before deleting it" {
    mkdir "$DIR/theme"
    : >"$DIR/theme/ovos.plymouth"

    run_tasks "$TASKS/splash-remove.yml"
    run cat "$DIR/calls"
    assert_output "reset"
    [ ! -e "$DIR/theme" ]
}

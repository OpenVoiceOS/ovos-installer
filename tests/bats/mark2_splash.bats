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
if [ -n "\$1" ]; then
    echo "set \$1" >>"$DIR/calls"
    echo other >"$DIR/current"
elif [ -e "$DIR/theme/ovos.plymouth" ] && [ ! -e "$DIR/current" ]; then
    echo ovos
else
    echo text
fi
STUB
    cat >"$DIR/bin/update-initramfs" <<STUB
#!/bin/sh
[ -e "$DIR/fail-rebuild" ] && exit 1
echo rebuild >>"$DIR/calls"
STUB
    chmod +x "$DIR/bin/plymouth-set-default-theme" "$DIR/bin/update-initramfs"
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
    ovos_hardware_mark2_splash_baseline_path: $DIR/theme/.baseline.json
    ovos_hardware_mark2_splash_rebuild_pending_path: $DIR/theme/.rebuild-pending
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
    if [ "${2:-}" = "fails" ]; then
        assert_failure
    else
        assert_success
    fi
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
    assert_output "set --reset
rebuild"
    [ ! -e "$DIR/theme" ]
}

@test "mark2 splash: removal puts back what was there, and nothing more" {
    mkdir "$DIR/theme"
    : >"$DIR/theme/ovos.plymouth"
    printf '%s' '{"cmdline": "console=tty1 root=/dev/sda2 quiet", "config": "disable_splash=0", "getty": "disabled", "theme": "pix"}' >"$DIR/theme/.baseline.json"
    printf 'console=tty3 root=/dev/sda2 quiet splash\n' >"$DIR/cmdline.txt"

    run_tasks "$TASKS/splash-remove.yml"
    run cat "$DIR/cmdline.txt"
    assert_output "console=tty1 root=/dev/sda2 quiet"
    run cat "$DIR/config.txt"
    assert_output "disable_splash=0"
    run cat "$DIR/calls"
    assert_output "set pix
rebuild"
}

@test "mark2 splash: a rebuild that failed is done on the next run" {
    mkdir "$DIR/theme"
    : >"$DIR/theme/ovos.plymouth"
    : >"$DIR/fail-rebuild"

    run_tasks "$TASKS/splash-remove.yml" fails
    [ -e "$DIR/theme/.rebuild-pending" ]

    rm "$DIR/fail-rebuild"
    run_tasks "$TASKS/splash-remove.yml"
    run grep -c "^rebuild$" "$DIR/calls"
    assert_output "1"
    [ ! -e "$DIR/theme" ]
}

@test "mark2 splash: both waits know the GUI under X11 and Wayland too" {
    run grep -c "ovos_hardware_mark2_splash_gui_processes" "$TASKS/splash.yml"
    assert_output "2"
    run grep -E "p(grep|kill) -x ovos-shell" "$TASKS/splash.yml"
    assert_failure
}

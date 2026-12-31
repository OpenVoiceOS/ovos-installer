#!/usr/bin/env bats

load quality_helper

@test "installer_assert_enforces_virtualenv_for_mark2_and_devkit" {
    local file="ansible/roles/ovos_installer/tasks/assert.yml"

    run grep -q "Assert Mark 2/DevKit-supported installer modes" "$file"
    assert_success

    run grep -F -q -- "regex_search(ovos_installer_raspberry_pi_4_regex)" "$file"
    assert_success

    run grep -F -q -- "'tas5806' in (ovos_installer_i2c_devices | default([]))" "$file"
    assert_success

    run grep -F -q -- "'attiny1614' not in (ovos_installer_i2c_devices | default([]))" "$file"
    assert_failure
}

@test "virtualenv_mark2_uses_phal_mk2_without_pyee_pin" {
    local file="ansible/roles/ovos_virtualenv/templates/virtualenv/core-requirements.txt.j2"

    run grep -F -q "{% if _ovos_is_mark2_family %}" "$file"
    assert_success

    run grep -F -q "pyee==8.1.0" "$file"
    assert_failure

    run grep -F -q "ovos-PHAL-plugin-hotkeys" "$file"
    assert_failure

    run grep -F -q "ovos-PHAL[mk2]" "$file"
    assert_success
}

@test "virtualenv_mark2_does_not_pin_datetime_or_weather_skills" {
    local defaults_file="ansible/roles/ovos_virtualenv/defaults/main.yml"
    local tasks_file="ansible/roles/ovos_virtualenv/tasks/venv.yml"

    run grep -F -q "ovos_virtualenv_mark2_skill_pins:" "$defaults_file"
    assert_failure

    run grep -F -q "ovos-skill-date-time==1.1.5" "$defaults_file"
    assert_failure

    run grep -F -q "ovos-skill-weather==1.0.6" "$defaults_file"
    assert_failure

    run grep -F -q "Install known-good skill pins for Mark II" "$tasks_file"
    assert_failure

    run grep -F -q "Install known-good date-time skill for Mark II" "$tasks_file"
    assert_failure

    run grep -F -q "Install known-good weather skill for Mark II" "$tasks_file"
    assert_failure

    run grep -F -q "ovos_virtualenv_mark2_datetime_package:" "$defaults_file"
    assert_failure

    run grep -F -q "ovos_virtualenv_mark2_weather_package:" "$defaults_file"
    assert_failure
}

@test "virtualenv_mark2_does_not_pin_padatious_parser" {
    local defaults_file="ansible/roles/ovos_virtualenv/defaults/main.yml"
    local tasks_file="ansible/roles/ovos_virtualenv/tasks/venv.yml"

    run grep -F -q "ovos_virtualenv_mark2_padatious_package:" "$defaults_file"
    assert_failure

    run grep -F -q "ovos-padatious==1.4.3" "$defaults_file"
    assert_failure

    run grep -F -q "Install known-good padatious parser for Mark II" "$tasks_file"
    assert_failure
}

@test "virtualenv_mark2_does_not_force_remove_phal_network_plugins" {
    local file="ansible/roles/ovos_virtualenv/tasks/venv.yml"

    run grep -q "Remove incompatible PHAL network plugins on Mark II/DevKit" "$file"
    assert_failure
}

@test "mark2_wireplumber_tasks_deploy_profile_and_remove_legacy_lua" {
    local file="ansible/roles/ovos_hardware_mark2/tasks/wireplumber.yml"

    run grep -q "Deploy Mark 2 WirePlumber profile override" "$file"
    assert_success

    run grep -q "main.lua.d/50-alsa-config.lua" "$file"
    assert_success

    run grep -q "50-alsa-config.lua.disabled-0.5" "$file"
    assert_success

    run test -f ansible/roles/ovos_hardware_mark2/files/90-sj201-profile.conf
    assert_success
}

@test "mark2_firmware_repairs_tmp_permissions_before_apt_update" {
    local defaults_file="ansible/roles/ovos_hardware_mark2/defaults/main.yml"
    local file="ansible/roles/ovos_hardware_mark2/tasks/firmware.yml"

    run grep -q "Ensure /tmp permissions are apt-compatible" "$file"
    assert_success

    run bash -c "grep -A8 -F -- \"- name: Ensure /tmp permissions are apt-compatible\" \"$file\" | grep -q -- \"path: /tmp\""
    assert_success

    run bash -c "grep -A8 -F -- \"- name: Ensure /tmp permissions are apt-compatible\" \"$file\" | grep -q -- \"mode: \\\"1777\\\"\""
    assert_success

    run grep -q "Install kernel headers" "$file"
    assert_success

    run grep -q "ovos_hardware_mark2_apt_cache_valid_time" "$defaults_file"
    assert_success

    run bash -c "grep -A8 -F -- \"- name: Install kernel headers\" \"$file\" | grep -q -- \"cache_valid_time: \\\"{{ ovos_hardware_mark2_apt_cache_valid_time }}\\\"\""
    assert_success
}

@test "a_mark2_or_devkit_with_the_gui_runs_a_memory_watchdog" {
    # ovos-shell keeps memory it never gives back (#646) and the Pi boots with
    # cgroup_disable=memory, so a watchdog restarts it before it fills RAM and zram.
    # Only a Mark II or a DevKit runs the GUI: it belongs to that role, not to the
    # services every install gets.
    run grep -rlE "ovos-gui-watchdog|OOMScoreAdjust" ansible/roles/ovos_services
    assert_failure

    local role="ansible/roles/ovos_hardware_mark2"
    run grep -F -q "import_tasks: gui-watchdog.yml" "$role/tasks/install.yml"
    assert_success
    run grep -F -q 'ovos_hardware_mark2_gui_watchdog_enabled: "{{ ovos_installer_feature_gui | default(false) | bool }}"' "$role/defaults/main.yml"
    assert_success
    [ -x "$role/files/ovos-gui-watchdog.sh" ]
    # If memory runs out anyway, the kernel takes the shell, not the voice services.
    run grep -q '^          OOMScoreAdjust=500$' "$role/tasks/gui-watchdog.yml"
    assert_success
    # The uninstall stops it and removes all of it.
    run grep -F -q -- "- name: Stop and disable the GUI memory watchdog" "$role/tasks/uninstall.yml"
    assert_success
    local entry
    for entry in gui_watchdog_unit_path gui_watchdog_path gui_dropin_paths.system gui_dropin_paths.user; do
        run bash -c "awk 'f && /^[a-z]/ { exit } /^ovos_hardware_mark2_uninstall_paths:/ { f = 1; next } f' '$role/defaults/main.yml' | grep -q 'ovos_hardware_mark2_${entry} }}'"
        assert_success
    done

    # The unit as it renders: a percent sign starts a systemd specifier; it runs as
    # the user that owns ovos-shell; and for a GUI in the user's own systemd it gets
    # that user's bus to ask for the shell's process.
    if ! command -v ansible-playbook >/dev/null 2>&1; then
        skip "ansible-playbook is not available"
    fi
    local play out
    play="$(mktemp "${BATS_TEST_TMPDIR:-/tmp}/watchdog.XXXXXX.yml")"
    out="$(mktemp -d)"
    cat >"$play" <<YAML
- hosts: localhost
  gather_facts: false
  tasks:
    - ansible.builtin.template:
        src: $PWD/$role/templates/ovos-gui-watchdog.service.j2
        dest: "$out/{{ scope }}.service"
        mode: "0644"
      vars:
        ovos_hardware_mark2_gui_system_scope: "{{ scope == 'system' }}"
        ovos_installer_user: ovos
        ovos_installer_group: ovos
        ovos_hardware_mark2_user_runtime_dir: /run/user/1000
        ovos_hardware_mark2_gui_watchdog_path: /usr/local/bin/ovos-gui-watchdog
        ovos_hardware_mark2_gui_memory_limit: "30%"
      loop: [user, system]
      loop_control:
        loop_var: scope
YAML
    run ansible-playbook -i localhost, -c local "$play"
    assert_success
    run grep '^ExecStart=' "$out/user.service"
    assert_output "ExecStart=/usr/local/bin/ovos-gui-watchdog 30%% ovos-gui.service --user"
    run grep '^ExecStart=' "$out/system.service"
    assert_output "ExecStart=/usr/local/bin/ovos-gui-watchdog 30%% ovos-gui.service --system"
    run grep -c '^User=ovos$' "$out/user.service" "$out/system.service"
    assert_output --partial "user.service:1"
    assert_output --partial "system.service:1"
    run grep -c '^Environment=XDG_RUNTIME_DIR=/run/user/1000$' "$out/user.service"
    assert_output "1"
    run grep -c '^Environment=XDG_RUNTIME_DIR' "$out/system.service"
    assert_output "0"
    # A limit the watchdog refuses stops it; restarting it would not fix the limit.
    run grep '^RestartPreventExitStatus=2$' "$out/system.service"
    assert_success
    rm -rf "$play" "$out"
}

@test "gui_git_refresh_is_throttled" {
    local venv_defaults_file="ansible/roles/ovos_virtualenv/defaults/main.yml"
    local gui_tasks_file="ansible/roles/ovos_virtualenv/tasks/gui.yml"

    run grep -q "ovos_virtualenv_gui_repo_refresh_interval" "$venv_defaults_file"
    assert_success

    run grep -q "ovos_virtualenv_gui_repo_force_sync" "$venv_defaults_file"
    assert_success

    run grep -q "Check GUI repository refresh markers" "$gui_tasks_file"
    assert_success

    run grep -q "_gui_repo_update_required" "$gui_tasks_file"
    assert_success

    run grep -q "update: \"{{ _gui_repo_update_required | bool }}\"" "$gui_tasks_file"
    assert_success
}

@test "mark2_role_stops_install_flow_while_cleaning" {
    local defaults_file="ansible/roles/ovos_hardware_mark2/defaults/main.yml"
    local tasks_file="ansible/roles/ovos_hardware_mark2/tasks/main.yml"
    local firmware_file="ansible/roles/ovos_hardware_mark2/tasks/firmware.yml"
    local uninstall_file="ansible/roles/ovos_hardware_mark2/tasks/uninstall.yml"

    run grep -q "ovos_hardware_mark2_is_cleaning" "$defaults_file"
    assert_success

    run grep -q "Stop Mark 2 install flow while cleaning" "$tasks_file"
    assert_failure

    run grep -F -q "ansible.builtin.include_tasks: install.yml" "$tasks_file"
    assert_success

    run grep -F -q "when: not (ovos_hardware_mark2_is_cleaning | bool)" "$tasks_file"
    assert_success

    run grep -F -q "ansible.builtin.import_tasks: uninstall.yml" "$tasks_file"
    assert_success

    run grep -F -q "when: ovos_hardware_mark2_is_cleaning | bool" "$tasks_file"
    assert_success

    run grep -F -q "ovos_hardware_mark2_package_marker_path" "$defaults_file"
    assert_success

    run grep -F -q "package_tracking_prepare_linux.yml" "$firmware_file"
    assert_success

    run grep -F -q "package_tracking_persist.yml" "$firmware_file"
    assert_success

    run grep -F -q "Remove tracked kernel headers package" "$uninstall_file"
    assert_success

    run bash -c "grep -A8 -F -- \"- name: Remove tracked kernel headers package\" \"$uninstall_file\" | grep -F -q -- \"autoremove: false\""
    assert_success

    run grep -F -q "Remove Mark 2 boot config lines" "$uninstall_file"
    assert_success

    run grep -F -q "import_tasks: old-drivers-remove.yml" "$uninstall_file"
    assert_success

    run grep -F -q "Remove Mark 2 runtime artifacts" "$uninstall_file"
    assert_success
}

@test "performance_tuning_eeprom_gates_on_dpkg_query" {
    local defaults_file="ansible/roles/ovos_performance_tuning/defaults/main.yml"
    local tasks_file="ansible/roles/ovos_performance_tuning/tasks/eeprom.yml"

    run grep -q "ovos_performance_tuning_dpkg_query_path: /usr/bin/dpkg-query" "$defaults_file"
    assert_success

    run grep -q "Query EEPROM package install state (Debian)" "$tasks_file"
    assert_success

    run grep -Eq '(^|[[:space:]-])(ansible\.builtin\.)?package_facts:' "$tasks_file"
    assert_failure
}

@test "storage_tuning_log2ram_gates_on_dpkg_query" {
    local defaults_file="ansible/roles/ovos_storage_tuning/defaults/main.yml"
    local tasks_file="ansible/roles/ovos_storage_tuning/tasks/install.yml"

    run grep -q "ovos_storage_tuning_dpkg_query_path: /usr/bin/dpkg-query" "$defaults_file"
    assert_success

    run grep -q "Query log2ram package install state (Debian)" "$tasks_file"
    assert_success

    run grep -q "Gather package facts for log2ram" "$tasks_file"
    assert_failure

    run grep -Eq '(^|[[:space:]-])(ansible\.builtin\.)?package_facts:' "$tasks_file"
    assert_failure
}

@test "mark2_touchscreen_applies_overlay_management_to_tas5806_devices" {
    local file="ansible/roles/ovos_hardware_mark2/tasks/touchscreen.yml"

    run grep -q "Add rpi-backlight DT overlay" "$file"
    assert_success

    run bash -c "grep -A5 -F -- \"- name: Add rpi-backlight DT overlay\" \"$file\" | grep -q -- \"regexp: \\\"^dtoverlay=rpi-backlight\\$\\\"\""
    assert_success

    run grep -q "Manage touchscreen, DevKit vs Mark II" "$file"
    assert_success

    run grep -F -q "is search(ovos_installer_raspberry_pi_4_regex)" "$file"
    assert_success

    run bash -c "grep -A10 -F -- \"- name: Manage touchscreen, DevKit vs Mark II\" \"$file\" | grep -F -q -- \"'tas5806' in (ovos_installer_i2c_devices | default([]))\""
    assert_success

    run bash -c "grep -A10 -F -- \"- name: Manage touchscreen, DevKit vs Mark II\" \"$file\" | grep -q -- \"attiny1614\""
    assert_failure
}

@test "mark2_boot_config_changes_flag_reboot" {
    local defaults_file="ansible/roles/ovos_hardware_mark2/defaults/main.yml"
    local touchscreen_file="ansible/roles/ovos_hardware_mark2/tasks/touchscreen.yml"
    local driver_file="ansible/roles/ovos_hardware_mark2/tasks/driver.yml"
    local remove_file="ansible/roles/ovos_hardware_mark2/tasks/old-drivers-remove.yml"
    local uninstall_file="ansible/roles/ovos_hardware_mark2/tasks/uninstall.yml"

    run bash -c "grep -A5 -F -- \"- name: Add rpi-backlight DT overlay\" \"$touchscreen_file\" | grep -q -- \"notify: Set Reboot\""
    assert_success

    run bash -c "grep -A10 -F -- \"- name: Manage touchscreen, DevKit vs Mark II\" \"$touchscreen_file\" | grep -q -- \"notify: Set Reboot\""
    assert_success

    run bash -c "grep -A6 -F -- \"- name: Install the SJ201 driver\" \"$driver_file\" | grep -q -- \"notify: Set Reboot\""
    assert_success

    run bash -c "grep -A5 -F -- \"- name: Enable the fan overlay\" \"$driver_file\" | grep -q -- \"notify: Set Reboot\""
    assert_success

    run grep -F -q 'ovos_hardware_mark2_enable_uart_line: "enable_uart=1"' "$defaults_file"
    assert_success

    run bash -c "grep -A5 -F -- \"- name: Ensure UART is enabled for SJ201 initialization\" \"$driver_file\" | grep -q -- \"notify: Set Reboot\""
    assert_success

    run bash -c "grep -A7 -F -- \"- name: Remove the config lines of unused SJ201 overlays\" \"$remove_file\" | grep -q -- \"notify: Set Reboot\""
    assert_success

    run bash -c "grep -A8 -F -- \"- name: Remove Mark 2 boot config lines\" \"$uninstall_file\" | grep -q -- \"notify: Set Reboot\""
    assert_success

    run bash -c "grep -A8 -F -- \"- name: Remove the unused SJ201 overlay files\" \"$remove_file\" | grep -q -- \"notify: Set Reboot\""
    assert_success
}

@test "installer_detects_and_passes_hardware_model" {
    run grep -q "detect_hardware_model" setup.sh
    assert_success

    run grep -F -q "ovos_installer_hardware='\${HARDWARE_MODEL}'" setup.sh
    assert_success
}

@test "timezone_role_uses_timezone_module_on_linux_and_macos" {
    run grep -q "Set system's timezone on Linux" ansible/roles/ovos_timezone/tasks/main.yml
    assert_success

    run bash -c "grep -A5 -F -- \"- name: Set system's timezone on Linux\" ansible/roles/ovos_timezone/tasks/main.yml | grep -q -- \"become: true\""
    assert_success

    run grep -q "community.general.timezone" ansible/roles/ovos_timezone/tasks/main.yml
    assert_success

    run grep -q "ansible_facts.system == 'Linux'" ansible/roles/ovos_timezone/tasks/main.yml
    assert_success

    run grep -q "Set system's timezone on macOS" ansible/roles/ovos_timezone/tasks/main.yml
    assert_success

    run bash -c "grep -A8 -F -- \"- name: Set system's timezone on macOS\" ansible/roles/ovos_timezone/tasks/main.yml | grep -q -- \"become: true\""
    assert_success

    run grep -q "Set macOS auto-timezone fact" ansible/roles/ovos_timezone/tasks/main.yml
    assert_success

    run bash -c "grep -A8 -F -- \"- name: Read macOS timed auto-timezone preference\" ansible/roles/ovos_timezone/tasks/main.yml | grep -q -- \"become: true\""
    assert_success

    run grep -q "Read macOS timezone when automatic mode is enabled" ansible/roles/ovos_timezone/tasks/main.yml
    assert_success

    run grep -q "Align installer timezone fact with macOS auto-timezone value" ansible/roles/ovos_timezone/tasks/main.yml
    assert_success

    run grep -q "Skip manual timezone change on macOS when automatic mode is enabled" ansible/roles/ovos_timezone/tasks/main.yml
    assert_success

    run grep -q "not (ovos_timezone_macos_auto_enabled | default(false) | bool)" ansible/roles/ovos_timezone/tasks/main.yml
    assert_success

    run grep -q -- "-settimezone" ansible/roles/ovos_timezone/tasks/main.yml
    assert_failure

    run grep -q "Warn when macOS timezone update did not persist" ansible/roles/ovos_timezone/tasks/main.yml
    assert_success

    run grep -q "Normalize timezone facts for config consumers" ansible/roles/ovos_timezone/tasks/main.yml
    assert_success

    run grep -F -q "regex_replace('(?i)^\\\\s*time\\\\s*zone\\\\s*:\\\\s*', '')" ansible/roles/ovos_timezone/tasks/main.yml
    assert_success
}

@test "performance_tuning_applies_rpi_eeprom_updates_and_flags_reboot" {
    local main_file="ansible/roles/ovos_performance_tuning/tasks/install.yml"
    local eeprom_file="ansible/roles/ovos_performance_tuning/tasks/eeprom.yml"
    local defaults_file="ansible/roles/ovos_performance_tuning/defaults/main.yml"

    run grep -q "Include tuning/eeprom.yml" "$main_file"
    assert_success

    run grep -q "ovos_performance_tuning_rpi_eeprom_update_cmd" "$defaults_file"
    assert_success

    run grep -q "ovos_performance_tuning_rpi_eeprom_package" "$defaults_file"
    assert_success

    run grep -q "Apply Raspberry Pi EEPROM updates" "$eeprom_file"
    assert_success

    run grep -q "Query EEPROM package install state (Debian)" "$eeprom_file"
    assert_success

    run grep -Eq '(^|[[:space:]-])(ansible\.builtin\.)?package_facts:' "$eeprom_file"
    assert_failure

    run grep -q "ovos_performance_tuning_rpi_eeprom_installed" "$eeprom_file"
    assert_success

    run grep -q "regex_search(ovos_performance_tuning_rpi_eeprom_reboot_regex)" "$eeprom_file"
    assert_success

    run bash -c "awk '/changed_when: >-/{getline; print; exit}' \"$eeprom_file\" | grep -q -- \"{{\""
    assert_failure

    run grep -q "ovos_performance_tuning_rpi_eeprom_installed | default(false) | bool" "$eeprom_file"
    assert_success

    run grep -q "notify: Set Reboot" "$eeprom_file"
    assert_success
}

@test "performance_tuning_boot_and_cmdline_changes_flag_reboot" {
    local io_file="ansible/roles/ovos_performance_tuning/tasks/io.yml"
    local numa_file="ansible/roles/ovos_performance_tuning/tasks/numa.yml"

    run bash -c "grep -A8 -F -- \"- name: Manage I2C, SPI and I2S buses\" \"$io_file\" | grep -q -- \"notify: Set Reboot\""
    assert_success

    run bash -c "grep -A8 -F -- \"- name: Disable USB Autosuspend (cmdline.txt)\" \"$io_file\" | grep -q -- \"notify: Set Reboot\""
    assert_success

    run bash -c "grep -A10 -F -- \"- name: Apply CPU boost/voltage settings (config.txt)\" \"$io_file\" | grep -q -- \"notify: Set Reboot\""
    assert_success

    run bash -c "grep -A8 -F -- \"- name: Apply CPU frequency overclock (config.txt)\" \"$io_file\" | grep -q -- \"notify: Set Reboot\""
    assert_success

    run bash -c "grep -A8 -F -- \"- name: Apply GPU overclocking (config.txt)\" \"$io_file\" | grep -q -- \"notify: Set Reboot\""
    assert_success

    run bash -c "grep -A14 -F -- \"- name: Enable NUMA for Raspberry Pi 4 & 5\" \"$numa_file\" | grep -q -- \"notify: Set Reboot\""
    assert_success
}

@test "ansible_pi4_regex_matches_mark2_model_string" {
    run grep -F -q 'ovos_installer_raspberry_pi_4_regex: "(^|\\s)Raspberry\\s+Pi\\s+4([^0-9]|$)"' ansible/site.yml
    assert_success
}

@test "geo_lookups_give_up_quickly_when_the_service_does_not_answer" {
    # 6 attempts of 30 seconds held an install for three minutes.
    local role
    for role in timezone telemetry; do
        run python3 - "$role" <<'PY'
import sys, yaml
role = sys.argv[1]
prefix = "ovos_timezone" if role == "timezone" else "ovos_telemetry_geoip"
variables = yaml.safe_load(open(f"ansible/roles/ovos_{role}/vars/main.yml"))
worst = (variables[f"{prefix}_retries"] + 1) * variables[f"{prefix}_timeout"] \
    + variables[f"{prefix}_retries"] * variables[f"{prefix}_delay"]
assert worst <= 15, worst
tasks = open(f"ansible/roles/ovos_{role}/tasks/main.yml").read()
assert f'timeout: "{{{{ {prefix}_timeout }}}}"' in tasks
PY
        assert_success
    done
}

@test "tuning_include_carries_the_tag_of_every_role_it_brings_in" {
    # A dynamic include that lacks a tag is not run under it, and nothing below it.
    run python3 - <<'PY'
import pathlib, yaml
roles = pathlib.Path("ansible/roles")
def tags_below(path):
    found, stack = set(), list(yaml.safe_load(path.read_text()) or [])
    while stack:
        task = stack.pop()
        value = task.get("tags", [])
        found.update([value] if isinstance(value, str) else value)
        for key, item in task.items():
            if key in ("block", "rescue", "always"):
                stack.extend(item)
            elif key.endswith(("include_tasks", "import_tasks")):
                found |= tags_below(path.parent / (item if isinstance(item, str) else item["file"]))
            elif key.endswith(("include_role", "import_role")):
                found |= tags_below(roles / item["name"] / "tasks" / item.get("tasks_from", "main.yml"))
    return found
base = roles / "ovos_installer/tasks"
include = next(t for t in yaml.safe_load((base / "main.yml").read_text()) if t["name"] == "Include tuning.yml")
assert include["ansible.builtin.include_tasks"] == "tuning.yml", include
missing = (tags_below(base / "tuning.yml") | {"uninstall"}) - set(include["tags"]) - {"always", "never"}
assert not missing, missing
PY
    assert_success
}

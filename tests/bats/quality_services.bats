#!/usr/bin/env bats

load quality_helper

@test "installer_removes_service_directories_after_tuning_cleanup" {
    local uninstall_file="ansible/roles/ovos_installer/tasks/uninstall.yml"
    local services_uninstall_file="ansible/roles/ovos_services/tasks/uninstall.yml"

    run bash -c "grep -A5 -F -- \"- name: Remove OVOS service directories after tuning cleanup\" \"$uninstall_file\" | grep -F -q -- \"ansible.builtin.include_role:\""
    assert_success

    run bash -c "grep -A5 -F -- \"- name: Remove OVOS service directories after tuning cleanup\" \"$uninstall_file\" | grep -F -q -- \"tasks_from: remove-directories.yml\""
    assert_success

    run bash -c "grep -A5 -F -- \"- name: Remove OVOS service directories after tuning cleanup\" \"$uninstall_file\" | grep -F -q -- \"handlers_from: noop\""
    assert_success

    # The same tag has to reach the role's own tasks, or the directories stay.
    run bash -c "grep -A10 -F -- \"- name: Remove OVOS service directories after tuning cleanup\" \"$uninstall_file\" | grep -A2 -F -- \"apply:\" | grep -F -q -- \"- uninstall\""
    assert_success

    run bash -c "grep -A5 -F -- \"- name: Remove OVOS service directories after tuning cleanup\" \"$uninstall_file\" | grep -F -q -- \"ansible.builtin.import_role:\""
    assert_failure

    run bash -c 'remove_line=$(grep -n -F -- "- name: Remove OVOS service directories after tuning cleanup" "$1" | head -n1 | cut -d: -f1); autoremove_line=$(grep -n -F -- "- name: Remove the packages this uninstall left unneeded" "$1" | head -n1 | cut -d: -f1); [ -n "$remove_line" ] && [ -n "$autoremove_line" ] && [ "$remove_line" -gt "$autoremove_line" ]' _ "$uninstall_file"
    assert_success

    run grep -F -q 'loop: "{{ ovos_services_remove_directories }}"' "$services_uninstall_file"
    assert_failure
}

@test "macos_does_not_require_systemd_user_config_paths" {
    run grep -q "ovos_config_backup_paths_common" ansible/roles/ovos_config/defaults/main.yml
    assert_success

    run grep -q "(ansible_facts.system | default('')) == 'Linux'" ansible/roles/ovos_config/defaults/main.yml
    assert_success

    run grep -F -q "enabled: \"{{ (ansible_facts.system | default('')) == 'Linux' }}\"" ansible/roles/ovos_config/defaults/main.yml
    assert_success

    run grep -F -q "/.config/systemd/user/*'] if (ansible_facts.system | default('')) == 'Linux' else []" ansible/roles/ovos_config/defaults/main.yml
    assert_success
}

@test "services_asserts_messagebus_binary_before_starting_services" {
    run grep -q "Check OVOS messagebus binary exists" ansible/roles/ovos_services/tasks/assert.yml
    assert_success

    run bash -c "grep -A4 -F -- \"- name: Check OVOS messagebus binary exists\" ansible/roles/ovos_services/tasks/assert.yml | grep -q -- \"follow: true\""
    assert_success

    run grep -q "Assert OVOS messagebus binary exists" ansible/roles/ovos_services/tasks/assert.yml
    assert_success

    run grep -q "path: \"{{ ovos_services_messagebus_command }}\"" ansible/roles/ovos_services/tasks/assert.yml
    assert_success
}

@test "services_messagebus_arch_platform_match_virtualenv_logic" {
    run grep -q "else 'armv7' if (ansible_facts.architecture | default('')) in \\['armv7', 'armv7l'\\]" ansible/roles/ovos_services/defaults/main.yml
    assert_success

    run grep -q "else 'arm' if (ansible_facts.architecture | default('')) in \\['arm', 'armv6', 'armv6l'\\]" ansible/roles/ovos_services/defaults/main.yml
    assert_success

    run grep -q "else 'unknown-linux-gnueabihf' if ovos_services_messagebus_target_arch in \\['arm', 'armv7'\\]" ansible/roles/ovos_services/defaults/main.yml
    assert_success
}

@test "listener_systemd_unit_orders_with_core_dependencies_without_prestart_gate" {
    local file="ansible/roles/ovos_services/templates/virtualenv/ovos-listener.service.j2"

    run grep -q "^Requires=ovos.service ovos-messagebus.service ovos-core.service ovos-phal.service$" "$file"
    assert_success

    run grep -q "^After=ovos.service ovos-messagebus.service ovos-core.service ovos-phal.service$" "$file"
    assert_success

    run grep -q "^ExecStartPre=" "$file"
    assert_failure

    run grep -q "^TimeoutStartSec=5min$" "$file"
    assert_success
}

@test "phal_systemd_unit_orders_with_audio_stack_for_user_and_system_scopes" {
    local file="ansible/roles/ovos_services/templates/virtualenv/ovos-phal.service.j2"

    run grep -q "^After=ovos.service ovos-messagebus.service$" "$file"
    assert_success

    run grep -q "^Wants=sound.target$" "$file"
    assert_success

    run grep -q "^After=sound.target$" "$file"
    assert_success

    run grep -F -q "{% set _ovos_sound_server = (ovos_installer_sound_server | default('N/A')) | lower %}" "$file"
    assert_success

    run grep -F -q "{% if _ovos_sound_server == 'pipewire' %}" "$file"
    assert_success

    run grep -q "^Wants=pipewire.service wireplumber.service$" "$file"
    assert_success

    run grep -q "^After=pipewire.service wireplumber.service$" "$file"
    assert_success

    run grep -F -q "{% elif _ovos_sound_server == 'pulseaudio' %}" "$file"
    assert_success

    run grep -q "^Wants=pulseaudio.service$" "$file"
    assert_success

    run grep -q "^After=pulseaudio.service$" "$file"
    assert_success

    run grep -F -q "{% if ansible_facts.system != 'Darwin' and ((ovos_installer_sound_server | default('N/A')) | lower) == 'pipewire' %}" "$file"
    assert_success

    run grep -F -q "ExecStartPre=/bin/bash -c 'for _ovos_retry in {1..30}; do [ -S /run/user/{{ ovos_installer_uid }}/pipewire-0 ] && exit 0; sleep 1; done; echo \"PipeWire socket unavailable: /run/user/{{ ovos_installer_uid }}/pipewire-0\" >&2; exit 1'" "$file"
    assert_success
}

@test "gui_systemd_units_have_ordering_and_no_venv_workdir" {
    run grep -q "^After=ovos.service ovos-messagebus.service$" ansible/roles/ovos_services/templates/virtualenv/ovos-gui-websocket.service.j2
    assert_success

    run grep -q "^After=ovos.service ovos-gui-websocket.service ovos-phal.service$" ansible/roles/ovos_services/templates/virtualenv/ovos-gui.service.j2
    assert_success

    run grep -q "_ovos_headless_display = (ovos_installer_display_server | default('') | lower) in \\['n/a', 'eglfs'\\]" ansible/roles/ovos_services/templates/virtualenv/ovos-gui.service.j2
    assert_success

    run grep -q "QT_QPA_PLATFORM={{ 'eglfs' if _ovos_headless_display else 'wayland;xcb' }}" ansible/roles/ovos_services/templates/virtualenv/ovos-gui.service.j2
    assert_success

    run grep -q "{{ 'ovos-shell' if _ovos_headless_display else 'ovos-gui-app' }}" ansible/roles/ovos_services/templates/virtualenv/ovos-gui.service.j2
    assert_success

    run grep -q "^WorkingDirectory=.*\\.venvs/ovos$" ansible/roles/ovos_services/templates/virtualenv/ovos-gui.service.j2
    assert_failure
}

@test "virtualenv_systemd_units_do_not_force_kill_on_stop" {
    run grep -R -n 'ExecStop=/usr/bin/kill -s KILL \$MAINPID' ansible/roles/ovos_services/templates/virtualenv
    assert_failure
}

@test "launchd_module_uses_plist_basename_not_absolute_path" {
    run grep -q "ovos_services_launchd_plist_name: \"{{ item.label }}.plist\"" ansible/roles/ovos_services/tasks/launchd.yml
    assert_success

    run grep -q "ovos_services_legacy_plist_name: \"{{ item.item }}.plist\"" ansible/roles/ovos_services/tasks/launchd.yml
    assert_success

    run grep -q "plist: \"{{ ovos_services_launchd_plist_name }}\"" ansible/roles/ovos_services/tasks/launchd.yml
    assert_success

    run grep -q "ovos_services_launchd_plist_name: \"{{ item.label }}.plist\"" ansible/roles/ovos_services/handlers/main.yml
    assert_success

    run grep -q "ovos_services_launchd_plist_name: \"{{ item.label }}.plist\"" ansible/roles/ovos_services/tasks/uninstall-launchd.yml
    assert_success

    run grep -q "ovos_services_launchd_plist_name: \"{{ item.item }}.plist\"" ansible/roles/ovos_services/tasks/uninstall-launchd.yml
    assert_success

    run grep -q "plist: \"{{ ovos_services_launchd_plist_name }}\"" ansible/roles/ovos_services/handlers/main.yml
    assert_success

    run grep -q "plist: \"{{ ovos_services_launchd_plist_name }}\"" ansible/roles/ovos_services/tasks/uninstall-launchd.yml
    assert_success

    run grep -q "plist: \"{{ ovos_services_launchd_agents_path }}/{{ item.label }}.plist\"" ansible/roles/ovos_services/tasks/launchd.yml
    assert_failure
}

@test "launchd_install_uses_collection_module_only" {
    run grep -q "community.general.launchd" ansible/roles/ovos_services/tasks/launchd.yml
    assert_success

    run grep -q "launchctl" ansible/roles/ovos_services/tasks/launchd.yml
    assert_failure
}

@test "launchd_install_system_path_tasks_use_privilege_escalation" {
    run bash -c "grep -A8 -F -- \"- name: Copy wrapper-ovos-phal-admin.sh file\" ansible/roles/ovos_services/tasks/launchd.yml | grep -q -- \"become: true\""
    assert_success

    run bash -c "grep -A8 -F -- \"- name: Ensure launchd system daemons directory exists\" ansible/roles/ovos_services/tasks/launchd.yml | grep -q -- \"become: true\""
    assert_success

    run bash -c "grep -A10 -F -- \"- name: Copy OVOS launchd plist files\" ansible/roles/ovos_services/tasks/launchd.yml | grep -q -- \"become: true\""
    assert_success
}

@test "launchd_user_operations_use_configurable_execution_mode" {
    run grep -q "ovos_services_launchd_user_management_mode: user" ansible/roles/ovos_services/defaults/main.yml
    assert_success

    run grep -q "ovos_services_launchd_user_module_become_user" ansible/roles/ovos_services/defaults/main.yml
    assert_success

    run grep -q "ovos_services_launchd_user_lookup_environment" ansible/roles/ovos_services/defaults/main.yml
    assert_success

    run grep -q "ovos_services_launchd_user_module_environment" ansible/roles/ovos_services/defaults/main.yml
    assert_success

    run grep -q "ovos_services_launchd_user_management_mode in \\['root', 'user'\\]" ansible/roles/ovos_services/tasks/assert.yml
    assert_success

    run bash -c "grep -A18 -F -- \"- name: Ensure OVOS launchd user services are enabled and loaded\" ansible/roles/ovos_services/tasks/launchd.yml | grep -q -- \"become_user: \\\"{{ ovos_services_launchd_user_module_become_user }}\\\"\""
    assert_success

    run bash -c "grep -A18 -F -- \"- name: Ensure OVOS launchd user services are enabled and loaded\" ansible/roles/ovos_services/tasks/launchd.yml | grep -q -- \"ovos_services_launchd_user_module_environment\""
    assert_success

    run bash -c "grep -A18 -F -- \"- name: Disable and unload OVOS launchd user services\" ansible/roles/ovos_services/tasks/uninstall-launchd.yml | grep -q -- \"become_user: \\\"{{ ovos_services_launchd_user_module_become_user }}\\\"\""
    assert_success

    run bash -c "grep -A18 -F -- \"- name: Restart OVOS services (launchd user)\" ansible/roles/ovos_services/handlers/main.yml | grep -q -- \"become_user: \\\"{{ ovos_services_launchd_user_module_become_user }}\\\"\""
    assert_success

    run bash -c "grep -A18 -F -- \"- name: Restart OVOS services (launchd user)\" ansible/roles/ovos_services/handlers/main.yml | grep -q -- \"ovos_services_launchd_user_module_environment\""
    assert_success
}

@test "services_repair_runtime_directory_ownership_on_install" {
    run grep -q "ovos_services_user_runtime_dirs" ansible/roles/ovos_services/defaults/main.yml
    assert_success

    run grep -q "ovos_services_launchd_log_dir" ansible/roles/ovos_services/defaults/main.yml
    assert_success

    run grep -q "Ensure user cache root directory exists with correct ownership" ansible/roles/ovos_services/tasks/install.yml
    assert_success

    run grep -q "/.cache" ansible/roles/ovos_services/tasks/install.yml
    assert_success

    run grep -q "/.cache/huggingface" ansible/roles/ovos_services/defaults/main.yml
    assert_success

    run grep -q "/.cache/OCP" ansible/roles/ovos_services/defaults/main.yml
    assert_success

    run grep -q "Ensure OVOS runtime user directories exist" ansible/roles/ovos_services/tasks/install.yml
    assert_success

    run grep -q "Ensure OVOS runtime user directory ownership is corrected recursively" ansible/roles/ovos_services/tasks/install.yml
    assert_success

    run grep -q "recurse: true" ansible/roles/ovos_services/tasks/install.yml
    assert_success
}

@test "services_user_scope_operations_export_user_bus_environment" {
    local systemd_file="ansible/roles/ovos_services/tasks/systemd.yml"
    local uninstall_file="ansible/roles/ovos_services/tasks/uninstall.yml"

    run grep -q "ovos_services_user_bus_environment" ansible/roles/ovos_services/defaults/main.yml
    assert_success

    run grep -q "Ensure systemd user runtime is available" "$systemd_file"
    assert_success

    run grep -q "systemd-user-runtime.yml" "$uninstall_file"
    assert_success

    run grep -q 'environment: "{{ ovos_services_user_bus_environment }}"' ansible/roles/ovos_services/handlers/main.yml
    assert_success

    run grep -q 'environment: "{{ ovos_services_user_bus_environment }}"' ansible/roles/ovos_services/handlers/block-sound.yml
    assert_success

    run grep -q 'environment: "{{ ovos_services_user_bus_environment }}"' "$systemd_file"
    assert_success

    run grep -q 'environment: "{{ ovos_services_user_bus_environment }}"' "$uninstall_file"
    assert_success
}

@test "services_reload_systemd_user_handler_is_defensive_against_missing_user_systemd" {
    local handlers_file="ansible/roles/ovos_services/handlers/main.yml"
    local runtime_file="ansible/roles/ovos_services/tasks/systemd-user-runtime.yml"

    run bash -c 'awk "/^- name: Reload Systemd User$/,/^$/" "$1" | grep -q "failed_when: false"' _ "$handlers_file"
    assert_success

    run bash -c 'awk "/^- name: Reload Systemd User$/,/^$/" "$1" | grep -q "ovos_installer_systemd_scope"' _ "$handlers_file"
    assert_success

    run bash -c 'awk "/^- name: Reload Systemd User$/,/^$/" "$1" | grep -q "ovos_services_user_systemd_available"' _ "$handlers_file"
    assert_success

    run bash -c 'awk "/^- name: Restart OVOS services \(user\)$/,/^$/" "$1" | grep -q "ovos_services_user_systemd_available"' _ "$handlers_file"
    assert_success

    run bash -c 'awk "/^- name: Restart WirePlumber$/,/^$/" "$1" | grep -q "ovos_services_user_systemd_available"' _ "$handlers_file"
    assert_success

    run bash -c 'awk "/^- name: Restart PipeWire$/,/^$/" "$1" | grep -q "ovos_services_user_systemd_available"' _ "$handlers_file"
    assert_success

    run bash -c 'awk "/^- name: Block Start Sound Server \\(PipeWire\\)$/,/^  block:$/" "$1" | grep -q "ovos_services_user_systemd_available"' _ "ansible/roles/ovos_services/handlers/block-sound.yml"
    assert_success

    run bash -c 'awk "/^- name: Block Start Sound Server \\(PulseAudio\\)$/,/^  block:$/" "$1" | grep -q "ovos_services_user_systemd_available"' _ "ansible/roles/ovos_services/handlers/block-sound.yml"
    assert_success

    run grep -q "Warn that user systemd is unavailable" "ansible/roles/ovos_services/tasks/systemd-user-probe.yml"
    assert_success

    run grep -q "register: ovos_services_enable_linger_result" "$runtime_file"
    assert_success

    run grep -q "systemd-user-probe.yml" "$runtime_file"
    assert_success

    run grep -q "ovos_services_user_systemd_available" "ansible/roles/ovos_services/tasks/systemd-user-probe.yml"
    assert_success

    run bash -c 'awk "/^- name: Ensure user systemd instance is running$/,/^$/" "$1" | grep -q "failed_when: false"' _ "$runtime_file"
    assert_success
}

@test "services_user_systemd_is_required_only_for_user_scope_virtualenv" {
    local defaults_file="ansible/roles/ovos_services/defaults/main.yml"
    local systemd_file="ansible/roles/ovos_services/tasks/systemd.yml"
    local runtime_file="ansible/roles/ovos_services/tasks/systemd-user-runtime.yml"
    local uninstall_file="ansible/roles/ovos_services/tasks/uninstall.yml"

    run bash -c 'awk "/^ovos_services_user_systemd_required:/,/^# Set to false/" "$1" | grep -q "ovos_installer_method | default(..)) == .virtualenv."' _ "$defaults_file"
    assert_success

    run grep -q "^ovos_services_user_systemd_strict: true" "$defaults_file"
    assert_success

    run bash -c 'awk "/^    - name: Require user systemd for user-scope virtualenv services$/,/^$/" "$1" | grep -q "ovos_services_user_systemd_required"' _ "$systemd_file"
    assert_success

    run bash -c 'awk "/^    - name: Require user systemd for user-scope virtualenv services$/,/^$/" "$1" | grep -q "ovos_services_user_systemd_strict"' _ "$systemd_file"
    assert_success

    run grep -q "Wait for the user bus socket" "$runtime_file"
    assert_success

    run grep -q "systemd-user-probe.yml" "$runtime_file"
    assert_success

    run grep -q "register: ovos_services_user_systemd_probe" "ansible/roles/ovos_services/tasks/systemd-user-probe.yml"
    assert_success

    # Container installs never import systemd.yml, so they must probe on their own.
    run bash -c 'awk "/^- name: Probe user systemd availability for container installs$/,/^$/" "$1" | grep -q "containers"' _ "ansible/roles/ovos_services/tasks/install.yml"
    assert_success

    run bash -c 'awk "/^    - name: Enable and start OVOS and\/or HiveMind systemd units$/,0" "$1" | grep -q "ovos_services_user_systemd_strict"' _ "$systemd_file"
    assert_success

    # Uninstall imports the runtime file and must never fail on a missing bus.
    run grep -q "Require user systemd" "$uninstall_file"
    assert_failure
}

@test "launchd_system_scope_uses_root_owned_homes" {
    run grep -q "'/var/root' if item.scope == 'system'" ansible/roles/ovos_services/templates/launchd/service.plist.j2
    assert_success

    run grep -q "ovos_services_admin_xdg_cache_home if item.scope == 'system'" ansible/roles/ovos_services/templates/launchd/service.plist.j2
    assert_success

    run grep -q "ovos_services_admin_xdg_config_home if item.scope == 'system'" ansible/roles/ovos_services/templates/launchd/service.plist.j2
    assert_success
}

@test "launchd_template_omits_empty_extra_environment_entries" {
    run grep -q "_ovos_launchd_env_value = env_value | string | trim" ansible/roles/ovos_services/templates/launchd/service.plist.j2
    assert_success

    run grep -q "_ovos_launchd_env_value | length" ansible/roles/ovos_services/templates/launchd/service.plist.j2
    assert_success
}

@test "launchd_shell_wrapper_is_installed_and_removed_cleanly" {
    run test -f ansible/roles/ovos_services/templates/launchd/ovos-launchd.zsh.j2
    assert_success

    run grep -q "ovos_services_launchd_wrapper_template" ansible/roles/ovos_services/defaults/main.yml
    assert_success

    run grep -q "ovos_services_launchd_wrapper_path" ansible/roles/ovos_services/defaults/main.yml
    assert_success

    run grep -q "ovos_services_launchd_shell_init_file" ansible/roles/ovos_services/defaults/main.yml
    assert_success

    run grep -q "Install OVOS launchd zsh wrapper" ansible/roles/ovos_services/tasks/launchd.yml
    assert_success

    run grep -q "Ensure zsh sources OVOS launchd wrapper" ansible/roles/ovos_services/tasks/launchd.yml
    assert_success

    run grep -q "ovos_services_launchd_shell_marker" ansible/roles/ovos_services/defaults/main.yml
    assert_success

    run grep -q "ovos_services_launchd_shell_marker" ansible/roles/ovos_services/tasks/launchd.yml
    assert_success

    run grep -q "Remove OVOS launchd wrapper source block from shell init file" ansible/roles/ovos_services/tasks/uninstall-launchd.yml
    assert_success

    run grep -q "Remove OVOS launchd shell wrapper" ansible/roles/ovos_services/tasks/uninstall-launchd.yml
    assert_success

    run grep -q "ovos() {" ansible/roles/ovos_services/templates/launchd/ovos-launchd.zsh.j2
    assert_success

    run grep -q "start|stop|restart|status" ansible/roles/ovos_services/templates/launchd/ovos-launchd.zsh.j2
    assert_success
}

@test "launchd_keepalive_restarts_on_failure" {
    run grep -q "ovos_services_launchd_restart_on_failure: true" ansible/roles/ovos_services/defaults/main.yml
    assert_success

    run grep -q "ovos_services_launchd_restart_on_failure" ansible/roles/ovos_services/templates/launchd/service.plist.j2
    assert_success

    run grep -q "{% if ovos_services_launchd_restart_on_failure | default(true) | bool %}" ansible/roles/ovos_services/templates/launchd/service.plist.j2
    assert_success

    run grep -q "{% elif ovos_services_launchd_keep_alive | bool %}" ansible/roles/ovos_services/templates/launchd/service.plist.j2
    assert_success

    run grep -q "<key>SuccessfulExit</key>" ansible/roles/ovos_services/templates/launchd/service.plist.j2
    assert_success

    run grep -q "<false/>" ansible/roles/ovos_services/templates/launchd/service.plist.j2
    assert_success
}


@test "launchd_restarts_do_not_wait_five_seconds_for_each_service" {
    local handlers="ansible/roles/ovos_services/handlers/main.yml"
    run grep -c -F "state: \"{{ 'reloaded' if ovos_services_launchd_run_at_load | bool else 'restarted' }}\"" "$handlers"
    assert_success
    assert_output "2"
    # Reloading only restarts a service because it starts on load.
    run grep -q -x "ovos_services_launchd_run_at_load: true" ansible/roles/ovos_services/defaults/main.yml
    assert_success
}

@test "user_services_do_not_reload_with_a_signal_that_ends_them" {
    # No service handles SIGHUP, so it ends the process, and systemd counts that
    # as a clean exit that Restart=on-failure leaves alone.
    local units="ansible/roles/ovos_services/templates/virtualenv"
    run bash -c "grep -l '^ExecReload[[:space:]]*=.*HUP' $units/*.service.j2"
    assert_output ""
}

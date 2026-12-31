#!/usr/bin/env bats

load quality_helper

@test "installer_includes_containers_role_only_for_containers_method" {
    local file="ansible/roles/ovos_installer/tasks/main.yml"

    run bash -c "grep -A6 -F -- \"- name: Include ovos_containers role\" \"$file\" | grep -F -q -- \"ovos_installer_method == \\\"containers\\\"\""
    assert_success

    run bash -c "grep -A6 -F -- \"- name: Include ovos_containers role\" \"$file\" | grep -F -q -- \"ovos_installer_is_cleaning\""
    assert_failure
}

@test "setup_creates_files_others_can_read_whatever_umask_it_was_started_under" {
    # A launcher ran setup.sh under umask 077: the installer virtualenv came out
    # root's alone, and the first task run as the user failed with "Permission
    # denied" on its Python. setup.sh sets root's usual umask before it creates
    # anything, so whoever starts it cannot change that.
    run awk '
        /^umask 022$/ && !set { set = NR }
        /^(detect_user|note_root_ansible_state|delete_log|create_python_venv|state_directory)$/ && !first { first = NR }
        END { if (!set) { print "no umask 022"; exit 1 }
              if (first && set > first) { print "umask 022 comes after line " first; exit 1 } }
    ' setup.sh
    assert_success
}

@test "a_failed_homebrew_install_on_macos_is_tried_again_and_says_why" {
    # The homebrew module keeps only brew's stderr: "the brew link step did not
    # complete successfully", with what it collided with lost on stdout.
    local file="ansible/roles/ovos_virtualenv/tasks/packages.yml"
    run bash -c "awk '/- name: Install the virtualenv package requirements \\(ovos\\/hivemind\\) on macOS/,/- name: Persist tracked virtualenv package ownership \\(macOS\\)/' '$file'"
    assert_success
    assert_output --partial "rescue:"
    assert_output --partial "argv: \"{{ ['brew', 'install', '--formula'] + ovos_virtualenv_macos_packages }}\""
    assert_output --partial "- name: Show what Homebrew said"
    assert_output --partial "when: ovos_virtualenv_brew_again.rc != 0"
}

@test "roles_use_ansible_core_2_17_compatible_cleaning_flow" {
    run grep -R -nE "(^|[[:space:]-])(ansible\\.builtin\\.)?meta:[[:space:]]*end_role([[:space:]]|$)" ansible/roles
    assert_failure
}

@test "setup_resets_previous_run_reboot_request_before_running_ansible" {
    local setup_file="setup.sh"
    local common_file="utils/common.sh"

    run grep -q '^function reset_reboot_request_for_current_run()' "$common_file"
    assert_success

    run bash -c "trap_line=\$(grep -n 'trap cleanup_installer_runtime EXIT' '$setup_file' | head -n1 | cut -d: -f1); detect_user_line=\$(grep -n '^detect_user$' '$setup_file' | head -n1 | cut -d: -f1); clear_line=\$(grep -n 'reset_reboot_request_for_current_run$' '$setup_file' | head -n1 | cut -d: -f1); start_line=\$(grep -n -F 'log_info \"\${STATUS_MARK} Starting Ansible playbook' '$setup_file' | head -n1 | cut -d: -f1); [ -n \"\$trap_line\" ] && [ -n \"\$detect_user_line\" ] && [ -n \"\$clear_line\" ] && [ -n \"\$start_line\" ] && [ \"\$trap_line\" -lt \"\$clear_line\" ] && [ \"\$detect_user_line\" -lt \"\$clear_line\" ] && [ \"\$clear_line\" -lt \"\$start_line\" ]"
    assert_success
}

@test "setup_uses_shared_reboot_helper_for_successful_runs" {
    local setup_file="setup.sh"
    local common_file="utils/common.sh"

    run grep -q '^function reboot_if_requested()' "$common_file"
    assert_success

    run grep -F -q 'if ! reboot_if_requested; then' "$setup_file"
    assert_success

    run bash -c "[ \"\$(grep -c 'shutdown -r now' '$common_file')\" -eq 1 ]"
    assert_success

    run grep -F -q 'Leaving $REBOOT_FILE_PATH in place.' "$common_file"
    assert_success
}

@test "setup_exports_collection_paths_for_launchd_module_resolution" {
    run grep -q "ANSIBLE_COLLECTIONS_PATH" setup.sh
    assert_success

    run grep -F -q '${PWD}/.ansible/collections' setup.sh
    assert_success

    run grep -q "/var/root/.ansible/collections" setup.sh
    assert_success
}

@test "install_ansible_installs_collections_to_repo_local_path" {
    run grep -F -q 'collections_path="${PWD}/.ansible/collections"' utils/common.sh
    assert_success

    run grep -F -q -- '--collections-path "$collections_path"' utils/common.sh
    assert_success
}

@test "install_ansible_reuses_collections_cache_when_enabled" {
    run grep -F -q 'collections_stamp="${collections_path}/.requirements.checksum"' utils/common.sh
    assert_success

    run grep -F -q 'if [ "${REUSE_CACHED_ARTIFACTS:-false}" == "true" ] && [ -f "$collections_stamp" ]; then' utils/common.sh
    assert_success

    run grep -F -q 'required_collections_present "$collections_path" "$requirements_file"' utils/common.sh
    assert_success
}

@test "install_ansible_reuses_python_packages_when_enabled" {
    run grep -F -q 'python_packages_match_versions "$VENV_PATH/bin/python3" "${ansible_packages[@]}"' utils/common.sh
    assert_success

    run grep -F -q '[info] Reusing cached ansible python packages from ${VENV_PATH}' utils/common.sh
    assert_success
}

@test "create_python_venv_reuses_cached_virtualenv_when_valid" {
    run grep -F -q "function installer_venv_is_reusable()" utils/common.sh
    assert_success

    run grep -F -q 'if [ "$reuse_cached_artifacts" == "true" ] && installer_venv_is_reusable "$VENV_PATH" "$PYTHON"; then' utils/common.sh
    assert_success

    run grep -F -q "function python_version_major_minor()" utils/common.sh
    assert_success

    run grep -F -q 'local venv_python_cmd="${PYTHON_CMD:-python3}"' utils/common.sh
    assert_success

    run grep -F -q '"$venv_python_cmd" -m venv "$VENV_PATH"' utils/common.sh
    assert_success

    run grep -F -q 'if [ "$venv_reused" != "true" ]; then' utils/common.sh
    assert_success
}

@test "create_python_venv_bootstrap_installs_are_cache_aware" {
    # Both variants still exist; the floor moved into uv_minimum_version because the
    # alpha channel needs uv 0.12 (see alpha_installs_let_uv_resolve_pre_releases).
    run grep -F -q 'run_with_errexit_guard pip3 install "uv>=${uv_minimum_version}"' utils/common.sh
    assert_success

    run grep -F -q 'run_with_errexit_guard pip3 install --no-cache-dir "uv>=${uv_minimum_version}"' utils/common.sh
    assert_success

    run grep -F -q '$PIP_COMMAND install --upgrade pip setuptools' utils/common.sh
    assert_success
}

@test "installer_uses_temporary_pip_config_override_instead_of_mutating_etc_pip_conf" {
    run grep -F -q "function prepare_installer_pip_config()" utils/common.sh
    assert_success

    run grep -F -q 'ovos_installer_pip_config_file=${PIP_CONFIG_FILE:-}' setup.sh
    assert_success

    run grep -q "PIP_CONFIG_FILE" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success

    run grep -q "Restore /etc/pip.conf configuration" ansible/roles/ovos_finalize/tasks/main.yml
    assert_failure

    run grep -F -q "sed -e '/extra-index/ s/^#*/#/g' -i /etc/pip.conf" utils/common.sh
    assert_failure

    run grep -F -q 'if [ "${ARCH:-}" != "aarch64" ]; then' utils/common.sh
    assert_success

    run grep -F -q 'RASPBERRYPI_MODEL:-}" != *"Raspberry Pi 5"*' utils/common.sh
    assert_failure
}

@test "setup_downloads_yq_only_when_scenario_file_exists" {
    run grep -F -q "detect_scenario" setup.sh
    assert_success

    run grep -Eq "^[[:space:]]*download_yq([[:space:]]|$)" setup.sh
    assert_failure
}

@test "setup_uses_runtime_lock_and_signal_cleanup_hooks" {
    run grep -F -q "acquire_installer_lock" setup.sh
    assert_success

    run grep -F -q "trap cleanup_installer_runtime EXIT" setup.sh
    assert_success

    run grep -F -q "trap 'exit_with_signal_code 130' INT" setup.sh
    assert_success

    run grep -F -q "trap 'exit_with_signal_code 143' TERM" setup.sh
    assert_success
}

@test "setup_keeps_ansible_color_in_terminal_and_plain_text_in_logs" {
    run grep -F -q "function strip_ansi_stream()" utils/common.sh
    assert_success

    run grep -F -q "if [ -t 1 ]; then" setup.sh
    assert_success

    run bash -c "grep -A4 -F -- \"if [ -t 1 ]; then\" setup.sh | grep -F -q -- \"export ANSIBLE_FORCE_COLOR=true\""
    assert_success

    run bash -c "grep -A4 -F -- \"if [ -t 1 ]; then\" setup.sh | grep -F -q -- \"export PY_COLORS=1\""
    assert_success

    run bash -c "grep -A4 -F -- \"if [ -t 1 ]; then\" setup.sh | grep -F -q -- \"unset ANSIBLE_NOCOLOR || true\""
    assert_success

    run grep -F -q "export ANSIBLE_NOCOLOR=true" setup.sh
    assert_success

    run grep -F -q 'mkfifo "$ansi_log_pipe"' setup.sh
    assert_success

    run grep -F -q 'tee -a "$LOG_FILE"' setup.sh
    assert_success

    run grep -F -q 'pipeline_status=("${PIPESTATUS[@]}")' setup.sh
    assert_success

    run grep -F -q 'tee_rc="${pipeline_status[1]}"' setup.sh
    assert_success

    run grep -F -q 'wait "$ansi_log_pipe_pid" || strip_rc="$?"' setup.sh
    assert_success

    run grep -F -q 'log_error "Failed to write Ansible output to $LOG_FILE."' setup.sh
    assert_success
}

@test "setup_normalizes_gui_support_before_ansible" {
    run grep -F -q "normalize_feature_gui_support" setup.sh
    assert_success

    run bash -c 'normalize_line=$(grep -n "normalize_feature_gui_support" setup.sh | head -1 | cut -d: -f1); ansible_line=$(grep -n "ansible_command=(" setup.sh | head -1 | cut -d: -f1); [ -n "$normalize_line" ] && [ -n "$ansible_line" ] && [ "$normalize_line" -lt "$ansible_line" ]'
    assert_success

    run grep -F -q 'ovos_installer_feature_gui=${FEATURE_GUI}' setup.sh
    assert_success
}

@test "common_defines_installer_lock_and_cleanup_helpers" {
    run grep -F -q "function acquire_installer_lock()" utils/common.sh
    assert_success

    run grep -F -q "function release_installer_lock()" utils/common.sh
    assert_success

    run grep -F -q "function cleanup_installer_runtime()" utils/common.sh
    assert_success

    run grep -F -q "function exit_with_signal_code()" utils/common.sh
    assert_success
}

@test "scenario_validation_checks_required_keys_explicitly" {
    local file="utils/scenario.sh"

    run grep -q "declare -a required_options=(" "$file"
    assert_success

    run grep -q "share_usage_telemetry" "$file"
    assert_success

    run grep -q 'for required_option in "\${required_options\[@\]}"; do' "$file"
    assert_success

    run grep -q '\${options\[\$required_option\]+x}' "$file"
    assert_success

    run grep -q '\-lt 7' "$file"
    assert_failure
}

@test "detect_existing_instance_uses_runtime_helper" {
    run grep -F -q "function container_runtime_has_ovos_instance()" utils/common.sh
    assert_success

    run grep -F -q 'container_runtime_has_ovos_instance docker "Docker" "$name_regex"' utils/common.sh
    assert_success

    run grep -F -q 'container_runtime_has_ovos_instance podman "Podman" "$name_regex"' utils/common.sh
    assert_success
}

@test "every_collection_the_playbook_names_is_in_its_requirements" {
    # The installer ships ansible-core alone, so an undeclared collection is missing.
    run python3 - <<'PY'
import pathlib, re, yaml
requirements = yaml.safe_load(pathlib.Path("ansible/requirements.yml").read_text())
declared = {collection["name"] for collection in requirements["collections"]}
declared.add("ansible.builtin")
module = re.compile(r"^\s*(?:- )?([a-z_]+\.[a-z_]+)\.[a-z0-9_]+:(?:\s|$)", re.M)
plugin = re.compile(r"(?:lookup|query)\(\s*['\"]([a-z_]+\.[a-z_]+)\.|\|[ \t]*([a-z_]+\.[a-z_]+)\.[a-z0-9_]+")
for path in pathlib.Path("ansible").rglob("*"):
    if path.suffix not in (".yml", ".j2"):
        continue
    text = path.read_text()
    used = set(module.findall(text)) if path.parent.name in ("tasks", "handlers") else set()
    used |= {name for pair in plugin.findall(text) for name in pair if name}
    for name in sorted(used - declared):
        print(f"{path}: {name}")
PY
    assert_success
    assert_output ""
}

@test "pipelining_applies_to_the_local_connection_the_playbook_uses" {
    run awk '/^\[/ { section = $0 } /^pipelining *= *True/ { print section }' ansible.cfg
    assert_output "[connection]"
}

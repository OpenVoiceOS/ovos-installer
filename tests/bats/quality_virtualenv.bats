#!/usr/bin/env bats

load quality_helper

@test "virtualenv_pins_setuptools_for_pkg_resources" {
    # setuptools>=82 dropped pkg_resources, which breaks ovos_plugin_manager imports.
    run grep -q "ovos_installer_setuptools_package" ansible/roles/ovos_installer/defaults/main.yml
    assert_success

    run grep -q "ovos_virtualenv_setuptools_package" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success

    # Guard against regression to an unpinned setuptools upgrade.
    run grep -q "pip install -U pip setuptools wheel" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_failure

    run grep -q "ovos_virtualenv_setuptools_package" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_success
}

@test "virtualenv_numpy_default_tracks_python_abi" {
    local file="ansible/roles/ovos_virtualenv/defaults/main.yml"

    run grep -F -q "(ovos_virtualenv_venv_python_minor | int) >= 13" "$file"
    assert_success

    run grep -F -q "'numpy>=2.1,<3'" "$file"
    assert_success

    run grep -F -q "'numpy==1.26.4'" "$file"
    assert_success
}

@test "virtualenv_runtime_bootstrap_numpy_uses_venv_python_version" {
    local file="ansible/roles/ovos_virtualenv/tasks/venv.yml"

    run grep -q "Detect OVOS venv runtime Python version" "$file"
    assert_success

    run bash -c "grep -A8 -F -- \"- name: Detect OVOS venv runtime Python version\" \"$file\" | grep -q -- '{{ ovos_virtualenv_path }}/bin/python'"
    assert_success

    run grep -q "Resolve runtime bootstrap numpy package from OVOS venv Python" "$file"
    assert_success

    run grep -q "ovos_virtualenv_runtime_numpy_package" "$file"
    assert_success

    run grep -q "'numpy>=2.1,<3'" "$file"
    assert_success
}

@test "rust_messagebus_download_uses_checksum_verification" {
    run grep -q "ovos_virtualenv_rust_messagebus_version: v2.1.1" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success

    run grep -q "ovos_virtualenv_rust_messagebus_archive_checksum" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success

    run grep -q "ovos_virtualenv_rust_messagebus_archive_checksums" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success

    run grep -q "ovos_messagebus-aarch64-apple-darwin.tar.gz" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success

    run grep -q "ovos_messagebus-x86_64-apple-darwin.tar.gz" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success

    run grep -q "armv7l" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success

    run grep -q "unknown-linux-gnueabihf" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success

    run grep -q "ansible.builtin.get_url" ansible/roles/ovos_virtualenv/tasks/bus.yml
    assert_success

    run grep -q "checksum: \"{{ ovos_virtualenv_rust_messagebus_archive_checksum }}\"" ansible/roles/ovos_virtualenv/tasks/bus.yml
    assert_success

    run grep -q "Assert Rust messagebus checksum is available for selected target/version" ansible/roles/ovos_virtualenv/tasks/bus.yml
    assert_success

    run grep -q "Check Rust messagebus binary presence" ansible/roles/ovos_virtualenv/tasks/bus.yml
    assert_success

    run grep -q "ovos_virtualenv_rust_messagebus_download is changed" ansible/roles/ovos_virtualenv/tasks/bus.yml
    assert_success

    run grep -q "ovos_virtualenv_rust_messagebus_binary_stat.stat.exists" ansible/roles/ovos_virtualenv/tasks/bus.yml
    assert_success

    run grep -q "Extract Rust messagebus archive with tar" ansible/roles/ovos_virtualenv/tasks/bus.yml
    assert_success

    run grep -q -- "- -xzf" ansible/roles/ovos_virtualenv/tasks/bus.yml
    assert_success

    run bash -c "grep -A6 -F -- \"- name: Ensure custom Rust messagebus archive directory exists\" ansible/roles/ovos_virtualenv/tasks/bus.yml | grep -q -- \"mode: \\\"0755\\\"\""
    assert_success

    run grep -F -q "(ovos_virtualenv_rust_messagebus_archive_path | dirname) != '/tmp'" ansible/roles/ovos_virtualenv/tasks/bus.yml
    assert_success

    run grep -q "Remove Rust messagebus archive after extraction" ansible/roles/ovos_virtualenv/tasks/bus.yml
    assert_failure
}

@test "macos_homebrew_uses_espeak_ng_formula" {
    run grep -q -- "- espeak-ng" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success

    run grep -q -- "- espeak$" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_failure
}

@test "macos_homebrew_installs_brightness_formula" {
    run grep -Eq -- '^[[:space:]]*-[[:space:]]*brightness[[:space:]]*$' ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success
}

@test "macos_fann_build_env_is_exported_for_uv_install" {
    run grep -q "ovos_virtualenv_macos_fann_linker_flags" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success

    run grep -q "ovos_virtualenv_macos_fann_library_path" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success

    run grep -q "ovos_virtualenv_macos_fann_pkg_config_path" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success

    run grep -q "'LDFLAGS': ovos_virtualenv_macos_fann_linker_flags" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_success

    run grep -q "'LIBRARY_PATH': ovos_virtualenv_macos_fann_library_path" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_success

    run grep -q "'PKG_CONFIG_PATH': ovos_virtualenv_macos_fann_pkg_config_path" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_success
}

@test "virtualenv_uv_uses_dedicated_cache_directory" {
    run grep -q "ovos_virtualenv_uv_cache_dir" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success

    run grep -q "ovos_virtualenv_uv_environment" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success

    run grep -q "'UV_CACHE_DIR': ovos_virtualenv_uv_cache_dir" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success

    run grep -q "Ensure dedicated uv cache directory exists" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_success

    run grep -q "environment: \"{{ ovos_virtualenv_uv_environment }}\"" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_success
}

@test "virtualenv_caches_constraints_file_and_uses_local_constraints_for_uv" {
    local defaults_file="ansible/roles/ovos_virtualenv/defaults/main.yml"
    local tasks_file="ansible/roles/ovos_virtualenv/tasks/venv.yml"
    # The fetch itself moved to constraints.yml so the package tasks can read
    # the channel pin before installing anything; venv.yml still consumes it.
    local constraints_file="ansible/roles/ovos_virtualenv/tasks/constraints.yml"

    run grep -q "ovos_virtualenv_constraints_url" "$defaults_file"
    assert_success

    run grep -q "ovos_virtualenv_constraints_path" "$defaults_file"
    assert_success

    run grep -q "ovos_virtualenv_constraints_refresh_interval" "$defaults_file"
    assert_success

    run grep -q "ovos_virtualenv_constraints_force_sync" "$defaults_file"
    assert_success

    run grep -q "ovos_virtualenv_uv_install_retries" "$defaults_file"
    assert_success

    run grep -q "ovos_virtualenv_uv_install_delay" "$defaults_file"
    assert_success

    run grep -q "Check cached OVOS constraints file" "$constraints_file"
    assert_success

    run grep -q "Cache OVOS constraints file" "$constraints_file"
    assert_success

    run bash -c "grep -A6 -F -- \"- name: Install Open Voice OS in Python venv\" \"$tasks_file\" | grep -F -q -- \"--constraint {{ ovos_virtualenv_constraints_path }}\""
    assert_success

    run grep -q "retries: \"{{ ovos_virtualenv_uv_install_retries | int }}\"" "$tasks_file"
    assert_success

    run grep -q "delay: \"{{ ovos_virtualenv_uv_install_delay | int }}\"" "$tasks_file"
    assert_success
}

@test "virtualenv_uv_uses_consistent_exec_path_with_homebrew_prefixes" {
    run grep -q "ovos_virtualenv_installer_venv_path" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success

    run grep -q "ovos_virtualenv_uv_exec_path" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success

    run grep -q "/opt/homebrew/bin:/usr/local/bin" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success

    run grep -q "'PATH': ovos_virtualenv_uv_exec_path" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success
}

@test "virtualenv_runs_the_uv_setup_sh_checked_not_the_users" {
    # On a distribution that packages uv, setup.sh checks /usr/bin/uv and the installer
    # venv gets none. The playbook found uv by name, and the next one on its PATH was
    # ~/.local/bin/uv: on one EndeavourOS desktop a wrapper that refuses to install into
    # ~/.venvs, so every install failed at "Install Open Voice OS in Python venv".
    # create_python_venv hands over a uv by path, one the user can run (tests in
    # virtualenv.bats), and records the version of that very one.
    run grep -F -q 'if ! resolve_installer_uv "$uv_minimum_version"; then' utils/common.sh
    assert_success
    run grep -F -q 'OVOS_INSTALLER_UV_VERSION="$("$OVOS_INSTALLER_UV_BIN" --version' utils/common.sh
    assert_success
    run grep -F -q -- '-e "ovos_installer_uv_bin=${OVOS_INSTALLER_UV_BIN:-}"' setup.sh
    assert_success

    # The checked uv is linked alone into a directory that leads the PATH every uv
    # command runs with, ahead of the installer venv and ~/.local/bin.
    local defaults="ansible/roles/ovos_virtualenv/defaults/main.yml"
    run grep -F -q 'ovos_virtualenv_uv_exec_path: "{{ ovos_virtualenv_uv_link_dir }}:{{ ovos_virtualenv_installer_venv_path }}/bin:{{ ovos_installer_user_home }}/.local/bin:' "$defaults"
    assert_success
    # Beside the uv cache, in the directory the uninstall removes. Not in the installer
    # venv: the Arch job hands the OVOS venv's path as that, and a uv-bin made there
    # before the venv exists makes `uv venv` refuse an existing directory.
    run grep -F -q 'ovos_virtualenv_uv_link_dir: "{{ ovos_installer_user_home }}/.ovos-installer/uv-bin"' "$defaults"
    assert_success
    run grep -F -q '"{{ ovos_installer_user_home }}/.ovos-installer"' ansible/roles/ovos_services/defaults/main.yml
    assert_success

    # ...and before the first task that runs uv.
    local tasks="ansible/roles/ovos_virtualenv/tasks/venv.yml"
    local link_line first_uv_line
    link_line=$(grep -n -F -- "- name: Put the uv setup.sh checked first on the installer's PATH" "$tasks" | cut -d: -f1)
    first_uv_line=$(grep -n -E 'cmd: .*\buv |moreati\.uv\.' "$tasks" | head -1 | cut -d: -f1)
    [ -n "$link_line" ] && [ -n "$first_uv_line" ]
    [ "$link_line" -lt "$first_uv_line" ]

    # A uv the user cannot run stops the role: going on would look uv up by name again.
    run bash -c "grep -A3 -F -- '- name: Stop if the user cannot run the uv setup.sh checked' '$tasks' | grep -F -q 'ovos_virtualenv_uv_bin_check.rc == 0'"
    assert_success
    # A run given no uv removes the link an earlier run left, so it cannot come first.
    run grep -F -q -- "- name: Remove the uv link an earlier run left" "$tasks"
    assert_success
}

@test "the_aur_build_retries_the_network" {
    # kewlfft.aur clones and builds from aur.archlinux.org inside the module, so a
    # dropped connection there (http.client.RemoteDisconnected) fails the whole
    # install with nothing retried - it took out the Arch CI job on a good commit.
    local packages_file="ansible/roles/ovos_virtualenv/tasks/packages.yml"
    local aur_task
    aur_task="$(mktemp "${BATS_TEST_TMPDIR:-/tmp}/aur_task.XXXXXX.yml")"

    run awk '/- name: Handle fann package from AUR/{found=1} found{print} found && /^  tags:/{exit}' "$packages_file"
    assert_success
    printf "%s\n" "$output" > "$aur_task"

    run grep -q "until: ovos_virtualenv_aur_package_install_result is success" "$aur_task"
    assert_success

    run grep -q "retries:" "$aur_task"
    assert_success

    run grep -q "delay:" "$aur_task"
    assert_success

    # The counts stay overridable the same way every other retried step is.
    run grep -q "ovos_virtualenv_aur_install_retries:" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success

    run grep -q "ovos_virtualenv_aur_install_delay:" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success

    rm -f "$aur_task"
}

@test "the_padatious_cache_clone_retries_the_network" {
    # The macOS Intel job on main failed on a good commit when github.com did not
    # answer for 75 s during this clone (git ls-remote, rc 128), and nothing retried.
    local tasks_file="ansible/roles/ovos_virtualenv/tasks/intent_cache.yml"
    local clone_task
    clone_task="$(mktemp "${BATS_TEST_TMPDIR:-/tmp}/padatious_clone.XXXXXX.yml")"

    run awk '/- name: Checkout padatious cache repository/{found=1; print; next} found && /^- name:/{exit} found{print}' "$tasks_file"
    assert_success
    printf "%s\n" "$output" > "$clone_task"

    run grep -q "ansible.builtin.git:" "$clone_task"
    assert_success

    run grep -q "until: ovos_virtualenv_padatious_cache_checkout is success" "$clone_task"
    assert_success

    run grep -q "retries: \"{{ ovos_virtualenv_padatious_cache_clone_retries | int }}\"" "$clone_task"
    assert_success

    run grep -q "delay: \"{{ ovos_virtualenv_padatious_cache_clone_delay | int }}\"" "$clone_task"
    assert_success

    # The counts stay overridable the same way every other retried step is.
    run grep -q "ovos_virtualenv_padatious_cache_clone_retries:.*ovos_installer_padatious_cache_clone_retries" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success

    run grep -q "ovos_virtualenv_padatious_cache_clone_delay:.*ovos_installer_padatious_cache_clone_delay" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success

    rm -f "$clone_task"
}

@test "virtualenv_uv_prerelease_gating_uses_target_venv_python" {
    run grep -q "ovos_installer_venv_python_parts" ansible/roles/ovos_installer/defaults/main.yml
    assert_success

    run grep -q "ovos_installer_venv_python_major" ansible/roles/ovos_installer/defaults/main.yml
    assert_success

    run grep -q "ovos_installer_venv_python_minor" ansible/roles/ovos_installer/defaults/main.yml
    assert_success

    run grep -q "ovos_installer_venv_python_parts\\[1:\\] | first | default('0')" ansible/roles/ovos_installer/defaults/main.yml
    assert_success

    # Asserted as components rather than as one pinned line: the expression also
    # answers true for the alpha channel now (see
    # alpha_installs_let_uv_resolve_pre_releases), and what this test is about is
    # which interpreter the version comes from - the target venv, not the controller.
    run bash -c "grep -A10 -F -- 'ovos_installer_uv_allow_prerelease' ansible/roles/ovos_installer/defaults/main.yml | grep -q -- '(ovos_installer_venv_python_major | int) == 3'"
    assert_success

    run bash -c "grep -A10 -F -- 'ovos_installer_uv_allow_prerelease' ansible/roles/ovos_installer/defaults/main.yml | grep -q -- '(ovos_installer_venv_python_minor | int) >= 13'"
    assert_success

    run grep -q "ansible_facts.python.version" ansible/roles/ovos_installer/defaults/main.yml
    assert_failure

    run grep -q "ovos_virtualenv_venv_python_parts" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success

    run grep -q "ovos_virtualenv_venv_python_major" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success

    run grep -q "ovos_virtualenv_venv_python_minor" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success

    run grep -q "ovos_virtualenv_venv_python_parts\\[1:\\] | first | default('0')" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success

    run grep -q "((ovos_virtualenv_venv_python_major | int) == 3)" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success

    run grep -q "((ovos_virtualenv_venv_python_minor | int) >= 13)" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success

    run bash -c "grep -A8 -F -- \"ovos_virtualenv_uv_allow_prerelease\" ansible/roles/ovos_virtualenv/defaults/main.yml | grep -q -- \"ansible_facts.python\""
    assert_failure
}

@test "the_virtualenv_remembers_the_channel_it_was_installed_from" {
    # The activate script exports PIP_CONSTRAINT, which only helps somebody who
    # activated first. ~/.venvs/ovos/bin/pip from a plain shell gets nothing, and a
    # bare "pip install <skill>" then resolves against PyPI alone: the newest release
    # of a skill is often an older one that caps ovos-workshop below what this install
    # runs, pip downgrades it under a running ovos-core, and ovos-core stops importing.
    #
    # pip reads <venv>/pip.conf on every invocation of that pip, activated or not, so
    # the channel is remembered instead of retyped.
    local tpl="ansible/roles/ovos_virtualenv/templates/pip.conf.j2"
    [ -f "$tpl" ]

    # It points at the copy inside the virtualenv, not at the URL. A constraint pip
    # cannot fetch fails every install in the environment, including ones that need no
    # constraint at all, so an offline box or a GitHub outage would otherwise take
    # "pip install" with it.
    run grep -q "ovos_virtualenv_constraints_local_path" "$tpl"
    assert_success

    run grep -q "ovos_virtualenv_constraints_url" "$tpl"
    assert_failure

    run bash -c "grep -F -- 'ovos_virtualenv_constraints_local_path:' ansible/roles/ovos_virtualenv/defaults/main.yml | grep -q 'ovos_virtualenv_path'"
    assert_success

    # The activate script uses the same copy, so an activated shell and a bare
    # <venv>/bin/pip resolve against the same file rather than two sources.
    run bash -c "grep -A4 -F -- '_ovos_release:' ansible/roles/ovos_virtualenv/tasks/venv.yml | grep -q 'ovos_virtualenv_constraints_local_path'"
    assert_success

    run grep -q "Keep the channel's constraints inside the virtualenv" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_success

    # It has to land inside the virtualenv, which is the path pip consults.
    run bash -c "grep -F -- 'ovos_virtualenv_pip_conf_path:' ansible/roles/ovos_virtualenv/defaults/main.yml | grep -q 'ovos_virtualenv_path'"
    assert_success

    run bash -c "grep -F -- 'ovos_virtualenv_pip_conf_path:' ansible/roles/ovos_virtualenv/defaults/main.yml | grep -q 'pip.conf'"
    assert_success

    run grep -q "ovos_virtualenv_pip_conf_path" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_success

    # Rendered and parsed the way pip parses it: an INI file whose global.constraint is
    # this installation's channel file.
    if ! python3 -c 'import jinja2' 2>/dev/null; then
        skip "jinja2 is not available"
    fi
    run python3 -c "
import configparser, io
from jinja2 import Environment, FileSystemLoader
env = Environment(loader=FileSystemLoader('ansible/roles/ovos_virtualenv/templates'), keep_trailing_newline=True)
out = env.get_template('pip.conf.j2').render(
    ovos_virtualenv_constraints_local_path='/opt/venv/constraints.txt')
cfg = configparser.ConfigParser()
cfg.read_string(out)
print('constraint=' + cfg['global']['constraint'])
"
    assert_success
    assert_output --partial "constraint=/opt/venv/constraints.txt"

    # The copy is gated on a stat taken here, not on the one constraints.yml took
    # before the download: that one says the file is absent on a first run, the copy
    # would be skipped, and pip.conf would point at a file that does not exist -
    # failing every install in the virtualenv, on the most common path there is.
    run grep -q "Check the channel's constraints were fetched" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_success

    run bash -c "grep -A12 -F -- \"Keep the channel's constraints inside the virtualenv\" ansible/roles/ovos_virtualenv/tasks/venv.yml | grep -q 'ovos_virtualenv_constraints_fetched.stat.exists'"
    assert_success

    run bash -c "grep -A12 -F -- \"Keep the channel's constraints inside the virtualenv\" ansible/roles/ovos_virtualenv/tasks/venv.yml | grep -q 'ovos_virtualenv_constraints_file.stat.exists'"
    assert_failure

    # uv cannot be given the same treatment: its [pip] table has no constraint key, so
    # the constraints file reaches uv through UV_CONSTRAINT. The resolution strategy is
    # pinned with UV_PRERELEASE rather than UV_CONFIG_FILE, which would replace the
    # user's own project and user uv configuration - a private index among it -
    # instead of adding to it.
    run grep -q "export UV_PRERELEASE=" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_success

    # Not exported - a comment may name it to explain why, so this looks for the
    # export rather than the word.
    run grep -q "export UV_CONFIG_FILE=" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_failure

    run grep -q "ovos_virtualenv_uv_prerelease_strategy: if-necessary" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success

    run grep -q "export UV_CONSTRAINT=" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_success

    [ ! -f ansible/roles/ovos_virtualenv/templates/uv.toml.j2 ]
}

@test "virtualenv_ensures_python_command_shim_exists" {
    run grep -q "Resolve OVOS venv base interpreter with uv" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_success

    run grep -q "uv python find {{ ovos_virtualenv_venv_python }}" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_success

    run grep -q "Check OVOS venv base interpreter target" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_success

    run grep -q "executable | default(false)" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_success

    run grep -q "Assert OVOS venv base interpreter is available" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_success

    run grep -q "regex_escape" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_success

    run grep -q "Ensure OVOS venv versioned python points to base interpreter" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_success

    run grep -q "Ensure OVOS venv python3 symlink points to versioned executable" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_success

    run grep -q "Ensure OVOS venv python command points to versioned executable" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_success

    run grep -q "dest: \"{{ ovos_virtualenv_path }}/bin/python\"" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_success

    run grep -q "src: \"{{ ovos_virtualenv_path }}/bin/python{{ ovos_virtualenv_venv_python }}\"" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_success

    run grep -q "follow: false" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_success

    run grep -q "force: true" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_success

    run grep -q "src: \"{{ ovos_virtualenv_base_python_executable.stdout | trim }}\"" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_success

    run grep -q "ovos_virtualenv_path ~ '/bin/python'" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_failure

    run grep -q "Read OVOS venv pyvenv.cfg" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_failure
}

@test "virtualenv_uv_pip_tasks_run_as_installer_user" {
    local file="ansible/roles/ovos_virtualenv/tasks/venv.yml"

    run bash -c "grep -A4 -F -- \"- name: Install wheel bootstrap package (macOS or non-AVX/SIMD hosts)\" \"$file\" | grep -q -- 'become_user: \"{{ ovos_installer_user }}\"'"
    assert_success

    run bash -c "grep -A4 -F -- \"- name: Install ggwave Python library\" \"$file\" | grep -q -- 'become_user: \"{{ ovos_installer_user }}\"'"
    assert_success

    run bash -c "grep -A4 -F -- \"- name: Install Open Voice OS in Python venv\" \"$file\" | grep -q -- 'become_user: \"{{ ovos_installer_user }}\"'"
    assert_success

    run bash -c "grep -A6 -F -- \"- name: Ensure runtime bootstrap Python libraries are installed\" \"$file\" | grep -q -- 'become_user: \"{{ ovos_installer_user }}\"'"
    assert_success
}

@test "virtualenv_uv_bootstrap_and_runtime_installs_skip_cleaning" {
    local file="ansible/roles/ovos_virtualenv/tasks/venv.yml"

    run bash -c "grep -A12 -F -- \"- name: Install wheel bootstrap package (macOS or non-AVX/SIMD hosts)\" \"$file\" | grep -F -q -- 'not (ovos_virtualenv_is_cleaning | bool)'"
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Install ggwave Python library\" \"$file\" | grep -F -q -- 'not (ovos_virtualenv_is_cleaning | bool)'"
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Ensure runtime bootstrap Python libraries are installed\" \"$file\" | grep -F -q -- 'not (ovos_virtualenv_is_cleaning | bool)'"
    assert_success
}

@test "virtualenv_repairs_ownership_before_python_package_installs" {
    local defaults_file="ansible/roles/ovos_virtualenv/defaults/main.yml"
    local file="ansible/roles/ovos_virtualenv/tasks/venv.yml"

    run grep -q "ovos_virtualenv_repair_ownership" "$defaults_file"
    assert_success

    run grep -q "Ensure OVOS virtualenv ownership is aligned before package installs" "$file"
    assert_success

    run bash -c "grep -A8 -F -- \"- name: Ensure OVOS virtualenv ownership is aligned before package installs\" \"$file\" | grep -q -- 'recurse: true'"
    assert_success

    run bash -c "grep -A8 -F -- \"- name: Ensure OVOS virtualenv ownership is aligned before package installs\" \"$file\" | grep -q -- 'owner: \"{{ ovos_installer_user }}\"'"
    assert_success

    run bash -c "grep -A8 -F -- \"- name: Ensure OVOS virtualenv ownership is aligned before package installs\" \"$file\" | grep -q -- 'group: \"{{ ovos_installer_group }}\"'"
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Ensure OVOS virtualenv ownership is aligned before package installs\" \"$file\" | grep -F -q -- 'ovos_virtualenv_repair_ownership | bool or (ovos_virtualenv_venv_create is changed)'"
    assert_success

    run bash -c "awk '/Ensure OVOS virtualenv ownership is aligned before package installs/{owner_line=NR} /Ensure runtime bootstrap Python libraries are installed/{runtime_bootstrap_line=NR} END{exit !(owner_line>0 && runtime_bootstrap_line>0 && owner_line<runtime_bootstrap_line)}' \"$file\""
    assert_success

    # Not only for a new virtualenv or on request: root's bytecode, left by the PHAL
    # admin service, stopped a Mark II install when uv could not replace numpy.
    run bash -c "grep -A12 -F -- \"- name: Ensure OVOS virtualenv ownership is aligned before package installs\" \"$file\" | grep -F -q -- \"ovos_virtualenv_not_users.stdout | default('') | length > 0\""
    assert_success
    run bash -c "grep -A4 -F -- \"- name: Look for anything in the OVOS virtualenv that is not the user's\" \"$file\" | grep -F -q -- '\"!\", \"-user\", \"{{ ovos_installer_user }}\"'"
    assert_success
}

@test "fann2_build_has_swig2_compatibility_shim" {
    local tasks="ansible/roles/ovos_virtualenv/tasks/packages.yml"
    local shim="ansible/roles/ovos_virtualenv/templates/swig2.0-shim.sh.j2"

    run grep -q "Resolve swig binary path for fann2 builds" "$tasks"
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Resolve swig binary path for fann2 builds\" ansible/roles/ovos_virtualenv/tasks/packages.yml | grep -q -- \"failed_when: false\""
    assert_success

    # command -v is a shell builtin, which(1) is a package that minimal images
    # do not always ship. Resolving through it must not regress to which.
    run bash -c "grep -A12 -F -- \"- name: Resolve swig binary path for fann2 builds\" ansible/roles/ovos_virtualenv/tasks/packages.yml | grep -q -F -- \"command -v swig\""
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Resolve swig binary path for fann2 builds\" ansible/roles/ovos_virtualenv/tasks/packages.yml | grep -q -F -- \"which swig\""
    assert_failure

    run grep -q "Ensure swig2.0 compatibility shim exists" "$tasks"
    assert_success

    run grep -q "dest: \"{{ ovos_virtualenv_swig_shim_path }}\"" "$tasks"
    assert_success

    # fann2 is built from source on every platform, so the shim is not macOS only.
    run bash -c "grep -A12 -F -- \"- name: Ensure swig2.0 compatibility shim exists\" ansible/roles/ovos_virtualenv/tasks/packages.yml | grep -q -F -- \"ansible_facts.system in ['Linux', 'Darwin']\""
    assert_success

    # The shim has to be a wrapper script, not a symlink: swig 4.5.0 dropped the
    # Python 2 compatibility macros that fann2 typemaps still call.
    run bash -c "grep -A6 -F -- \"- name: Ensure swig2.0 compatibility shim exists\" ansible/roles/ovos_virtualenv/tasks/packages.yml | grep -q -- \"src: swig2.0-shim.sh.j2\""
    assert_success

    run test -f "$shim"
    assert_success

    run grep -q "{{ ovos_virtualenv_swig_bin.stdout | trim }}" "$shim"
    assert_success

    run grep -q "define PyInt_AsLong(x) PyLong_AsLong(x)" "$shim"
    assert_success

    run grep -q "define PyInt_FromLong(x) PyLong_FromLong(x)" "$shim"
    assert_success

    # Leave wrappers alone when swig still ships the macros itself.
    run grep -q 'grep -q "define PyInt_AsLong" "${wrapper}" && exit 0' "$shim"
    assert_success

    # The shim is installed by the role, so uninstall has to take it away again.
    run grep -q "ovos_virtualenv_swig_shim_path" ansible/roles/ovos_virtualenv/tasks/uninstall.yml
    assert_success
}

@test "virtualenv_uses_platform_shell_init_file" {
    run grep -q "ovos_virtualenv_shell_init_file" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success

    run grep -q "'.zshrc' if (ansible_facts.system | default('')) == 'Darwin' else '.bashrc'" ansible/roles/ovos_virtualenv/defaults/main.yml
    assert_success

    run grep -q "path: \"{{ ovos_virtualenv_shell_init_file }}\"" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_success

    run grep -q "create: true" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_success

    run grep -q "path: \"{{ ovos_virtualenv_shell_init_file }}\"" ansible/roles/ovos_virtualenv/tasks/uninstall.yml
    assert_success
}

@test "virtualenv_gui_core_requirements_use_installable_package_name" {
    local file="ansible/roles/ovos_virtualenv/templates/virtualenv/core-requirements.txt.j2"

    run grep -q "ovos-gui\\[extras\\]" "$file"
    assert_success

    run grep -q "ovos-gui-service" "$file"
    assert_failure
}

@test "virtualenv_gui_core_requirements_include_homescreen_skill" {
    local file="ansible/roles/ovos_virtualenv/templates/virtualenv/core-requirements.txt.j2"

    run bash -c "grep -A3 -F -- \"{% if ovos_installer_feature_gui | bool %}\" \"$file\" | grep -q -- \"ovos-gui\\[extras\\]\""
    assert_success

    run bash -c "grep -A3 -F -- \"{% if ovos_installer_feature_gui | bool %}\" \"$file\" | grep -q -- \"ovos-skill-homescreen\""
    assert_success

    run bash -c "sed -n '1,20p' \"$file\" | grep -q -- \"{% if 'tas5806' in ovos_installer_i2c_devices %}\""
    assert_failure
}

@test "virtualenv_core_requirements_do_not_pin_noninstallable_pipeline_plugins" {
    local file="ansible/roles/ovos_virtualenv/templates/virtualenv/core-requirements.txt.j2"

    run grep -q "ovos-adapt-pipeline-plugin" "$file"
    assert_failure

    run grep -q "ovos-padatious-pipeline-plugin" "$file"
    assert_failure

    run grep -q "ovos-fallback-pipeline-plugin" "$file"
    assert_failure
}

@test "virtualenv_installs_padatious_cache_for_all_virtualenv_installs" {
    local defaults_file="ansible/roles/ovos_virtualenv/defaults/main.yml"
    local venv_tasks_file="ansible/roles/ovos_virtualenv/tasks/venv.yml"
    local cache_tasks_file="ansible/roles/ovos_virtualenv/tasks/intent_cache.yml"

    run grep -F -q "ovos_virtualenv_padatious_cache_repo_url: https://github.com/OpenVoiceOS/padatious_cache" "$defaults_file"
    assert_success

    run grep -F -q "ovos_virtualenv_padatious_cache_repo_version: dev" "$defaults_file"
    assert_success

    run grep -F -q 'ovos_virtualenv_padatious_cache_repo_path: "{{ ovos_installer_user_home }}/.cache/ovos-installer/padatious_cache"' "$defaults_file"
    assert_success

    run grep -F -q "ovos_virtualenv_padatious_cache_dir:" "$defaults_file"
    assert_success

    run grep -F -q "ovos_virtualenv_padatious_cache_staging_dir:" "$defaults_file"
    assert_success

    run grep -F -q "ovos_virtualenv_padatious_cache_backup_dir:" "$defaults_file"
    assert_success

    run grep -F -q "ovos_virtualenv_padatious_cache_force_sync" "$defaults_file"
    assert_success

    run grep -F -q "Include intent cache sync tasks" "$venv_tasks_file"
    assert_success

    run grep -F -q "Checkout padatious cache repository" "$cache_tasks_file"
    assert_success

    run bash -c "grep -A10 -F -- \"- name: Checkout padatious cache repository\" \"$cache_tasks_file\" | grep -F -q -- \"repo: \\\"{{ ovos_virtualenv_padatious_cache_repo_url }}\\\"\""
    assert_success

    run bash -c "grep -A10 -F -- \"- name: Checkout padatious cache repository\" \"$cache_tasks_file\" | grep -F -q -- \"version: \\\"{{ ovos_virtualenv_padatious_cache_repo_version }}\\\"\""
    assert_success

    run grep -F -q "Ensure padatious cache repository parent directory exists" "$cache_tasks_file"
    assert_success

    run bash -c "grep -A6 -F -- \"- name: Ensure padatious cache repository parent directory exists\" \"$cache_tasks_file\" | grep -F -q -- \"{{ ovos_virtualenv_padatious_cache_repo_path | dirname }}\""
    assert_success

    run grep -F -q "Check staged OVOS intent cache payload exists" "$cache_tasks_file"
    assert_success

    run grep -F -q "Assert staged OVOS intent cache payload is valid" "$cache_tasks_file"
    assert_success

    run grep -F -q "Decide whether OVOS intent cache sync is required" "$cache_tasks_file"
    assert_success

    run bash -c "grep -A8 -F -- \"- name: Decide whether OVOS intent cache sync is required\" \"$cache_tasks_file\" | grep -F -q -- \"ovos_virtualenv_padatious_cache_checkout.changed\""
    assert_success

    run grep -F -q "Stage OVOS intent cache payload from padatious_cache" "$cache_tasks_file"
    assert_success

    run bash -c "grep -A8 -F -- \"- name: Stage OVOS intent cache payload from padatious_cache\" \"$cache_tasks_file\" | grep -F -q -- \"{{ ovos_virtualenv_padatious_cache_repo_path }}/intent_cache\""
    assert_success

    run bash -c "grep -A8 -F -- \"- name: Stage OVOS intent cache payload from padatious_cache\" \"$cache_tasks_file\" | grep -F -q -- \"{{ ovos_virtualenv_padatious_cache_staging_dir }}\""
    assert_success

    run grep -F -q "Backup existing OVOS intent cache directory" "$cache_tasks_file"
    assert_success

    run grep -F -q "Activate staged OVOS intent cache directory" "$cache_tasks_file"
    assert_success

    run grep -F -q "Remove existing OVOS intent cache directory" "$cache_tasks_file"
    assert_failure

    run grep -F -q -- "- \"{{ ovos_virtualenv_padatious_cache_dir }}\"" "$defaults_file"
    assert_success

    run grep -F -q -- "- \"{{ ovos_virtualenv_padatious_cache_staging_dir }}\"" "$defaults_file"
    assert_success

    run grep -F -q -- "- \"{{ ovos_virtualenv_padatious_cache_backup_dir }}\"" "$defaults_file"
    assert_success

    run grep -F -q -- "- \"{{ ovos_virtualenv_padatious_cache_repo_path }}\"" "$defaults_file"
    assert_success

    run grep -F -q -- '- "{{ ovos_virtualenv_padatious_cache_repo_path }}"' "ansible/roles/ovos_virtualenv/tasks/assert.yml"
    assert_success
}

@test "a_virtualenv_whose_packages_disagree_does_not_pass_silently" {
    # Each requirements file is installed in its own resolve with --upgrade, so only
    # that file's requirements are in view and a later file can move a package an
    # earlier one capped (#641). That is how a Mark II ended up with httpx 1.0.dev6
    # against huggingface_hub's httpx<1: the install reported success and the device
    # answered nothing. This does not prevent it, it ends the silence.
    local file="ansible/roles/ovos_virtualenv/tasks/venv.yml"

    run grep -q "uv pip check --python" "$file"
    assert_success

    # Not fatal: the channels carry upstream combinations the installer does not
    # control, and refusing to finish an otherwise working install over one of those
    # would be worse than saying so.
    run bash -c "grep -A10 -F -- 'Check the virtualenv for packages that disagree' '$file' | grep -q 'failed_when: false'"
    assert_success

    # uv writes the findings to stderr and leaves stdout empty, so reading stdout would
    # print a warning with nothing in it.
    run bash -c "grep -A14 -F -- 'Report the packages that disagree' '$file' | grep -q 'stderr_lines'"
    assert_success

    run bash -c "grep -A14 -F -- 'Report the packages that disagree' '$file' | grep -q 'stdout_lines'"
    assert_failure

    # And a non-zero exit that reports no incompatibility - uv failing for some other
    # reason - must not print a warning about packages disagreeing.
    run bash -c "grep -A16 -F -- 'Report the packages that disagree' '$file' | grep -q '_disagreements | length > 0'"
    assert_success

    # Never while uninstalling: the virtualenv is on its way out.
    run bash -c "grep -A12 -F -- 'Check the virtualenv for packages that disagree' '$file' | grep -q 'ovos_virtualenv_is_cleaning'"
    assert_success

    # After everything that installs into the virtualenv. The bootstrap numpy and
    # setuptools go in after the requirements files, so a check placed before them
    # inspects a halfway environment and can pass on an install that ends up broken.
    local check_line bootstrap_line
    check_line="$(grep -n 'Check the virtualenv for packages that disagree' "$file" | cut -d: -f1)"
    bootstrap_line="$(grep -n 'Ensure runtime bootstrap Python libraries are installed' "$file" | cut -d: -f1)"
    [ -n "$check_line" ]
    [ -n "$bootstrap_line" ]
    [ "$check_line" -gt "$bootstrap_line" ]

    # The decision itself, run rather than read: the assertions above say where the
    # filter lives, these say what it does with uv's actual output. The sample is passed
    # as a list because that is what stderr_lines is.
    if ! command -v ansible-playbook >/dev/null 2>&1; then
        skip "ansible-playbook is not available"
    fi
    local play
    play="$(mktemp "${BATS_TEST_TMPDIR:-/tmp}/pip_check_filter.XXXXXX.yml")"
    cat >"$play" <<'YAML'
- hosts: localhost
  gather_facts: false
  tasks:
    - vars:
        _disagreements: >-
          {{ sample | default([])
             | select('match', '^The package ')
             | list }}
      ansible.builtin.debug:
        msg: "FINDINGS={{ _disagreements | length }} {{ _disagreements | join(' // ') }}"
YAML

    # What uv prints when a package disagrees.
    run ansible-playbook -i localhost, -c local "$play" -e '{"sample": ["Using Python 3.11.15 environment at: /x", "Checked 17 packages in 0.44ms", "Found 1 incompatibility", "The package huggingface-hub requires httpx>=0.23.0,<1, but 1.0.dev6 is installed"]}'
    assert_success
    assert_output --partial "FINDINGS=1"
    assert_output --partial "huggingface-hub"

    # A clean environment has nothing to report.
    run ansible-playbook -i localhost, -c local "$play" -e '{"sample": ["Using Python 3.11.15 environment at: /x", "Checked 16 packages in 0.39ms", "All installed packages are compatible"]}'
    assert_success
    assert_output --partial "FINDINGS=0"

    # And uv failing for an unrelated reason is not a disagreement, so it must not
    # produce a warning about packages disagreeing with that error underneath it.
    run ansible-playbook -i localhost, -c local "$play" -e '{"sample": ["error: No virtual environment found for path /x/bin/python"]}'
    assert_success
    assert_output --partial "FINDINGS=0"

    rm -f "$play"
}

@test "alpha_installs_let_uv_resolve_pre_releases" {
    # constraints-alpha.txt pins pre-releases almost everywhere, and uv needs to be told
    # to consider them (from uv 0.12, --prerelease=if-necessary is enough: it honours
    # the pre-release specifiers reaching it through the constraints file).
    # This was gated on Python 3.13+ alone, so an alpha install on the default 3.11 died
    # in the resolver ("No solution found", hinting at --prerelease=allow) before it
    # finished. Asserted by evaluating the decision, not by grepping for the channel:
    # the broken version mentioned neither channel nor flag anywhere near this variable.
    local installer_defaults="$PWD/ansible/roles/ovos_installer/defaults/main.yml"
    local virtualenv_defaults="$PWD/ansible/roles/ovos_virtualenv/defaults/main.yml"
    local gate_playbook
    gate_playbook="$(mktemp "${BATS_TEST_TMPDIR:-/tmp}/uv_prerelease_gate.XXXXXX.yml")"
    cat >"$gate_playbook" <<YAML
- hosts: localhost
  gather_facts: false
  tasks:
    - ansible.builtin.include_vars:
        file: "$installer_defaults"
    - ansible.builtin.include_vars:
        file: "$virtualenv_defaults"
    - ansible.builtin.assert:
        that:
          - (ovos_installer_uv_allow_prerelease | bool) == (lookup('env', 'EXPECT_PRERELEASE') == 'yes')
          - (ovos_virtualenv_uv_allow_prerelease | bool) == (lookup('env', 'EXPECT_PRERELEASE') == 'yes')
        fail_msg: >-
          channel={{ ovos_installer_channel }} python={{ ovos_installer_venv_python }}
          installer={{ ovos_installer_uv_allow_prerelease }}
          virtualenv={{ ovos_virtualenv_uv_allow_prerelease }}
          but EXPECT_PRERELEASE={{ lookup('env', 'EXPECT_PRERELEASE') }}
YAML

    # Alpha needs the flag on every Python, which is the case that was broken.
    local python_version
    for python_version in 3.11 3.12 3.13; do
        run env EXPECT_PRERELEASE=yes ansible-playbook -i localhost, -c local "$gate_playbook" \
            -e "{\"ovos_installer_channel\":\"alpha\",\"ovos_installer_venv_python\":\"$python_version\"}"
        assert_success
    done

    # The channels that pin no pre-release keep the Python 3.13 rule they had, so this
    # cannot be mistaken for "always allow pre-releases".
    local channel
    for channel in testing stable; do
        run env EXPECT_PRERELEASE=no ansible-playbook -i localhost, -c local "$gate_playbook" \
            -e "{\"ovos_installer_channel\":\"$channel\",\"ovos_installer_venv_python\":\"3.11\"}"
        assert_success

        run env EXPECT_PRERELEASE=yes ansible-playbook -i localhost, -c local "$gate_playbook" \
            -e "{\"ovos_installer_channel\":\"$channel\",\"ovos_installer_venv_python\":\"3.13\"}"
        assert_success
    done

    # And the flag has to reach the install command, not just the variable.
    run grep -q -- "--prerelease=if-necessary" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_success

    # Never "allow": that lets uv take a pre-release of ANY package, and it did - an
    # alpha install pulled httpx 1.0.dev6, which huggingface_hub cannot import, and the
    # device answered nothing.
    run grep -q -- "--prerelease=allow" ansible/roles/ovos_virtualenv/tasks/venv.yml
    assert_failure

    # if-necessary only behaves that way from uv 0.12; on 0.11 the same command cannot
    # resolve the channel at all. So the installer has to make sure it has that uv, and
    # checking that it is merely present is not enough - a reused installer virtualenv
    # keeps the uv it was built with.
    run grep -q 'uv_minimum_version="${UV_MINIMUM_VERSION:-0.12.0}"' utils/common.sh
    assert_success

    run grep -q 'pip3 install "uv>=0.4.10"' utils/common.sh
    assert_failure

    run bash -c "grep -A12 -F -- 'uv_minimum_version=' utils/common.sh | grep -q -- 'sort -V'"
    assert_success

    rm -f "$gate_playbook"
}

@test "virtualenv_installs_the_terminal_client_where_it_can_read_the_config" {
    # The client is designed to share the OVOS virtualenv: that is how it finds
    # the configuration and the logs. It goes in the profiles that run OVOS
    # locally, including server, which has no audio and so no other way to talk
    # to it on the box.
    local file

    for file in core server; do
        run grep -E '^ovos-tui-client$' \
            "ansible/roles/ovos_virtualenv/templates/virtualenv/${file}-requirements.txt.j2"
        assert_success
    done

    # Unpinned on purpose: its own floor is wide so pip can agree with the rest
    # of the install, and a pin here is what would create a conflict.
    run grep -E '^ovos-tui-client[=<>~]' \
        ansible/roles/ovos_virtualenv/templates/virtualenv/core-requirements.txt.j2
    assert_failure
}

@test "macos_cpu_detection_queries_leaf7_only_on_intel" {
    run grep -q 'machine_arch="$(uname -m' utils/common.sh
    assert_success

    run grep -q 'if \[ "\$machine_arch" = "x86_64" \] && sysctl -n machdep.cpu.leaf7_features' utils/common.sh
    assert_success
}

@test "virtualenv_fann2_build_chain_is_gated_on_the_channel_needing_it" {
    # fann2 is a dependency of ovos-padatious 1.x only. A channel on 2.x must
    # not install swig or the FANN headers, nor build the swig2.0 shim, so
    # every fann/swig task has to carry the guard in its own `when:` - the
    # same when-scoped check used for the container exec tasks, because a
    # variable named in a task title or a comment gates nothing at runtime.
    local file="ansible/roles/ovos_virtualenv/tasks/packages.yml"
    local report named guarded offenders

    report="$(awk '
        function endtask() {
            if (is_fann) {
                named++
                if (guarded) ok++; else offenders = offenders "    " where "\n"
            }
            is_fann = 0; guarded = 0; in_when = 0
        }
        /^-[[:space:]]+name:/ {
            endtask()
            where = FNR ": " substr($0, 9)
            if (tolower($0) ~ /fann|swig/) is_fann = 1
        }
        {
            probe = $0
            sub(/#.*/, "", probe)
            if (probe ~ /^[[:space:]]*$/) next
            indent = match(probe, /[^[:space:]]/) - 1
            if (in_when && indent <= when_indent) in_when = 0
            if (probe ~ /^[[:space:]]*when:/) {
                in_when = 1
                when_indent = indent
                sub(/^[[:space:]]*when:[[:space:]]*/, "", probe)
            }
            if (in_when && probe ~ /ovos_virtualenv_needs_fann2/) guarded = 1
        }
        END { endtask(); printf "%d %d\n%s", named + 0, ok + 0, offenders }
    ' "$file")"

    named="$(printf '%s' "$report" | head -1 | cut -d" " -f1)"
    guarded="$(printf '%s' "$report" | head -1 | cut -d" " -f2)"
    offenders="$(printf '%s' "$report" | tail -n +2)"

    [ "$named" -ge 5 ] || { echo "expected the fann2 build tasks, found $named" >&2; return 1; }

    if [ "$guarded" -ne "$named" ]; then
        echo "fann/swig tasks: $named, guarded by ovos_virtualenv_needs_fann2: $guarded" >&2
        echo "these run on channels that do not build fann2:" >&2
        echo "$offenders" >&2
        return 1
    fi
}

@test "virtualenv_base_package_lists_carry_no_fann2_build_dependencies" {
    # The build chain lives in its own lists so the composed ones can drop it.
    # A stray swig back in a base list would reinstate it on every channel.
    local defaults="ansible/roles/ovos_virtualenv/defaults/main.yml"

    run awk '
        /^ovos_virtualenv_(packages|macos_packages)[a-z_]*_base:/ { in_list = 1; name = $1; next }
        /^[a-z]/ { in_list = 0 }
        in_list && /^  - / && (tolower($2) ~ /^(swig|fann)/ || tolower($2) ~ /fann/) { print name " " $2 }
    ' "$defaults"
    assert_success
    assert_output ""

    # ...and each family still has one, so the split cannot silently vanish.
    local family
    for family in debian redhat suse arch macos; do
        run grep -q "^ovos_virtualenv_fann2_packages_${family}:" "$defaults"
        assert_success
    done
}

@test "virtualenv_lgpl_extra_follows_the_fann2_decision" {
    # padatious 1.x is reachable only through the lgpl extra, so dropping it
    # unconditionally removes the intent engine from stable and testing; asking
    # for it on a 3.x core only earns an unknown-extra warning. Neither
    # template may hardcode the answer.
    local template
    for template in core server; do
        local path="ansible/roles/ovos_virtualenv/templates/virtualenv/${template}-requirements.txt.j2"
        run test -f "$path"
        assert_success

        run grep -q "^ovos-core\[lgpl,plugins\]" "$path"
        assert_failure

        run grep -q "ovos_virtualenv_needs_fann2" "$path"
        assert_success
    done
}

@test "virtualenv_constraints_are_resolved_before_the_package_tasks" {
    # The fann2 decision is read out of the channel constraints, so the fetch
    # has to happen before any package is installed - not in venv.yml, which
    # runs after packages.yml.
    local main="ansible/roles/ovos_virtualenv/tasks/main.yml"

    run test -f "ansible/roles/ovos_virtualenv/tasks/constraints.yml"
    assert_success

    local constraints_line packages_line
    constraints_line="$(command grep -n "include_tasks: constraints.yml" "$main" | cut -d: -f1)"
    packages_line="$(command grep -n "include_tasks: packages.yml" "$main" | cut -d: -f1)"

    [ -n "$constraints_line" ] || { echo "constraints.yml is never included" >&2; return 1; }
    [ "$constraints_line" -lt "$packages_line" ] || {
        echo "constraints.yml ($constraints_line) must be imported before packages.yml ($packages_line)" >&2
        return 1
    }

    # venv.yml must not fetch them a second time.
    run grep -q "Cache OVOS constraints file" "ansible/roles/ovos_virtualenv/tasks/venv.yml"
    assert_failure
}

@test "virtualenv_fann2_decision_fails_safe_towards_building_it" {
    # An unreadable or missing constraints file must keep the previous
    # behaviour. Dropping the intent engine is the expensive failure; a
    # needless swig install is the cheap one.
    local defaults="ansible/roles/ovos_virtualenv/defaults/main.yml"
    local constraints="ansible/roles/ovos_virtualenv/tasks/constraints.yml"

    run grep -q "^ovos_virtualenv_needs_fann2: true$" "$defaults"
    assert_success

    # The major-version lookup falls back to 1 when nothing matches.
    run grep -q "default('1')" "$constraints"
    assert_success

    run grep -q "failed_when: false" "$constraints"
    assert_success
}

@test "virtualenv_installs_never_turn_off_certificate_checks" {
    run grep -rnE -- '--trusted-host|--allow-insecure-host|UV_INSECURE_HOST|PIP_TRUSTED_HOST' ansible utils scripts setup.sh installer.sh
    # 1 is "nothing found"; 2 would mean a searched path is gone and nothing was checked
    [ "$status" -eq 1 ]
}

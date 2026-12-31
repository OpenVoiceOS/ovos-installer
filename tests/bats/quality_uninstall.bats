#!/usr/bin/env bats

load quality_helper

@test "uninstall_gives_back_the_lingering_it_turned_on" {
    # Lingering keeps the user's systemd instance - and PipeWire with it - running
    # with no login session. Left behind by an uninstall it is not inert: a sound
    # server started outside the session holds the devices the session then cannot.
    # It was reported as "the audio system died" and phantom devices that would not
    # go away on an Ubuntu Studio desktop.
    local claim_file="ansible/roles/ovos_installer/tasks/linger_claim.yml"
    [ -f "$claim_file" ]

    # The claim has to be recorded before lingering is switched on, while "was it
    # already on?" still has an answer.
    local enable_file
    for enable_file in ansible/roles/ovos_sound/tasks/install.yml \
                       ansible/roles/ovos_services/tasks/systemd-user-runtime.yml; do
        local claim_line enable_line
        claim_line="$(grep -n "tasks_from: linger_claim.yml" "$enable_file" | head -n1 | cut -d: -f1)"
        enable_line="$(grep -n "Enable lingering" "$enable_file" | head -n1 | cut -d: -f1)"
        [ -n "$claim_line" ]
        [ -n "$enable_line" ]
        [ "$claim_line" -lt "$enable_line" ]
    done

    # A machine that already had lingering keeps it: the claim is only recorded when
    # the linger path does not exist yet.
    run grep -q "not (ovos_installer_linger_state.stat.exists | default(false))" "$claim_file"
    assert_success

    # The marker is written only once lingering is actually on, by a second half that
    # runs AFTER the enable: a marker written before it would outlive an enable that
    # failed, and a later uninstall would read it as permission to switch off
    # lingering somebody else turned on.
    local confirm_file="ansible/roles/ovos_installer/tasks/linger_confirm.yml"
    [ -f "$confirm_file" ]

    run grep -q "ovos_installer_linger_state_after.stat.exists | default(false)" "$confirm_file"
    assert_success

    for enable_file in ansible/roles/ovos_sound/tasks/install.yml \
                       ansible/roles/ovos_services/tasks/systemd-user-runtime.yml; do
        local confirm_line enable_line2
        confirm_line="$(grep -n "tasks_from: linger_confirm.yml" "$enable_file" | head -n1 | cut -d: -f1)"
        enable_line2="$(grep -n "Enable lingering" "$enable_file" | head -n1 | cut -d: -f1)"
        [ -n "$confirm_line" ]
        [ "$confirm_line" -gt "$enable_line2" ]
    done

    # The marker is root-owned and outside the user's home: it describes a
    # machine-wide setting, the account it is about must not be able to forge it, and
    # the uninstall wipes ~/.cache/ovos-installer itself.
    run grep -q "ovos_installer_linger_state_dir: /var/lib/ovos-installer" ansible/roles/ovos_installer/defaults/main.yml
    assert_success

    # Per user, like lingering itself: one marker for two accounts would let an
    # install for one of them answer for the other, and that uninstall would disable
    # lingering it never enabled.
    run bash -c "grep -F -- 'ovos_installer_linger_marker_path:' ansible/roles/ovos_installer/defaults/main.yml | grep -q -- '{{ ovos_installer_user }}'"
    assert_success

    # One definition of the linger path - systemd owns the layout and every role
    # resolves it from the same place, so a claim cannot inspect a different file
    # from the one that was touched.
    local path_file
    for path_file in ansible/roles/ovos_sound/defaults/main.yml \
                     ansible/roles/ovos_services/defaults/main.yml; do
        run bash -c "grep -E '_linger_(path|marker_path):' '$path_file' | grep -vq 'var/lib'"
        assert_success
    done

    # And the uninstall only switches it off against that marker.
    local uninstall_file="ansible/roles/ovos_services/tasks/uninstall.yml"
    run grep -q "disable-linger" ansible/roles/ovos_services/defaults/main.yml
    assert_success

    run grep -q "ovos_services_disable_linger_cmd" "$uninstall_file"
    assert_success

    run bash -c "grep -A8 -F -- 'ovos_services_disable_linger_cmd' '$uninstall_file' | grep -q -- 'ovos_services_linger_marker.stat.exists'"
    assert_success

    run bash -c "grep -A6 -F -- 'Remove the lingering ownership marker' '$uninstall_file' | grep -q -- 'state: absent'"
    assert_success

    # A failed disable keeps the marker. Dropping it would take the next uninstall's
    # authority to retry with it, leaving lingering on for good.
    run bash -c "grep -A8 -F -- 'Remove the lingering ownership marker' '$uninstall_file' | grep -q -- 'not (ovos_services_linger_after.stat.exists | default(true))'"
    assert_success
}

@test "virtualenv_gui_uninstall_removes_debian_mark2_packages" {
    local file="ansible/roles/ovos_virtualenv/tasks/uninstall.yml"

    run grep -q "Remove tracked ovos-gui package requirements (Debian Trixie Mark II/DevKit)" "$file"
    assert_success

    run bash -c "grep -A40 -F -- \"- name: Remove tracked ovos-gui package requirements (Debian Trixie Mark II/DevKit)\" \"$file\" | grep -q -- \"state: absent\""
    assert_success

    run bash -c "grep -A40 -F -- \"- name: Remove tracked ovos-gui package requirements (Debian Trixie Mark II/DevKit)\" \"$file\" | grep -q -- \"purge: true\""
    assert_success

    run bash -c "grep -A40 -F -- \"- name: Remove tracked ovos-gui package requirements (Debian Trixie Mark II/DevKit)\" \"$file\" | grep -q -- \"autoremove: false\""
    assert_success

    run grep -F -q "is search(ovos_installer_raspberry_pi_4_regex)" "$file"
    assert_success

    run bash -c "grep -A50 -F -- \"- name: Remove tracked ovos-gui package requirements (Debian Trixie Mark II/DevKit)\" \"$file\" | grep -F -q -- \"'tas5806' in (ovos_installer_i2c_devices | default([]))\""
    assert_success
}

@test "installer_stops_services_early_on_uninstall" {
    local file="ansible/roles/ovos_installer/tasks/main.yml"

    run bash -c "grep -A10 -F -- \"- name: Include ovos_services role for uninstall pre-stop\" \"$file\" | grep -F -q -- \"ovos_installer_is_cleaning\""
    assert_success

    run bash -c "grep -A4 -F -- \"- name: Include ovos_services role for uninstall pre-stop\" \"$file\" | grep -F -q -- \"ansible.builtin.include_role:\""
    assert_success

    run bash -c "grep -A4 -F -- \"- name: Include ovos_services role for uninstall pre-stop\" \"$file\" | grep -F -q -- \"ansible.builtin.import_role:\""
    assert_failure

    run bash -c "grep -A4 -F -- \"- name: Include ovos_services role for uninstall pre-stop\" \"$file\" | grep -F -q -- \"handlers_from: noop\""
    assert_success

    run test -f ansible/roles/ovos_services/handlers/noop.yml
    assert_success

    run bash -c "grep -A6 -F -- \"- name: Include ovos_services role\" \"$file\" | grep -F -q -- \"not (ovos_installer_is_cleaning | bool)\""
    assert_success

    run bash -c "grep -A3 -F -- \"- name: Include uninstall tasks\" \"$file\" | grep -F -q -- \"file: uninstall.yml\""
    assert_success

    # Every uninstall runs with --tags uninstall, which a dynamic include does not hand
    # down: without apply, nothing in uninstall.yml ran, from March 2026 on.
    run bash -c "grep -A6 -F -- \"- name: Include uninstall tasks\" \"$file\" | grep -A2 -F -- \"apply:\" | grep -F -q -- \"- uninstall\""
    assert_success

    run bash -c "grep -A4 -F -- \"- name: Include uninstall tasks\" \"$file\" | grep -F -q -- \"ansible.builtin.import_tasks: uninstall.yml\""
    assert_failure
}

@test "uninstall_orders_its_steps_so_nothing_is_lost_before_it_is_used" {
    # macOS: the launchd uninstall removed the directories first, package-tracking
    # records among them, so the Homebrew packages were never found again. The
    # directories go at the end, from ovos_installer, on every system.
    run grep -F -q "loop: \"{{ ovos_services_remove_directories }}\"" ansible/roles/ovos_services/tasks/uninstall-launchd.yml
    assert_failure
    run bash -c "grep -A12 -F -- '- name: Remove OVOS service directories after tuning cleanup' ansible/roles/ovos_installer/tasks/uninstall.yml | grep -q \"ansible_facts.system == 'Linux'\""
    assert_failure

    # Containers: the inventory is taken before docker compose brings the base file
    # down, which removes the overlays' containers as orphans and, with them, the
    # only record of their images.
    local tasks="ansible/roles/ovos_containers/tasks/uninstall.yml"
    run bash -c 'list=$(grep -n -F -- "- name: List all containers, networks and volumes" "$1" | cut -d: -f1); down=$(grep -n -F -- "- name: Remove docker-compose OVOS stack(s)" "$1" | cut -d: -f1); [ -n "$list" ] && [ -n "$down" ] && [ "$list" -lt "$down" ]' _ "$tasks"
    assert_success
}

@test "every_brew_uninstall_leaves_alone_what_was_unneeded_before" {
    # brew uninstall runs a global autoremove afterwards unless told not to, and that
    # takes formulae the machine had no use for before the install as well.
    # A task uninstalls through brew when its argv says so, or when it is the
    # Homebrew module with state: absent.
    run awk '
        function check() {
            if ((runs || (module && absent)) && !guarded) { print FILENAME ": " name; bad = 1 }
            runs = module = absent = guarded = 0
        }
        FNR == 1 { check() }
        /^- name:/ { check(); name = $0 }
        /^[[:space:]]*argv:.*brew.?, *.?uninstall/ { runs = 1 }
        /community\.general\.homebrew:/ { module = 1 }
        /^[[:space:]]*state: absent/ { absent = 1 }
        /HOMEBREW_NO_AUTOREMOVE/ { guarded = 1 }
        END { check(); exit bad }
    ' ansible/roles/*/tasks/*.yml
    assert_success
}

@test "setup_never_removes_roots_ansible_directory_it_did_not_create" {
    # An admin's collections live in /root/.ansible too; setup.sh reads them.
    run bash -c "grep -nE 'rm -rf .*/root/\\.ansible' setup.sh utils/common.sh | grep -v 'ROOT_ANSIBLE_DIR'"
    assert_failure
    run bash -c 'note=$(grep -n "^note_root_ansible_state$" setup.sh | cut -d: -f1); venv=$(grep -n "^create_python_venv$" setup.sh | cut -d: -f1); [ -n "$note" ] && [ -n "$venv" ] && [ "$note" -lt "$venv" ]'
    assert_success
}

@test "a_satellite_uninstall_needs_no_hivemind_credentials" {
    # scenarios/scenario-uninstall.yml uninstalls a satellite and names no hive, and
    # the satellite assertion runs on every play: it stopped that uninstall before
    # anything was removed. An install without them must still be refused.
    if ! command -v ansible-playbook >/dev/null 2>&1; then
        skip "ansible-playbook is not available"
    fi
    run grep -q '^uninstall: true$' scenarios/scenario-uninstall.yml
    assert_success
    run grep -q '^hivemind:' scenarios/scenario-uninstall.yml
    assert_failure

    # The assertions read a play variable site.yml defines; take it from there.
    local play regex_line
    regex_line="$(grep -m1 'ovos_installer_raspberry_pi_4_regex:' ansible/site.yml | sed 's/^ *//')"
    [ -n "$regex_line" ]
    play="$(mktemp "${BATS_TEST_TMPDIR:-/tmp}/assert.XXXXXX.yml")"
    cat >"$play" <<YAML
- hosts: localhost
  gather_facts: true
  gather_subset: [min]
  vars:
    ${regex_line}
  tasks:
    - name: Run the installer's assertions
      ansible.builtin.include_role:
        name: ovos_installer
        tasks_from: assert.yml
YAML

    run ansible-playbook -i localhost, -c local "$play" -e '{"ovos_installer_profile": "satellite", "ovos_installer_cleaning": true}'
    assert_success

    run ansible-playbook -i localhost, -c local "$play" -e '{"ovos_installer_profile": "satellite", "ovos_installer_cleaning": false}'
    assert_failure
    assert_output --partial "Satellite profile requires"
    rm -f "$play"
}

@test "uninstall_package_removals_request_dependency_cleanup_across_distros" {
    # Each role removes its own tracked packages without the package manager's
    # autoremove, which also takes packages that were unneeded before the install
    # (the runners' lldb libraries, with apt). What they leave unneeded goes in one
    # final step that removes only what was not unneeded at the first install.
    run grep -F -q "difference(ovos_installer_footprint.orphans)" ansible/roles/ovos_installer/tasks/uninstall.yml
    assert_success
    run grep -F -q -- "argv: [apt-get, --simulate, autoremove]" ansible/roles/ovos_installer/tasks/footprint_record.yml
    assert_success
    local installer_defaults="ansible/roles/ovos_installer/defaults/main.yml"
    local audio_defaults="ansible/roles/ovos_audio_tuning/defaults/main.yml"
    local audio_install="ansible/roles/ovos_audio_tuning/tasks/main.yml"
    local virtualenv_file="ansible/roles/ovos_virtualenv/tasks/uninstall.yml"
    local virtualenv_defaults="ansible/roles/ovos_virtualenv/defaults/main.yml"
    local virtualenv_packages_file="ansible/roles/ovos_virtualenv/tasks/packages.yml"
    local virtualenv_gui_file="ansible/roles/ovos_virtualenv/tasks/gui.yml"
    local performance_defaults="ansible/roles/ovos_performance_tuning/defaults/main.yml"
    local performance_governor_file="ansible/roles/ovos_performance_tuning/tasks/governor.yml"
    local performance_zram_file="ansible/roles/ovos_performance_tuning/tasks/zram.yml"
    local performance_file="ansible/roles/ovos_performance_tuning/tasks/uninstall.yml"
    local audio_file="ansible/roles/ovos_audio_tuning/tasks/uninstall.yml"
    local mark2_firmware_file="ansible/roles/ovos_hardware_mark2/tasks/firmware.yml"
    local mark2_uninstall_file="ansible/roles/ovos_hardware_mark2/tasks/uninstall.yml"

    run grep -F -q "ovos_installer_package_tracking_dir" "$installer_defaults"
    assert_success

    run test -f ansible/roles/ovos_installer/tasks/package_tracking_prepare_linux.yml
    assert_success

    run test -f ansible/roles/ovos_installer/tasks/package_tracking_prepare_macos.yml
    assert_success

    run test -f ansible/roles/ovos_installer/tasks/package_tracking_persist.yml
    assert_success

    run test -f ansible/roles/ovos_installer/tasks/package_tracking_load.yml
    assert_success

    run bash -c "grep -A8 -F -- \"- name: Ensure tracked package ownership directory exists\" ansible/roles/ovos_installer/tasks/package_tracking_persist.yml | grep -F -q -- 'owner: \"root\"'"
    assert_success

    run bash -c "grep -A8 -F -- \"- name: Persist tracked package ownership marker\" ansible/roles/ovos_installer/tasks/package_tracking_persist.yml | grep -F -q -- 'owner: \"root\"'"
    assert_success

    run grep -F -q "_ovos_installer_package_tracking_new_packages" ansible/roles/ovos_installer/tasks/package_tracking_prepare_macos.yml
    assert_success

    run grep -F -q "ovos_audio_tuning_package_marker_path" "$audio_defaults"
    assert_success

    run grep -F -q "package_tracking_prepare_linux.yml" "$audio_install"
    assert_success

    run grep -F -q "package_tracking_persist.yml" "$audio_install"
    assert_success

    run grep -F -q "package_tracking_load.yml" "$audio_file"
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Remove tracked rtkit package (Debian family)\" \"$audio_file\" | grep -F -q -- \"name: \\\"{{ ovos_installer_package_tracking_tracked_packages_to_remove }}\\\"\""
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Remove tracked rtkit package (Debian family)\" \"$audio_file\" | grep -F -q -- \"autoremove: false\""
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Remove tracked rtkit package (Debian family)\" \"$audio_file\" | grep -F -q -- \"ignore_errors: true\""
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Remove tracked rtkit package (Debian family)\" \"$audio_file\" | grep -F -q -- \"ansible_facts.os_family == \\\"Debian\\\"\""
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Remove rtkit package ownership marker\" \"$audio_file\" | grep -F -q -- 'ansible_facts.os_family in [\"Debian\", \"RedHat\", \"Suse\", \"Archlinux\"]'"
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Remove tracked rtkit package (SUSE)\" \"$audio_file\" | grep -F -q -- \"clean_deps: false\""
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Remove tracked rtkit package (Archlinux)\" \"$audio_file\" | grep -F -q -- \"remove_nosave: true\""
    assert_success

    run grep -F -q "ovos_virtualenv_package_marker_path_linux" "$virtualenv_defaults"
    assert_success

    run grep -F -q "ovos_virtualenv_gui_package_marker_path" "$virtualenv_defaults"
    assert_success

    run grep -F -q "package_tracking_prepare_linux.yml" "$virtualenv_packages_file"
    assert_success

    run grep -F -q "package_tracking_prepare_macos.yml" "$virtualenv_packages_file"
    assert_success

    run grep -F -q "package_tracking_persist.yml" "$virtualenv_packages_file"
    assert_success

    run grep -F -q "package_tracking_prepare_linux.yml" "$virtualenv_gui_file"
    assert_success

    run grep -F -q "package_tracking_persist.yml" "$virtualenv_gui_file"
    assert_success

    run grep -F -q "package_tracking_load.yml" "$virtualenv_file"
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Remove tracked virtualenv package requirements (Debian family)\" \"$virtualenv_file\" | grep -F -q -- \"name: \\\"{{ ovos_installer_package_tracking_tracked_packages_to_remove }}\\\"\""
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Remove tracked virtualenv package requirements (Debian family)\" \"$virtualenv_file\" | grep -F -q -- \"autoremove: false\""
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Remove tracked virtualenv package requirements (Debian family)\" \"$virtualenv_file\" | grep -F -q -- \"ignore_errors: true\""
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Remove tracked virtualenv package requirements (SUSE)\" \"$virtualenv_file\" | grep -F -q -- \"clean_deps: false\""
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Remove tracked virtualenv package requirements (Archlinux)\" \"$virtualenv_file\" | grep -F -q -- \"remove_nosave: true\""
    assert_success
    # dnf, zypper and pacman remove only the tracked packages too: no autoremove,
    # clean_deps or --recursive, which also take what was unneeded before.
    run grep -rn -E "autoremove: true|clean_deps: true|extra_args: --recursive" ansible/roles/*/tasks
    assert_failure

    run bash -c "grep -A12 -F -- \"- name: Remove tracked virtualenv package requirements (Archlinux)\" \"$virtualenv_file\" | grep -F -q -- \"remove_nosave: true\""
    assert_success

    run bash -c "grep -A14 -F -- \"- name: Remove tracked ovos-gui package requirements (Debian Trixie Mark II/DevKit)\" \"$virtualenv_file\" | grep -F -q -- \"ovos_installer_uninstall_remove_packages | default(false) | bool\""
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Remove tracked ovos-gui package requirements (Debian Trixie Mark II/DevKit)\" \"$virtualenv_file\" | grep -F -q -- \"name: \\\"{{ ovos_installer_package_tracking_tracked_packages_to_remove }}\\\"\""
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Remove tracked ovos-gui package requirements (Debian Trixie Mark II/DevKit)\" \"$virtualenv_file\" | grep -F -q -- \"autoremove: false\""
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Remove tracked ovos-gui package requirements (Debian Trixie Mark II/DevKit)\" \"$virtualenv_file\" | grep -F -q -- \"ignore_errors: true\""
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Remove Linux virtualenv package ownership marker\" \"$virtualenv_file\" | grep -F -q -- 'ansible_facts.os_family in [\"Debian\", \"RedHat\", \"Suse\", \"Archlinux\"]'"
    assert_success

    run grep -F -q "ovos_performance_tuning_cpupower_marker_path" "$performance_defaults"
    assert_success

    run grep -F -q "ovos_performance_tuning_zram_marker_path" "$performance_defaults"
    assert_success

    run grep -F -q "package_tracking_prepare_linux.yml" "$performance_governor_file"
    assert_success

    run grep -F -q "package_tracking_persist.yml" "$performance_governor_file"
    assert_success

    run grep -F -q "package_tracking_prepare_linux.yml" "$performance_zram_file"
    assert_success

    run grep -F -q "package_tracking_persist.yml" "$performance_zram_file"
    assert_success

    run grep -F -q "package_tracking_load.yml" "$performance_file"
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Remove tracked cpupower package on Debian family\" \"$performance_file\" | grep -F -q -- \"name: \\\"{{ ovos_installer_package_tracking_tracked_packages_to_remove }}\\\"\""
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Remove tracked cpupower package on Debian family\" \"$performance_file\" | grep -F -q -- \"autoremove: false\""
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Remove cpupower package ownership marker\" \"$performance_file\" | grep -F -q -- 'ansible_facts.os_family in [\"Debian\", \"RedHat\", \"Suse\", \"Archlinux\"]'"
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Remove tracked cpupower package on SUSE family\" \"$performance_file\" | grep -F -q -- \"clean_deps: false\""
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Remove tracked cpupower package on Arch family\" \"$performance_file\" | grep -F -q -- \"remove_nosave: true\""
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Remove tracked systemd-zram-generator (Debian)\" \"$performance_file\" | grep -F -q -- \"autoremove: false\""
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Remove zram package ownership marker\" \"$performance_file\" | grep -F -q -- 'ansible_facts.os_family in [\"Debian\", \"RedHat\", \"Suse\", \"Archlinux\"]'"
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Remove tracked systemd-zram-generator (SUSE)\" \"$performance_file\" | grep -F -q -- \"clean_deps: false\""
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Remove tracked systemd-zram-generator (Arch Linux)\" \"$performance_file\" | grep -F -q -- \"remove_nosave: true\""
    assert_success

    run grep -F -q "package_tracking_prepare_linux.yml" "$mark2_firmware_file"
    assert_success

    run grep -F -q "package_tracking_persist.yml" "$mark2_firmware_file"
    assert_success

    run grep -F -q "package_tracking_load.yml" "$mark2_uninstall_file"
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Remove tracked kernel headers package\" \"$mark2_uninstall_file\" | grep -F -q -- \"name: \\\"{{ ovos_installer_package_tracking_tracked_packages_to_remove }}\\\"\""
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Remove tracked kernel headers package\" \"$mark2_uninstall_file\" | grep -F -q -- \"autoremove: false\""
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Remove tracked kernel headers package\" \"$mark2_uninstall_file\" | grep -F -q -- \"ignore_errors: true\""
    assert_success

    run bash -c "grep -A12 -F -- \"- name: Remove kernel headers package ownership marker\" \"$mark2_uninstall_file\" | grep -F -q -- \"is not ansible.builtin.failed\""
    assert_success
}

@test "virtualenv_uninstall_uses_shared_constraints_url_variable" {
    local defaults_file="ansible/roles/ovos_virtualenv/defaults/main.yml"
    local uninstall_file="ansible/roles/ovos_virtualenv/tasks/uninstall.yml"

    run grep -q "ovos_virtualenv_constraints_url" "$defaults_file"
    assert_success

    run bash -c "grep -A4 -F -- \"- name: Remove OVOS constraints from venv activation\" \"$uninstall_file\" | grep -F -q -- \"_ovos_release: \\\"{{ ovos_virtualenv_constraints_url }}\\\"\""
    assert_success
}

@test "mark2_uninstall_removes_boot_config_and_runtime_artifacts" {
    local defaults_file="ansible/roles/ovos_hardware_mark2/defaults/main.yml"
    local uninstall_file="ansible/roles/ovos_hardware_mark2/tasks/uninstall.yml"

    run grep -F -q 'ovos_hardware_mark2_enable_uart_line: "enable_uart=1"' "$defaults_file"
    assert_success

    run grep -F -q 'dtoverlay=rpi-backlight' "$defaults_file"
    assert_success

    run grep -F -q 'dtoverlay=vc4-fkms-v3d' "$defaults_file"
    assert_success

    run bash -c "grep -A10 -F -- \"- name: Remove Mark 2 boot config lines\" \"$uninstall_file\" | grep -F -q -- 'ovos_hardware_mark2_boot_config_cleanup_lines'"
    assert_success

    run grep -F -q "ansible.builtin.import_tasks: old-drivers-remove.yml" "$uninstall_file"
    assert_success

    run bash -c "grep -A10 -F -- \"- name: Remove Mark 2 runtime artifacts\" \"$uninstall_file\" | grep -F -q -- 'ovos_hardware_mark2_uninstall_paths'"
    assert_success
}

@test "uninstall_removes_the_audio_tuning_on_any_hardware" {
    # The audio tuning writes PipeWire filter-chains into the user's own config, and
    # they show up as devices: "OVOS Noise Suppressed Source" and "OVOS Noise
    # Suppressed Sink". Its cleanup lived in tuning.yml behind the same Raspberry Pi
    # condition as the install, so a host that has those files and is not a Pi could
    # never be cleaned - reported as a corrupted sound system that survived the
    # uninstall, with the user deleting PipeWire drop-ins by hand.
    local main_file="ansible/roles/ovos_installer/tasks/main.yml"
    local scoped_file
    scoped_file="$(mktemp "${BATS_TEST_TMPDIR:-/tmp}/audio_cleanup.XXXXXX.yml")"

    run awk '/- name: Include ovos_audio_tuning role to clean non-Raspberry Pi hosts/{found=1} found{print} found && /tags:/{exit}' "$main_file"
    assert_success
    printf "%s\n" "$output" > "$scoped_file"

    run grep -q "ovos_installer_is_cleaning" "$scoped_file"
    assert_success

    # Only on an uninstall, and only off a Pi - tuning.yml already covers the Pi.
    run grep -q "ovos_installer_raspberrypi" "$scoped_file"
    assert_success

    run grep -F -q '== "N/A"' "$scoped_file"
    assert_success

    # Only this role. The other tuning roles edit the Pi boot config and Pi kernel
    # modules, which have no business running on a desktop.
    run grep -q "ovos_performance_tuning\|ovos_network_tuning\|ovos_storage_tuning" "$scoped_file"
    assert_failure

    rm -f "$scoped_file"
}

@test "uninstall_enables_package_removal_by_default" {
    run grep -q 'ovos_installer_uninstall_remove_packages: "{{ ovos_installer_is_cleaning | bool }}"' ansible/roles/ovos_installer/defaults/main.yml
    assert_success
}

@test "setup_successful_uninstall_clears_tui_state_directory" {
    # remove_installer_state does it; hardware_detection.bats runs it for real.
    run grep -E -q '^      remove_installer_state$' setup.sh
    assert_success
    run grep -F -q 'local state_directory="${RUN_AS_HOME}/.local/state/ovos"' utils/common.sh
    assert_success
}

@test "services_uninstall_uses_correct_dropin_directory_paths" {
    local file="ansible/roles/ovos_services/tasks/uninstall.yml"

    run grep -F -q 'path: "{{ ovos_installer_systemd_system_path }}/{{ item }}.d"' "$file"
    assert_success

    run grep -F -q 'path: "{{ ovos_installer_systemd_user_path }}/{{ item }}.d"' "$file"
    assert_success

    run grep -q '\.service\.d' "$file"
    assert_failure
}

@test "launchd_uninstall_uses_collection_module" {
    run grep -q "community.general.launchd" ansible/roles/ovos_services/tasks/uninstall-launchd.yml
    assert_success

    run grep -q "/bin/launchctl" ansible/roles/ovos_services/tasks/uninstall-launchd.yml
    assert_failure
}

@test "launchd_uninstall_removes_plists_with_privilege_escalation" {
    run bash -c "grep -A4 -F -- \"- name: Remove OVOS launchd plist files\" ansible/roles/ovos_services/tasks/uninstall-launchd.yml | grep -q -- \"become: true\""
    assert_success

    run bash -c "grep -A4 -F -- \"- name: Remove legacy OVOS core launchd plist files\" ansible/roles/ovos_services/tasks/uninstall-launchd.yml | grep -q -- \"become: true\""
    assert_success

    run bash -c "grep -A4 -F -- \"- name: Remove wrapper script\" ansible/roles/ovos_services/tasks/uninstall-launchd.yml | grep -q -- \"become: true\""
    assert_success
}

@test "services_user_runtime_setup_precedes_user_scope_cleanup_and_uninstall_skips_linger_changes" {
    local systemd_file="ansible/roles/ovos_services/tasks/systemd.yml"
    local uninstall_file="ansible/roles/ovos_services/tasks/uninstall.yml"

    run bash -c 'runtime_line=$(grep -n "systemd-user-runtime.yml" "$1" | head -n1 | cut -d: -f1); cleanup_line=$(grep -n "Stop and disable OVOS user units from previous installs" "$1" | head -n1 | cut -d: -f1); [ -n "$runtime_line" ] && [ -n "$cleanup_line" ] && [ "$runtime_line" -lt "$cleanup_line" ]' _ "$systemd_file"
    assert_success

    run grep -q "ovos_services_manage_linger: false" "$uninstall_file"
    assert_success

    run grep -q "show-user" "$uninstall_file"
    assert_failure

    # The uninstall must still never enable lingering itself - that is what
    # ovos_services_manage_linger: false above is for, and it is why there is no
    # "enabled it temporarily, now switch it back" dance here.
    run grep -q "Disable lingering if uninstall enabled it temporarily" "$uninstall_file"
    assert_failure

    # It does switch off lingering the INSTALL turned on, which is a different
    # thing and is gated on the ownership marker, never on what the uninstall did
    # (see uninstall_gives_back_the_lingering_it_turned_on). Nothing may record
    # that claim while cleaning: the claim task is gated on the same
    # manage_linger flag that is false here.
    run bash -c "grep -A4 -F -- 'tasks_from: linger_claim.yml' ansible/roles/ovos_services/tasks/systemd-user-runtime.yml | grep -q -- 'ovos_services_manage_linger'"
    assert_success
}

@test "services_uninstall_removes_requested_runtime_artifacts" {
    local defaults_file="ansible/roles/ovos_services/defaults/main.yml"

    run grep -F -q "{{ ovos_installer_user_home }}/.config/wireplumber/wireplumber.conf.d/90-sj201-profile.conf" "$defaults_file"
    assert_success

    run grep -F -q "{{ ovos_installer_user_home }}/.local/state/mycroft-persistent" "$defaults_file"
    assert_success

    run grep -F -q "{{ ovos_installer_user_home }}/.local/share/vosk" "$defaults_file"
    assert_success

    run grep -F -q "{{ ovos_installer_user_home }}/.local/share/precise-onnx" "$defaults_file"
    assert_success

    run grep -F -q "{{ ovos_installer_user_home }}/.local/share/wallpapers" "$defaults_file"
    assert_success

    run grep -F -q "{{ ovos_installer_user_home }}/.cache/huggingface" "$defaults_file"
    assert_success

    run grep -F -q "{{ ovos_installer_user_home }}/.cache/OpenVoiceOS" "$defaults_file"
    assert_success

    run grep -F -q "{{ ovos_installer_user_home }}/.cache/ovos-installer" "$defaults_file"
    assert_success

    run grep -F -q "{{ ovos_installer_user_home }}/.ovos-installer" "$defaults_file"
    assert_success
}

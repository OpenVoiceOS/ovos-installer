#!/usr/bin/env bats

load quality_helper

@test "containers_setup_checks_docker_cli_without_package_facts" {
    local defaults_file="ansible/roles/ovos_containers/defaults/main.yml"
    local vars_file="ansible/roles/ovos_containers/vars/main.yml"
    local tasks_file="ansible/roles/ovos_containers/tasks/runtime-select.yml"

    run grep -q "ovos_containers_docker_binary: docker" "$defaults_file"
    assert_success

    run grep -q "Retrieve installed packages" "$tasks_file"
    assert_failure

    run grep -Eq '(^|[[:space:]-])(ansible\.builtin\.)?package_facts:' "$tasks_file"
    assert_failure

    run grep -q "Detect Docker CLI" "$tasks_file"
    assert_success

    run bash -c "grep -A8 -F -- \"- name: Detect Docker CLI\" \"$tasks_file\" | grep -F -q -- \"{{ ovos_containers_docker_binary }}\""
    assert_success

    run grep -q "ovos_containers_docker_package_check_debian" "$vars_file"
    assert_failure
}

@test "containers_docker_group_is_created_before_the_user_is_added" {
    local common_file="ansible/roles/ovos_containers/tasks/common.yml"

    run grep -q "^- name: Ensure the docker group exists$" "$common_file"
    assert_success

    run bash -c 'awk "/^- name: Ensure the docker group exists$/,/^$/" "$1" | grep -q "ansible.builtin.group:"' _ "$common_file"
    assert_success

    run bash -c 'g=$(grep -n "^- name: Ensure the docker group exists$" "$1" | cut -d: -f1); u=$(grep -n "^- name: Add installer user to docker group$" "$1" | cut -d: -f1); [ -n "$g" ] && [ -n "$u" ] && [ "$g" -lt "$u" ]' _ "$common_file"
    assert_success
}

@test "containers_podman_runtime_is_selected_and_prepared_before_install" {
    local role="ansible/roles/ovos_containers"
    local runtime_file="$role/tasks/runtime.yml"
    local main_file="$role/tasks/main.yml"

    run grep -q "runtime-select.yml" "$runtime_file"
    assert_success

    run grep -q "^- name: Select the container runtime$" "$role/tasks/runtime-select.yml"
    assert_success

    run grep -q "^- name: Detect a podman-backed docker command$" "$role/tasks/runtime-select.yml"
    assert_success

    run grep -q "podman.socket" "$runtime_file"
    assert_success

    run grep -q "ovos_containers_docker_host: \"unix://" "$runtime_file"
    assert_success

    # Runtime selection runs for installs and uninstalls, so it must precede both.
    run bash -c 'r=$(grep -n "runtime.yml" "$1" | head -n1 | cut -d: -f1); i=$(grep -n "install.yml" "$1" | head -n1 | cut -d: -f1); u=$(grep -n "uninstall.yml" "$1" | head -n1 | cut -d: -f1); [ -n "$r" ] && [ "$r" -lt "$u" ] && [ "$r" -lt "$i" ]' _ "$main_file"
    assert_success
}

@test "containers_docker_only_steps_are_skipped_for_podman" {
    local common_file="ansible/roles/ovos_containers/tasks/common.yml"

    for task in "Ensure the docker group exists" "Add installer user to docker group" "Start docker service"; do
        run bash -c 'awk -v n="- name: $2" "\$0 == n, /^$/" "$1" | grep -q "ovos_containers_runtime_selected != .podman."' _ "$common_file" "$task"
        assert_success
    done
}

@test "containers_every_docker_module_task_uses_the_docker_host" {
    # Every role, not only ovos_containers: ovos_config runs docker_container_exec from
    # its speech setup, and a task without the endpoint reaches the default Docker socket.
    local file modules hosts checked=0

    for file in ansible/roles/*/tasks/*.yml ansible/roles/*/handlers/*.yml; do
        modules=$(grep -c -E "^ *community\.docker\.[a-z_0-9]+:$" "$file" || true)
        [ "$modules" -gt 0 ] || continue
        hosts=$(grep -c 'docker_host: "{{ ovos_containers_docker_host | default(omit, true) }}"' "$file" || true)
        if [ "$modules" -ne "$hosts" ]; then
            echo "$file: $modules community.docker tasks, $hosts with docker_host" >&2
            return 1
        fi
        checked=$((checked + modules))
    done
    [ "$checked" -ge 18 ]
}

@test "containers_git_refresh_and_compose_retry_budget_are_configurable" {
    local defaults_file="ansible/roles/ovos_containers/defaults/main.yml"
    local common_file="ansible/roles/ovos_containers/tasks/common.yml"
    local composer_file="ansible/roles/ovos_containers/tasks/composer.yml"
    local uninstall_file="ansible/roles/ovos_containers/tasks/uninstall.yml"

    run grep -q "ovos_containers_repo_force_sync" "$defaults_file"
    assert_success

    run grep -q "ovos_containers_repo_refresh_interval" "$defaults_file"
    assert_success

    run grep -q "ovos_containers_compose_retries" "$defaults_file"
    assert_success

    run grep -q "ovos_containers_compose_retry_delay" "$defaults_file"
    assert_success

    run grep -q "ovos_containers_compose_timeout" "$defaults_file"
    assert_success

    run grep -q 'ovos_installer_docker_compose_timeout | default(30)' "$defaults_file"
    assert_success

    run grep -q "Check containers repository refresh markers" "$common_file"
    assert_success

    run grep -q "_repo_update_required" "$common_file"
    assert_success

    run grep -q "update: \"{{ _repo_update_required | bool }}\"" "$common_file"
    assert_success

    run grep -q "retries: \"{{ ovos_containers_compose_retries | int }}\"" "$composer_file"
    assert_success

    run grep -q "delay: \"{{ ovos_containers_compose_retry_delay | int }}\"" "$composer_file"
    assert_success

    run grep -q 'timeout: "{{ ovos_containers_compose_timeout }}"' "$uninstall_file"
    assert_success
}

@test "containers_uninstall_uses_repo_specific_compose_directories" {
    local defaults_file="ansible/roles/ovos_containers/defaults/main.yml"
    local uninstall_file="ansible/roles/ovos_containers/tasks/uninstall.yml"

    run grep -q "ovos_containers_composition_directory_ovos" "$defaults_file"
    assert_success

    run grep -q "ovos_containers_composition_directory_hivemind" "$defaults_file"
    assert_success

    run bash -c "grep -A8 -F -- \"- name: Remove docker-compose OVOS stack(s)\" \"$uninstall_file\" | grep -q -- \"project_src: \\\"{{ ovos_containers_composition_directory_ovos }}\\\"\""
    assert_success

    run bash -c "grep -A8 -F -- \"- name: Remove docker-compose HiveMind stack(s)\" \"$uninstall_file\" | grep -q -- \"project_src: \\\"{{ ovos_containers_composition_directory_hivemind }}\\\"\""
    assert_success
}

@test "containers_uninstall_survives_overlays_compose_cannot_validate_alone" {
    # The uninstall brings each compose file down on its own, and most of them are
    # overlays that do not validate without docker-compose.yml (skills.yml depends on
    # its ovos_core). docker compose refused them and the uninstall stopped there.
    # Only the base file has to come down; the label sweep removes the rest.
    local uninstall_file="ansible/roles/ovos_containers/tasks/uninstall.yml"
    run bash -c "awk '/- name: Remove docker-compose OVOS stack/,/- name: Remove docker-compose HiveMind stack/' '$uninstall_file' | grep -A2 '^  failed_when:' | grep -q 'item == ovos_containers_compose_file_default'"
    assert_success

    # And that sweep is still there to remove what the overlays added.
    run grep -q -- "- name: List all containers, networks and volumes" "$uninstall_file"
    assert_success
}

@test "containers_config_files_use_container_runtime_ownership" {
    local defaults_file="ansible/roles/ovos_config/defaults/main.yml"
    local tasks_file="ansible/roles/ovos_config/tasks/install.yml"

    run grep -F -q "ovos_installer_container_runtime_uid" "$defaults_file"
    assert_success

    run grep -F -q "ovos_installer_container_runtime_gid" "$defaults_file"
    assert_success

    run bash -c "grep -A6 -F -- \"ovos_config_mycroft_conf_owner:\" \"$defaults_file\" | grep -F -q -- \"else ovos_config_container_runtime_uid\""
    assert_success

    run bash -c "grep -A6 -F -- \"ovos_config_mycroft_conf_group:\" \"$defaults_file\" | grep -F -q -- \"else ovos_config_container_runtime_gid\""
    assert_success

    run grep -F -q "owner: \"{{ ovos_config_mycroft_conf_owner }}\"" "$tasks_file"
    assert_success

    run grep -F -q "group: \"{{ ovos_config_mycroft_conf_group }}\"" "$tasks_file"
    assert_success
}

@test "container_autoconfigure_only_runs_where_ovos_cli_exists" {
    # ovos_cli comes from the base, Windows and Raspberry Pi compositions, and
    # all three are gated on a desktop profile. A satellite container install
    # has none of them, so an unguarded exec kills the run with "Could not find
    # container ovos_cli" after the stack is already up.
    local file="ansible/roles/ovos_containers/tasks/composer.yml"

    run bash -c "
        awk '/^- name: Merge ovos-config language recommendations/,/^\$/' '$file' \
          | grep -q 'ovos_containers_is_desktop_profile'
    "
    assert_success

    # The three compositions that define ovos_cli - base, Windows and
    # Raspberry Pi - each carry the same gate. Assert the count, so removing
    # one is caught rather than hidden by the other two still matching.
    run command grep -c 'ovos_containers_is_desktop_profile | bool and' \
        ansible/roles/ovos_containers/defaults/main.yml
    assert_success
    assert_output "3"
}

@test "container_exec_tasks_are_all_restricted_to_a_profile_that_has_them" {
    # The general form of the bug above: a task that execs into a container
    # runs on every profile unless it says otherwise, and the compositions
    # that define those containers are per-profile. An unguarded exec is a
    # late, confusing failure - the stack is already up and pulled by then.
    #
    # Every docker_container_exec must name a profile in its own `when:`.
    # Only the `when:` field counts: a profile named in the task title, in
    # the command, or in a nearby comment guards nothing at runtime, so it
    # must not satisfy this check either.
    local report total guarded offenders
    report="$(command find ansible -name '*.yml' -print0 | command xargs -0 awk '
        function endtask() {
            if (has_exec) {
                total++
                if (guarded) ok++; else offenders = offenders "    " where "\n"
            }
            has_exec = 0; guarded = 0; in_when = 0
        }
        /^[[:space:]]*-[[:space:]]+name:/ {
            endtask()
            where = FILENAME ":" FNR
        }
        {
            probe = $0
            sub(/#.*/, "", probe)                 # a comment guards nothing
            if (probe ~ /^[[:space:]]*$/) next
            indent = match(probe, /[^[:space:]]/) - 1
            if (in_when && indent <= when_indent) in_when = 0
            if (probe ~ /community\.docker\.docker_container_exec/) has_exec = 1
            if (probe ~ /^[[:space:]]*when:/) {
                in_when = 1
                when_indent = indent
                sub(/^[[:space:]]*when:[[:space:]]*/, "", probe)   # inline form
            }
            if (!in_when) next
            if (probe ~ /ovos_containers_is_desktop_profile/ ||
                probe ~ /ovos_installer_profile[[:space:]]*==/ ||
                probe ~ /ovos_containers_profile[[:space:]]*==/) guarded = 1
        }
        END { endtask(); printf "%d %d\n%s", total + 0, ok + 0, offenders }
    ')"

    total="$(printf '%s' "$report" | head -1 | cut -d" " -f1)"
    guarded="$(printf '%s' "$report" | head -1 | cut -d" " -f2)"
    offenders="$(printf '%s' "$report" | tail -n +2)"

    [ "$total" -ge 1 ] || { echo "no container exec tasks found - did the module move?" >&2; return 1; }

    if [ "$guarded" -ne "$total" ]; then
        echo "container exec tasks: $total, profile-guarded: $guarded" >&2
        echo "an exec into a per-profile container needs a profile in its when::" >&2
        echo "$offenders" >&2
        return 1
    fi
}

@test "hivemind_docker_tracks_the_maintained_branch_and_passes_the_site_id" {
    # The satellite profile runs the compose file straight out of a clone of
    # hivemind-docker, so the pinned branch decides which fixes reach an
    # install. feat/initial stopped moving on 2026-08-15 while dev kept getting
    # fixes - hivemind-docker#45, which lets an identity written by
    # "hivemind-client set-identity" in hivemind_cli actually reach the
    # satellite, is one of them.
    local defaults="ansible/roles/ovos_containers/defaults/main.yml"
    local env_template="ansible/roles/ovos_containers/templates/docker/env.j2"

    # The pin that actually applies is the installer-level variable: the
    # ovos_containers value is "{{ ovos_installer_... | default(...) }}", and
    # that default never fires because the variable is always defined.
    local installer_defaults="ansible/roles/ovos_installer/defaults/main.yml"
    local pin
    # sed, not grep -oP: BSD grep on the macOS runners has no -P
    pin="$(command sed -n 's/^ovos_installer_hivemind_docker_repo_branch:[[:space:]]*//p' "$installer_defaults")"

    [ -n "$pin" ] || { echo "no hivemind-docker pin found" >&2; return 1; }

    # hivemind-docker#45 - the mount that lets an identity reach the satellite -
    # landed after v2.0.0, so any release tag at or below it predates the fix.
    # Written as that rule rather than a list of bad tags so the pin can move to
    # v2.1.0 or later, which is the intent, without editing this test. A commit
    # cannot be ordered offline, so a SHA is taken on trust.
    case "$pin" in
        feat/initial)
            echo "hivemind-docker pinned to $pin, stale since 2026-08-15 and" >&2
            echo "without the satellite identity mount (hivemind-docker#45)" >&2
            return 1
            ;;
        v[0-9]*.[0-9]*.[0-9]*)
            if [ "$(printf '%s\n%s\n' "${pin#v}" "2.0.0" | sort -V | tail -1)" = "2.0.0" ]; then
                echo "hivemind-docker pinned to $pin, which is at or below v2.0.0 and" >&2
                echo "so has no satellite identity mount (hivemind-docker#45)" >&2
                return 1
            fi
            # hivemind-docker#91 (bitstring<5) landed after v2.1.2.
            if [ "$(printf '%s\n%s\n' "${pin#v}" "2.1.2" | sort -V | tail -1)" = "2.1.2" ]; then
                echo "hivemind-docker pinned to $pin, which is at or below v2.1.2 and" >&2
                echo "so has no bitstring<5 cap (hivemind-docker#91)" >&2
                return 1
            fi
            ;;
    esac

    # That compose reads HIVEMIND_SITEID and falls back to a literal "default"
    # when it is unset, which would quietly discard the configured site id.
    run grep -q "^HIVEMIND_SITEID=" "$env_template"
    assert_success

    # the value goes through the env() quoting macro like every other one
    run grep -qE "^HIVEMIND_SITEID=\{\{ env\(ovos_installer_site_id" "$env_template"
    assert_success
}

@test "reading_the_hivemind_clients_does_not_race_the_listener" {
    # hivemind-core writes its server config through json_database, which creates the
    # directory as "if not isdir(d): makedirs(d)". The listener service starts at the
    # same time and writes the same config, so the two race and the loser gets
    # FileExistsError out of makedirs. That killed a macOS alpha/server install in CI,
    # and the task is deliberately fatal, so it would kill a real one too.
    local file="ansible/roles/ovos_services/tasks/hivemind-permissions.yml"
    local defaults="ansible/roles/ovos_services/defaults/main.yml"

    # The directory is created before the CLI is ever called, so neither side has to.
    local dir_line cli_line
    dir_line="$(grep -n 'Ensure the HiveMind configuration directory exists' "$file" | cut -d: -f1)"
    cli_line="$(grep -n 'Read the HiveMind clients from the server database' "$file" | cut -d: -f1)"
    [ -n "$dir_line" ]
    [ -n "$cli_line" ]
    [ "$dir_line" -lt "$cli_line" ]

    run grep -q 'ovos_services_hivemind_config_dir' "$defaults"
    assert_success

    # And the read retries, for what a service starting underneath it can still do.
    run bash -c "grep -A14 -F -- 'Read the HiveMind clients from the server database' '$file' | grep -q 'until: ovos_services_hivemind_clients is success'"
    assert_success

    # It stays fatal: a silent failure here grants nothing and reports success, which
    # is the thing this whole file exists to prevent.
    run bash -c "grep -A14 -F -- 'Read the HiveMind clients from the server database' '$file' | grep -q 'failed_when: false'"
    assert_failure
}

@test "containers_runtime_is_selected_before_ovos_config_sets_ownership" {
    local main_file="ansible/roles/ovos_installer/tasks/main.yml"
    local select_line config_line

    select_line="$(grep -n "tasks_from: runtime-select.yml" "$main_file" | head -1 | cut -d: -f1)"
    config_line="$(grep -n "name: ovos_config$" "$main_file" | head -1 | cut -d: -f1)"
    [ -n "$select_line" ]
    [ -n "$config_line" ]
    [ "$select_line" -lt "$config_line" ]
}

@test "containers_setup_passes_the_runtime_settings_only_when_they_are_set" {
    local block

    # The block of setup.sh that turns the environment into extra vars, run on its own.
    block="$(sed -n '/^settings_extra_vars=()/,/^# Pass Home Assistant/p' setup.sh | sed '$d')"
    [ -n "$block" ]

    run env -u OVOS_INSTALLER_CONTAINER_RUNTIME -u OVOS_INSTALLER_MESSAGEBUS_HOST -u OVOS_INSTALLER_DOCKER_UID_STRICT \
        bash -c "$block"'; printf "%s\n" "${#settings_extra_vars[@]}"'
    assert_success
    assert_output "0"

    run env OVOS_INSTALLER_CONTAINER_RUNTIME=podman OVOS_INSTALLER_MESSAGEBUS_HOST=127.0.0.1 OVOS_INSTALLER_DOCKER_UID_STRICT=true \
        bash -c "$block"'; printf "%s\n" "${settings_extra_vars[@]}"'
    assert_success
    assert_line "ovos_installer_container_runtime=podman"
    assert_line "ovos_installer_messagebus_host=127.0.0.1"
    assert_line "ovos_installer_container_docker_uid_strict=true"

    run grep -F -q '"${settings_extra_vars[@]}"' setup.sh
    assert_success
}

@test "containers_env_gives_the_message_bus_a_score_podman_may_set" {
    local template="ansible/roles/ovos_containers/templates/docker/env.j2"

    run grep -F "OVOS_MESSAGEBUS_OOM_SCORE_ADJ={{ env(ovos_containers_podman_oom_score_adj) }}" "$template"
    assert_success
    run grep -F "ovos_containers_runtime_selected | default('docker') == 'podman'" "$template"
    assert_success
}

@test "containers_podman_enables_restart_fails_loudly_and_covers_unless_stopped" {
    local file="ansible/roles/ovos_containers/tasks/runtime.yml"

    run bash -c "grep -A8 -F 'name: podman-restart.service' '$file' | grep -F 'failed_when: false'"
    assert_failure
    run grep -F "podman-restart-decide.yml" "$file"
    assert_success
    run grep -F "restart-policy=unless-stopped" "$file"
    assert_success
}

@test "containers_podman_uninstall_does_not_need_the_compose_front_end" {
    local file="ansible/roles/ovos_containers/tasks/runtime.yml"

    # The "Require podman and the docker compose front end" task is skipped on uninstall:
    # the cleanup removes by label through the API socket and must work without compose.
    run bash -c "grep -A22 -F 'name: Require podman and the docker compose front end' '$file' | grep -F 'not (ovos_containers_is_cleaning | bool)'"
    assert_success
}

@test "containers_uninstall_skips_the_compose_teardown_without_compose" {
    local file="ansible/roles/ovos_containers/tasks/uninstall.yml"
    local stack

    for stack in OVOS HiveMind; do
        run bash -c "awk '/name: Remove docker-compose $stack stack/{on=1; next} on && /^- name:/{exit} on' '$file' | grep -F 'ovos_containers_docker_compose_cli.rc | default(1)) == 0'"
        assert_success
    done
}

@test "containers_podman_patches_the_compose_files_and_lets_the_clone_discard_it" {
    run grep -F "podman-userns.yml" ansible/roles/ovos_containers/tasks/composer.yml
    assert_success
    run grep -F "ovos_containers_runtime_selected == 'podman'" ansible/roles/ovos_containers/tasks/common.yml
    assert_success
}

@test "containers_podman_boot_dropin_is_scoped_to_the_stack_and_removed_when_not_needed" {
    local file="ansible/roles/ovos_containers/tasks/runtime.yml"

    run grep -F -- "--filter label=com.docker.compose.project={{ ovos_containers_compose_project_name }}" "$file"
    assert_success
    run bash -c "grep -A6 -F 'name: Remove the boot drop-in that is not needed' '$file' | grep -F 'state: absent'"
    assert_success
}

@test "containers_podman_takes_over_the_home_directories_before_it_starts" {
    local file="ansible/roles/ovos_containers/tasks/runtime.yml"
    local give start

    give="$(grep -n "podman-home-ownership.yml" "$file" | head -1 | cut -d: -f1)"
    start="$(grep -n "name: Start the podman API socket" "$file" | head -1 | cut -d: -f1)"
    [ -n "$give" ]
    [ -n "$start" ]
    [ "$give" -lt "$start" ]
}

@test "containers_podman_checks_its_temporary_directory_before_it_starts" {
    local file="ansible/roles/ovos_containers/tasks/runtime.yml"
    local check give start

    # podman cannot answer for its temporary directory until ~/.config is the user's.
    give="$(grep -n "podman-home-ownership.yml" "$file" | head -1 | cut -d: -f1)"
    check="$(grep -n "podman-tmp-check.yml" "$file" | head -1 | cut -d: -f1)"
    [ "$give" -lt "$check" ]
    start="$(grep -n "name: Start the podman API socket" "$file" | head -1 | cut -d: -f1)"
    [ -n "$check" ]
    [ -n "$start" ]
    [ "$check" -lt "$start" ]
}

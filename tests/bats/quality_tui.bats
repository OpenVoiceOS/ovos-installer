#!/usr/bin/env bats

load quality_helper

@test "tui_hardware_falls_back_to_detected_model" {
    run grep -F -q 'if [ "$TUI_HARDWARE_DETECTED" = "N/A" ] && [ -n "${HARDWARE_MODEL:-}" ] && [ "$HARDWARE_MODEL" != "N/A" ]; then' tui/hardware_state.sh
    assert_success
}

@test "tui_display_shows_EGLFS_for_headless_mark2_and_devkit" {
    run grep -q 'DISPLAY_DETECTED="${DISPLAY_SERVER^}"' tui/detection.sh
    assert_success

    run grep -q '\[ "${DISPLAY_SERVER,,}" == "eglfs" \]' tui/detection.sh
    assert_success

    run grep -q '\[ "${DISPLAY_SERVER:-N/A}" == "N/A" \] && \\' tui/detection.sh
    assert_success

    run grep -q 'DISPLAY_DETECTED="${DISPLAY_SERVER^^}"' tui/detection.sh
    assert_success
}

@test "tui_detection_locales_use_display_detected_label" {
    run grep -R -n '\${DISPLAY_SERVER\^}' tui/locales/*/detection.sh
    assert_failure

    run grep -R -n '\${DISPLAY_DETECTED:-\${DISPLAY_SERVER:-N/A}}' tui/locales/*/detection.sh
    assert_success
}

@test "existing_instance_skips_telemetry_prompts_in_tui" {
    local file="tui/main.sh"

    run grep -q '\[\[ "${EXISTING_INSTANCE:-false}" == "true" \]\]' "$file"
    assert_success

    run grep -q 'export SHARE_TELEMETRY="false"' "$file"
    assert_success

    run grep -q 'export SHARE_USAGE_TELEMETRY="false"' "$file"
    assert_success

    run grep -q "source tui/telemetry.sh" "$file"
    assert_success

    run grep -q "source tui/usage_telemetry.sh" "$file"
    assert_success
}

@test "every_screen_loads_the_button_labels_it_uses" {
    # A screen that reads OK_BUTTON without sourcing it works only while some
    # earlier screen happens to have left it behind, and aborts under nounset
    # the moment it is reached on its own.
    local file

    for file in tui/*.sh tui/satellite/*.sh; do
        case "$file" in
            tui/dialogs.sh | tui/navigation.sh | tui/hardware_state.sh | tui/main.sh)
                continue
                ;;
        esac

        if grep -qE '\$\{?(OK|YES|NO|BACK|QUIT)_BUTTON' "$file"; then
            run grep -qE 'source (tui/navigation\.sh|"tui/locales/\$LOCALE/misc\.sh")' "$file"
            if [ "$status" -ne 0 ]; then
                echo "$file uses the button labels without loading them" >&2
                return 1
            fi
        fi
    done
}

@test "tui_screens_report_navigation_instead_of_sourcing_the_previous_screen" {
    # Going back used to mean sourcing the previous screen from inside the
    # current one. That nested the whole flow on every step and could never
    # reach the first screen, which is what #579 reported. Screens report
    # through TUI_NAV now and tui/main.sh decides where to go.
    local file

    for file in tui/methods.sh tui/channels.sh tui/profiles.sh tui/features.sh \
        tui/tuning.sh tui/summary.sh tui/satellite/host.sh tui/satellite/main.sh; do
        run grep -nE '^[[:space:]]*source tui/(methods|channels|profiles|features|detection|tuning|welcome|summary|satellite/main)\.sh' "$file"
        assert_failure
    done
}

@test "tui_main_walks_the_screens_as_a_flow_with_a_way_back_to_the_start" {
    local file="tui/main.sh"

    run grep -F -q 'source tui/navigation.sh' "$file"
    assert_success

    run grep -F -q 'tui_flow_previous_index' "$file"
    assert_success

    # Back from the very first screen has to reach the language picker.
    run grep -F -q 'source tui/language.sh' "$file"
    assert_success
}

@test "tui_offers_a_way_out_that_does_not_depend_on_ctrl_c_or_esc" {
    # whiptail puts the terminal in raw mode, so Ctrl-C never reaches the
    # installer, and ESC stopped being a newt form hotkey in 0.52.5. The way
    # out has to be a button: going back reaches the language picker, and its
    # cancel button leaves.
    run grep -F -q 'tui_nav_confirm_quit' tui/language.sh
    assert_success

    run grep -F -q 'tui_nav_quit' tui/language.sh
    assert_success

    # Declining an update on an existing install is the other way out.
    run grep -F -q 'tui_nav_quit' tui/update.sh
    assert_success
}

@test "tui_confirms_ambiguous_mark2_hardware_before_detection" {
    local file="tui/main.sh"

    run grep -q "source tui/hardware_confirmation.sh" "$file"
    assert_success

    run bash -c "confirm_line=\$(grep -n 'source tui/hardware_confirmation.sh' '$file' | head -n1 | cut -d: -f1); detect_line=\$(grep -n 'source tui/detection.sh' '$file' | head -n1 | cut -d: -f1); [ -n \"\$confirm_line\" ] && [ -n \"\$detect_line\" ] && [ \"\$confirm_line\" -lt \"\$detect_line\" ]"
    assert_success

    run grep -q 'if \[ \"\${SCENARIO_FOUND:-false}\" != \"false\" \]; then' utils/common.sh
    assert_success
}

@test "automation_hardware_override_avoids_raw_mark2_promotion_without_confirmation" {
    run grep -q 'export HARDWARE_CONFIRMATION="\${HARDWARE_CONFIRMATION:-}"' utils/argparse.sh
    assert_success

    run grep -q 'declare -ra SCENARIO_ALLOWED_OPTIONS=(features channel hardware share_telemetry share_usage_telemetry profile method uninstall raspberry_pi_tuning hivemind llm speech_engine wake_word)' utils/constants.sh
    assert_success

    run grep -q 'hardware)' utils/scenario.sh
    assert_success

    run grep -q 'export HARDWARE_CONFIRMATION="\${options\[\$option\]}"' utils/scenario.sh
    assert_success

    run grep -q 'local hardware_choice="\${HARDWARE_CONFIRMATION:-}"' utils/common.sh
    assert_success

    run grep -q 'read_persisted_hardware_confirmation_choice' utils/common.sh
    assert_success

    run grep -q 'normalize_hardware_confirmation_choice' utils/common.sh
    assert_success

    run grep -q 'hardware_choice="\$(read_persisted_hardware_confirmation_choice)"' utils/common.sh
    assert_success

    run grep -q 'apply_hardware_confirmation_choice "\$hardware_choice"' utils/common.sh
    assert_success

    run grep -q 'clear_mark2_family_detected_devices' utils/common.sh
    assert_success

    run grep -q 'hardware_confirmation_choice="\$(read_persisted_hardware_confirmation_choice)"' tui/hardware_confirmation.sh
    assert_success
}

@test "mark2_family_pi4_checks_reject_raspberry_pi_400" {
    run grep -F -q '[[ "${RASPBERRYPI_MODEL:-}" =~ (^|[[:space:]])Raspberry[[:space:]]Pi[[:space:]]4([^0-9]|$) ]]' utils/common.sh
    assert_success

    run grep -F -q '[[ "${RASPBERRYPI_MODEL:-}" =~ (^|[[:space:]])Raspberry[[:space:]]Pi[[:space:]]4([^0-9]|$) ]]' tui/hardware_state.sh
    assert_success

    run grep -F -q 'if is_raspberry_pi_4 && \' tui/hardware_confirmation.sh
    assert_success
}

@test "tui_hardware_state_is_shared_across_detection_method_channel_and_feature_screens" {
    run grep -q "source tui/hardware_state.sh" tui/detection.sh
    assert_success

    run grep -q "source tui/hardware_state.sh" tui/methods.sh
    assert_success

    run grep -q "source tui/hardware_state.sh" tui/channels.sh
    assert_success

    run grep -q "source tui/hardware_state.sh" tui/features.sh
    assert_success
}

@test "every_locale_renders_the_satellite_note_without_breaking_its_own_file" {
    # The note is a translated string that lands inside a double-quoted bash string and
    # carries shell expansions, so a translation can break the whole finish screen for
    # that language. Three locales did: an apostrophe inside ${VAR:-word} opens a quote
    # as far as bash is concerned, and ca-es, fr-fr and it-it stopped parsing entirely.
    # Sourcing each file is the only check that sees that.
    for dir in tui/locales/*/; do
        run bash -n "${dir}finish.sh"
        assert_success

        run bash -c "export HIVEMIND_HOST=hub.example HIVEMIND_PORT=5678 \
            HIVEMIND_KEY_PREFIX=deadbeef SHOW_HIVEMIND_SATELLITE_NOTE=1 \
            CONFIG_FILE=/x OVOS_SERVICE_SCOPE_HINT=; \
            source '${dir}finish.sh'; printf '%s' \"\$CONTENT\""
        assert_success
        # the commands a user types are never translated
        assert_output --partial "hivemind-core allow-msg recognizer_loop:utterance <node-id>"
        # and the values the installer fills in actually arrive
        assert_output --partial "hub.example"
        assert_output --partial "deadbeef"
        # a placeholder that survives to the screen is a placeholder that did not expand
        refute_output --partial '${HIVEMIND'
    done
}

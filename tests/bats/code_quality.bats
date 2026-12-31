#!/usr/bin/env bats

function setup() {
    load "$HOME/shell-testing/test_helper/bats-support/load"
    load "$HOME/shell-testing/test_helper/bats-assert/load"
    load ../../utils/constants.sh
    load ../../utils/common.sh
    LOG_FILE="$BATS_TEST_TMPDIR/ovos-installer.log"
    RASPBERRYPI_MODEL="N/A"
}

# Test printf migration from echo -e
@test "printf_migration_on_error" {
    # Mock the ask_optin function to avoid interactive input
    function ask_optin() {
        return 0  # Simulate user agreeing
    }
    function curl() {
        echo "https://paste.example.com/test-url"
    }
    export -f ask_optin curl

    touch "$LOG_FILE"

    run on_error
    assert_failure
    # Should contain printf-formatted output
    assert_output --partial "Unable to finalize the process"
    assert_output --partial "Please share this URL with us"

    unset -f ask_optin curl
}

@test "printf_migration_detect_user" {
    USER_ID="1000"
    run detect_user
    assert_failure
    assert_output --partial "This script must be run as root"
}

@test "printf_migration_detect_sound" {
    skip "Complex sound server detection mocking"
}

@test "detect_sound_helper_exists_and_supports_macos" {
    run test -f utils/detect_sound.py
    assert_success

    run grep -q "platform.system() == \"Darwin\"" utils/detect_sound.py
    assert_success

    run grep -q "return \"CoreAudio\"" utils/detect_sound.py
    assert_success

    run grep -q "shutil.which(\"pgrep\")" utils/detect_sound.py
    assert_success

    run grep -F -q 'command.extend(["-u", username])' utils/detect_sound.py
    assert_success
}

@test "printf_migration_required_packages" {
    DISTRO_NAME="debian"
    function apt_ensure() {
        return 0
    }
    export -f apt_ensure
    run required_packages
    assert_success
    assert_output --partial "Validating installer package requirements"
    unset apt_ensure
}

# Test quoting consistency
@test "quoting_consistency_variables" {
    USER_ID="0"
    SUDO_USER="testuser"
    SUDO_UID="1000"
    INSTALLER_VENV_NAME="ovos-installer"

    # Mock functions that detect_user calls
    function getent() {
        if [[ "$1" == "passwd" && "$2" == "testuser" ]]; then
            echo "testuser:x:1000:1000:Test User:/home/testuser:/bin/bash"
        fi
    }
    function id() {
        if [[ "$1" == "-ng" ]]; then
            echo "testuser"
        else
            echo "uid=1000(testuser) gid=1000(testuser) groups=1000(testuser)"
        fi
    }
    export -f getent id

    detect_user
    # Variables should be properly quoted in function calls
    assert_equal "${RUN_AS}" "testuser"
    assert_equal "${RUN_AS_UID}" "1000"

    unset -f getent id
}

@test "quoting_consistency_array_access" {
    local test_array=("value1" "value2")
    run in_array test_array "value1"
    assert_success
}

# Test local variable usage
@test "local_variables_detect_sound" {
    # Set required environment variables
    RUN_AS_UID="1000"
    RUN_AS_HOME="/home/testuser"

    function python3() {
        if [[ "$1" == *"detect_sound.py"* ]]; then
            echo "PulseAudio"
        fi
    }
    export -f python3

    touch "utils/detect_sound.py"

    # Call detect_sound directly (not with run) to test variable setting
    detect_sound
    assert_equal "${SOUND_SERVER}" "PulseAudio"
    unset python3
}

@test "local_variables_required_packages" {
    DISTRO_NAME="debian"
    function apt_ensure() {
        return 0
    }
    export -f apt_ensure
    run required_packages
    assert_success
    unset apt_ensure
}



# Test constants alphabetical ordering
@test "constants_alphabetical_order" {
    # Test that constants are properly ordered
    # This ensures maintainability
    assert_equal "${ANSIBLE_LOG_FILE}" "/var/log/ovos-ansible.log"
    assert_equal "${ATMEGA328P_SIGNATURE}" ":030000001E950F3B"
    assert_equal "${AVRDUDE_ARTIFACT_ARCH}" "aarch64"
    assert_equal "${AVRDUDE_ARTIFACT_BASE_URL}" "https://artifacts.smartgic.io/avrdude"
    assert_equal "${AVRDUDE_ARTIFACT_VERSION}" "v8.1"
    assert_equal "${AVRDUDE_BINARY_PATH}" "/usr/local/bin/avrdude"
    assert_equal "${AVRDUDE_CONFIG_PATH}" "/usr/local/etc/avrdude.conf"
}

# Test modularity improvements
@test "function_modularity_decomposition" {
    # Test that required_packages calls distro-specific functions
    DISTRO_NAME="debian"
    function apt_ensure() {
        return 0
    }
    export -f apt_ensure
    run required_packages
    assert_success
    unset apt_ensure
}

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

@test "macos_includes_precise_onnx_in_virtualenv_requirements" {
    run grep -q "ovos-ww-plugin-precise-onnx" ansible/roles/ovos_virtualenv/templates/virtualenv/core-requirements.txt.j2
    assert_success

    run grep -q "ovos-ww-plugin-precise-onnx" ansible/roles/ovos_virtualenv/templates/virtualenv/satellite-requirements.txt.j2
    assert_success
}

@test "the_homescreen_skill_id_comes_from_the_installed_skill" {
    # ovos-gui shows nothing but the boot logo when idle_display_skill names a skill
    # it never saw, and the id is not a constant: ovos-skill-homescreen 3.0.3 and
    # older register skill-ovos-homescreen.openvoiceos, 3.0.4 and newer register
    # ovos-skill-homescreen.openvoiceos. The template used to hardcode the old one,
    # which left alpha on the logo - and hardcoding the new one would do the same to
    # testing and stable, which still pin 3.0.3.
    local conf_file="ansible/roles/ovos_config/templates/mycroft.conf.j2"

    run grep -q "skill-ovos-homescreen.openvoiceos" "$conf_file"
    assert_failure

    run grep -F -q '"idle_display_skill": "{{ ovos_config_idle_display_skill }}"' "$conf_file"
    assert_success

    # Both entry point groups: the skill moved from ovos.plugin.skill to opm.skill in
    # the release that renamed it, so probing only one group answers for only one
    # channel.
    local defaults_file="ansible/roles/ovos_config/defaults/main.yml"
    run grep -q "opm.skill" "$defaults_file"
    assert_success

    run grep -q "ovos.plugin.skill" "$defaults_file"
    assert_success

    # Resolved where the skill is installed. Only the virtualenv method installs it:
    # the containers method runs no docker-compose.gui.yml, so there is no homescreen
    # container to ask (the contract checker fails on a reference to one).
    local resolver="ansible/roles/ovos_virtualenv/tasks/venv.yml"

    run grep -q "ovos_config_homescreen_probe" "$resolver"
    assert_success

    run grep -q "tasks_from: homescreen.yml" "$resolver"
    assert_success

    # Nothing is written when the skill is not installed (the probe prints nothing),
    # and the value is only rewritten when it actually differs, so a re-run of the
    # installer does not report a change.
    local homescreen_file="ansible/roles/ovos_config/tasks/homescreen.yml"
    [ -f "$homescreen_file" ]

    run grep -q "ovos_config_homescreen_skill_id | default('') | length > 0" "$homescreen_file"
    assert_success

    run grep -F -q "!= ovos_config_homescreen_skill_id" "$homescreen_file"
    assert_success

    # And the template keeps whatever the last run resolved, so it does not drop the
    # id on every re-run and wait for the post-install step to put it back.
    run grep -q "Keep the homescreen skill id this host already resolved" ansible/roles/ovos_config/tasks/install.yml
    assert_success

    # mycroft.conf is JSON-with-comments as far as OVOS is concerned and people edit
    # it by hand - the published workaround for this very bug was an edit to this
    # file. A file that will not parse must not end the install.
    run grep -q "rescue:" "$homescreen_file"
    assert_success

    run grep -q "ovos_config_homescreen_readable" "$homescreen_file"
    assert_success

    # Same trap on the read-back in the config role: from_json runs while the vars are
    # templated, before the action, so failed_when cannot catch it there either.
    local config_install="ansible/roles/ovos_config/tasks/install.yml"
    run bash -c "awk '/Keep the homescreen skill id this host already resolved/,/Generate mycroft.conf/' '$config_install' | grep -q 'rescue:'"
    assert_success

    run bash -c "awk '/Keep the homescreen skill id this host already resolved/,/Generate mycroft.conf/' '$config_install' | grep -q 'failed_when: false'"
    assert_failure

    # ovos_virtualenv is imported for uninstalls too, so neither the probe nor the
    # patch may run while cleaning - the venv is on its way out.
    local venv_file="ansible/roles/ovos_virtualenv/tasks/venv.yml"
    run bash -c "awk '/Resolve the installed homescreen skill id/,/Merge ovos-config language/' '$venv_file' | grep -c 'ovos_virtualenv_is_cleaning' | grep -q '^2$'"
    assert_success

    # And a probe that cannot run must not pass for "no skill installed": the probe
    # prints an empty line in that case, so a non-zero exit means something else.
    run bash -c "awk '/Resolve the installed homescreen skill id/,/Configure the homescreen skill/' '$venv_file' | grep -q 'failed_when: false'"
    assert_failure
}

@test "mycroft_conf_gives_every_profile_the_chosen_locale" {
    local conf_file="ansible/roles/ovos_config/templates/mycroft.conf.j2"
    local guard_line
    guard_line="$(grep -n '{% if ovos_installer_profile != "server" %}' "$conf_file" | cut -d: -f1)"

    [ -n "$guard_line" ]

    # A server runs the skills, so the language, the units, the time/date formats
    # and the timezone must be written for it too. They used to sit inside the
    # headless guard, which left a server on en-us with imperial units.
    for key in '"lang"' '"system_unit"' '"temperature_unit"' '"precipitation_unit"' \
               '"windspeed_unit"' '"time_format"' '"spoken_time_format"' \
               '"date_format"' '"location"'; do
        local key_line
        key_line="$(grep -n "^  ${key}" "$conf_file" | head -n1 | cut -d: -f1)"
        [ -n "$key_line" ]
        [ "$key_line" -lt "$guard_line" ]
    done
}

@test "mycroft_conf_uses_precise_onnx_for_macos_listener" {
    run grep -q "_ovos_listener_has_wake_word" ansible/roles/ovos_config/templates/mycroft.conf.j2
    assert_success

    run grep -q "\"fake_barge_in\": false" ansible/roles/ovos_config/templates/mycroft.conf.j2
    assert_success

    run grep -q "\"module\": \"ovos-microphone-plugin-sounddevice\"" ansible/roles/ovos_config/templates/mycroft.conf.j2
    assert_success

    run grep -q "\"module\": \"ovos-ww-plugin-precise-onnx\"" ansible/roles/ovos_config/templates/mycroft.conf.j2
    assert_success
}

@test "mycroft_conf_uses_top_level_hotwords_configuration" {
    local conf_file="ansible/roles/ovos_config/templates/mycroft.conf.j2"
    local listener_scope_file
    listener_scope_file="$(mktemp)"

    run awk '/"listener": \{/{in_listener=1} in_listener {print} in_listener && /^  },$/{in_listener=0; exit}' "$conf_file"
    assert_success

    printf "%s\n" "$output" > "$listener_scope_file"

    run grep -F -q "\"hotwords\": {" "$listener_scope_file"
    assert_failure

    run grep -F -q "\"hotwords\": {" "$conf_file"
    assert_success

    run grep -F -q "\"listen\": true" "$conf_file"
    assert_success

    run grep -F -q "\"active\": true" "$conf_file"
    assert_success

    rm -f "$listener_scope_file"
}

@test "mycroft_conf_hardens_mark2_wakeword_defaults" {
    local conf_file="ansible/roles/ovos_config/templates/mycroft.conf.j2"

    run grep -q "ovos_installer_mark2_hotword_sensitivity: 0.55" ansible/roles/ovos_installer/defaults/main.yml
    assert_success

    run grep -q "ovos_installer_mark2_hotword_trigger_level: 3" ansible/roles/ovos_installer/defaults/main.yml
    assert_success

    run grep -q "ovos_installer_mark2_vad_pre_wake_enabled: false" ansible/roles/ovos_installer/defaults/main.yml
    assert_success

    run grep -F -q "{% set _ovos_hotword_sensitivity = ovos_config_mark2_hotword_sensitivity if _ovos_is_mark2 else ovos_config_hotword_sensitivity %}" "$conf_file"
    assert_success

    run grep -F -q "{% set _ovos_hotword_trigger_level = ovos_config_mark2_hotword_trigger_level if _ovos_is_mark2 else ovos_config_hotword_trigger_level %}" "$conf_file"
    assert_success

    run grep -F -q "\"vad_pre_wake_enabled\": {{ ovos_config_mark2_vad_pre_wake_enabled | bool | lower }}" "$conf_file"
    assert_success
}

@test "mycroft_conf_keeps_locale_default_fallbacks_when_ovos_config_autoconfigure_is_enabled" {
    local conf_file="ansible/roles/ovos_config/templates/mycroft.conf.j2"
    local tasks_file="ansible/roles/ovos_config/tasks/install.yml"
    local defaults_file="ansible/roles/ovos_installer/defaults/main.yml"

    run grep -F -q "ovos_installer_ovos_config_autoconfigure_enabled:" "$defaults_file"
    assert_success

    run grep -F -q "ovos_installer_ovos_config_tts_gender:" "$defaults_file"
    assert_success

    run grep -F -q "\"system_unit\": \"{{ ovos_config_system_unit }}\"" "$conf_file"
    assert_success

    run grep -F -q "\"spoken_time_format\": \"{{ ovos_config_spoken_time_format }}\"" "$conf_file"
    assert_success

    run grep -F -q "_ovos_use_ovos_config_autoconfigure" "$conf_file"
    assert_failure

    run grep -F -q "not (ovos_installer_ovos_config_autoconfigure_enabled | default(false) | bool)" "$tasks_file"
    assert_success
}

@test "sounddevice_microphone_defaults_include_mark2_and_devkit" {
    local core_file="ansible/roles/ovos_virtualenv/templates/virtualenv/core-requirements.txt.j2"
    local sat_file="ansible/roles/ovos_virtualenv/templates/virtualenv/satellite-requirements.txt.j2"
    local conf_file="ansible/roles/ovos_config/templates/mycroft.conf.j2"
    local site_file="ansible/site.yml"

    run grep -E -q 'ovos_installer_raspberry_pi_4_regex: ["'"'"']\(\^\|\\\\s\)Raspberry\\\\s\+Pi\\\\s\+4\(\[\^0-9\]\|\$\)["'"'"']' "$site_file"
    assert_success

    run grep -F -q "{% set _ovos_is_raspberry_pi_4 = (ovos_installer_raspberrypi | default('')) | regex_search(ovos_installer_raspberry_pi_4_regex) %}" "$core_file"
    assert_success

    run grep -F -q "{% set _ovos_is_mark2_family = _ovos_is_raspberry_pi_4 and ('tas5806' in (ovos_installer_i2c_devices | default([]))) %}" "$core_file"
    assert_success

    run grep -F -q "{% if ansible_facts.system == 'Darwin' or _ovos_is_mark2_family %}" "$core_file"
    assert_success

    run grep -F -q "{% set _ovos_is_raspberry_pi_4 = (ovos_installer_raspberrypi | default('')) | regex_search(ovos_installer_raspberry_pi_4_regex) %}" "$sat_file"
    assert_success

    run grep -F -q "{% set _ovos_is_mark2_family = _ovos_is_raspberry_pi_4 and ('tas5806' in (ovos_installer_i2c_devices | default([]))) %}" "$sat_file"
    assert_success

    run grep -F -q "{% if ansible_facts.system == 'Darwin' or _ovos_is_mark2_family %}" "$sat_file"
    assert_success

    run grep -q "_ovos_use_sounddevice_mic" "$conf_file"
    assert_success

    run grep -F -q "{% if _ovos_use_sounddevice_mic %}" "$conf_file"
    assert_success
}

@test "mycroft_conf_applies_sounddevice_tuning_for_mark2_only" {
    local conf_file="ansible/roles/ovos_config/templates/mycroft.conf.j2"

    run grep -F -q "{% set _ovos_is_raspberry_pi_4 = (ovos_installer_raspberrypi | default('')) | regex_search(ovos_installer_raspberry_pi_4_regex) %}" "$conf_file"
    assert_success

    run grep -F -q "{% set _ovos_is_mark2_family = _ovos_is_raspberry_pi_4 and ('tas5806' in (ovos_installer_i2c_devices | default([]))) %}" "$conf_file"
    assert_success

    run grep -F -q "{% set _ovos_is_mark2 = _ovos_is_mark2_family and ('attiny1614' not in (ovos_installer_i2c_devices | default([]))) %}" "$conf_file"
    assert_success

    run grep -F -q "\"module\": \"ovos-microphone-plugin-sounddevice\"{% if _ovos_is_mark2 %}" "$conf_file"
    assert_success

    run grep -F -q "\"ovos-microphone-plugin-sounddevice\": {" "$conf_file"
    assert_success

    run grep -F -q "\"queue_maxsize\": 32" "$conf_file"
    assert_success
}

@test "mycroft_conf_defines_mark2_family_before_server_profile_guard" {
    local conf_file="ansible/roles/ovos_config/templates/mycroft.conf.j2"

    run bash -c "mark2_line=\$(grep -n -F \"{% set _ovos_is_mark2_family = _ovos_is_raspberry_pi_4 and ('tas5806' in (ovos_installer_i2c_devices | default([]))) %}\" \"$conf_file\" | head -n1 | cut -d: -f1); profile_line=\$(grep -n -F '{% if ovos_installer_profile != \"server\" %}' \"$conf_file\" | head -n1 | cut -d: -f1); [ -n \"\$mark2_line\" ] && [ -n \"\$profile_line\" ] && [ \"\$mark2_line\" -lt \"\$profile_line\" ]"
    assert_success
}

@test "mycroft_conf_sets_mark2_compatible_intent_pipeline" {
    local conf_file="ansible/roles/ovos_config/templates/mycroft.conf.j2"

    run grep -Eq "^\\{% if _ovos_mark2_ocp_legacy or _ovos_persona_llm_enabled %\\}$" "$conf_file"
    assert_failure

    run grep -F -q "\"pipeline\": [" "$conf_file"
    assert_success

    run bash -c "grep -B1 -F -- '\"pipeline\": [' \"$conf_file\" | grep -F -q '{% if _ovos_mark2_ocp_legacy %}'"
    assert_failure

    run grep -F -q "{% if _ovos_mark2_ocp_legacy %}" "$conf_file"
    assert_success

    run grep -F -q "\"legacy\": true" "$conf_file"
    assert_success

    run grep -F -q "\"ovos-stop-pipeline-plugin-high\"" "$conf_file"
    assert_success

    run grep -F -q "\"ovos-converse-pipeline-plugin\"" "$conf_file"
    assert_success

    run grep -F -q "\"ovos-ocp-pipeline-plugin-high\"" "$conf_file"
    assert_success

    run grep -F -q "\"ovos-persona-pipeline-plugin-high\"" "$conf_file"
    assert_success

    run grep -F -q "\"ovos-padatious-pipeline-plugin-high\"" "$conf_file"
    assert_success

    run grep -F -q "\"ovos-m2v-pipeline-high\"" "$conf_file"
    assert_success

    run grep -F -q "\"ovos-fallback-pipeline-plugin-high\"" "$conf_file"
    assert_success

    run grep -F -q "\"ovos-adapt-pipeline-plugin-high\"" "$conf_file"
    assert_success

    run grep -F -q "\"ovos-stop-pipeline-plugin-medium\"" "$conf_file"
    assert_success

    run grep -F -q "\"ovos-adapt-pipeline-plugin-medium\"" "$conf_file"
    assert_success

    run grep -F -q "\"ovos-common-query-pipeline-plugin\"" "$conf_file"
    assert_success

    run grep -F -q "\"ovos-fallback-pipeline-plugin-medium\"" "$conf_file"
    assert_success

    run grep -F -q "\"ovos-persona-pipeline-plugin-low\"" "$conf_file"
    assert_success

    run grep -F -q "\"ovos-fallback-pipeline-plugin-low\"" "$conf_file"
    assert_success

    run bash -c 'prev=0; for entry in "ovos-stop-pipeline-plugin-high" "ovos-converse-pipeline-plugin" "ovos-ocp-pipeline-plugin-high" "ovos-persona-pipeline-plugin-high" "ovos-padatious-pipeline-plugin-high" "ovos-m2v-pipeline-high" "ovos-fallback-pipeline-plugin-high" "ovos-adapt-pipeline-plugin-high" "ovos-stop-pipeline-plugin-medium" "ovos-adapt-pipeline-plugin-medium" "ovos-common-query-pipeline-plugin" "ovos-fallback-pipeline-plugin-medium" "ovos-persona-pipeline-plugin-low" "ovos-fallback-pipeline-plugin-low"; do line=$(grep -n -F -- "\"$entry\"" "$1" | head -n1 | cut -d: -f1); [ -n "$line" ] || exit 1; [ "$line" -gt "$prev" ] || exit 1; prev=$line; done' _ "$conf_file"
    assert_success
}

@test "mycroft_conf_hardcodes_no_homescreen_skill_id" {
    # This used to pin skill-ovos-homescreen.openvoiceos as "the current id". It is
    # not current anywhere except the channels still on ovos-skill-homescreen 3.0.3:
    # 3.0.4 renamed it to ovos-skill-homescreen.openvoiceos, which left alpha showing
    # nothing but the boot logo. Neither literal belongs in the template - the id is
    # read from the skill that is installed
    # (see the_homescreen_skill_id_comes_from_the_installed_skill).
    local file="ansible/roles/ovos_config/templates/mycroft.conf.j2"

    run grep -q "{% if ovos_installer_feature_gui | bool" "$file"
    assert_success

    run grep -q "skill-ovos-homescreen.openvoiceos" "$file"
    assert_failure

    run grep -q "ovos-skill-homescreen.openvoiceos" "$file"
    assert_failure
}

@test "mycroft_conf_enables_ipgeo_phal_plugin_and_sets_mark2_ip_lookup_url" {
    local conf_file="ansible/roles/ovos_config/templates/mycroft.conf.j2"
    local mark2_scoped_file
    mark2_scoped_file="$(mktemp)"

    run awk "/{% if _ovos_is_mark2_family %}/ { in_mark2=1 } in_mark2 { print } in_mark2 && /{% endif %}/ { in_mark2=0 }" "$conf_file"
    assert_success

    printf "%s\n" "$output" > "$mark2_scoped_file"

    run test -s "$mark2_scoped_file"
    assert_success

    run grep -F -q "\"network_tests\": {" "$mark2_scoped_file"
    assert_success

    run grep -F -q "\"ip_url\": \"{{ ovos_config_mark2_network_tests_ip_url }}\"" "$mark2_scoped_file"
    assert_success

    run grep -F -q "\"ovos-phal-plugin-ipgeo\": {" "$mark2_scoped_file"
    assert_success

    run bash -c "grep -A4 -F -- \"\\\"ovos-phal-plugin-ipgeo\\\": {\" \"$mark2_scoped_file\" | grep -q -- \"\\\"enabled\\\": true\""
    assert_success

    run grep -F -q "\"ovos-PHAL-plugin-alsa\": {" "$mark2_scoped_file"
    assert_failure

    rm -f "$mark2_scoped_file"
}

@test "macos_never_requests_precise_lite_plugin" {
    run grep -R -n "ovos-ww-plugin-precise-lite" ansible/roles/ovos_virtualenv/templates/virtualenv
    assert_failure

    run grep -q "ovos-dinkum-listener\\[{{ 'extras' if ansible_facts.system == 'Darwin' else 'extras,linux' }}\\]" ansible/roles/ovos_virtualenv/templates/virtualenv/core-requirements.txt.j2
    assert_success

    run grep -q "ovos-dinkum-listener\\[{{ 'extras' if ansible_facts.system == 'Darwin' else 'extras,linux' }}\\]" ansible/roles/ovos_virtualenv/templates/virtualenv/satellite-requirements.txt.j2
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

@test "ggwave_is_disabled_by_default" {
    local defaults_file="ansible/roles/ovos_installer/defaults/main.yml"

    run grep -q "^ovos_installer_enable_ggwave: false$" "$defaults_file"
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

@test "ovos_config_defaults_guard_ansible_facts_system_references" {
    local file="ansible/roles/ovos_config/defaults/main.yml"

    run grep -F -q "(ansible_facts.system | default('')) == 'Linux'" "$file"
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

@test "site_includes_shared_input_contract_role" {
    run grep -q "role: ovos_contract" ansible/site.yml
    assert_success

    run grep -q "Assert shared installer input contract" ansible/roles/ovos_contract/tasks/main.yml
    assert_success
}

@test "installer_includes_containers_role_only_for_containers_method" {
    local file="ansible/roles/ovos_installer/tasks/main.yml"

    run bash -c "grep -A6 -F -- \"- name: Include ovos_containers role\" \"$file\" | grep -F -q -- \"ovos_installer_method == \\\"containers\\\"\""
    assert_success

    run bash -c "grep -A6 -F -- \"- name: Include ovos_containers role\" \"$file\" | grep -F -q -- \"ovos_installer_is_cleaning\""
    assert_failure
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

@test "every_ci_job_that_uninstalls_proves_the_machine_was_given_back" {
    # An uninstall step that only has to exit zero proved nothing for two years: the
    # scenario "uninstall" was an install, and the cleanup it runs had not run since
    # March. Any job that uninstalls has to snapshot the machine before its install
    # and compare it after the uninstall.
    local workflow
    for workflow in .github/workflows/scenarios-ubuntu2404.yml .github/workflows/macos_ci.yml; do
        run awk '
            /^  [a-z0-9-]+:$/ { if (job != "" && uninstalls && !(snap && compare)) bad = bad " " job
                                 job = $1; uninstalls = snap = compare = 0 }
            /uninstall: true|scenario-uninstall\.yml|s\/\^uninstall: false\$\/uninstall: true\// { uninstalls = 1 }
            /machine_state\.sh snapshot/ { snap = 1 }
            /machine_state\.sh compare/ { compare = 1 }
            END { if (job != "" && uninstalls && !(snap && compare)) bad = bad " " job
                  if (bad != "") { print "uninstalls without proving it:" bad; exit 1 } }
        ' "$workflow"
        assert_success
    done

    [ -x .github/scripts/machine_state.sh ]
    # Every allowed difference carries its reason on the lines above it.
    run awk '/^#/ { reasoned = 1 } /^[[:space:]]*$/ { reasoned = 0 }
             /^[a-z]+ (added|removed) / { if (!reasoned) { print "no reason for: " $0; exit 1 } }' .github/scripts/machine_state.allow
    assert_success
}

@test "the_ci_proves_an_uninstall_keeps_the_users_own_virtualenvs" {
    # setup.sh removed ~/.venvs whole after every uninstall, and with it every
    # virtualenv the user kept beside the installer's. The runners have none, so the
    # comparison could not see it until the CI planted one before the install.
    run grep -nE 'rm -rf "?[$][{]?(venv_root|RUN_AS_HOME[}]?/[.]venvs)[}"]*$' setup.sh utils/common.sh
    assert_failure
    local workflow
    for workflow in .github/workflows/scenarios-ubuntu2404.yml .github/workflows/macos_ci.yml; do
        run grep -c 'mkdir -p .*~/[.]venvs/users-own' "$workflow"
        assert_output "1"
    done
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

@test "setup_never_removes_roots_ansible_directory_it_did_not_create" {
    # An admin's collections live in /root/.ansible too; setup.sh reads them.
    run bash -c "grep -nE 'rm -rf .*/root/\\.ansible' setup.sh utils/common.sh | grep -v 'ROOT_ANSIBLE_DIR'"
    assert_failure
    run bash -c 'note=$(grep -n "^note_root_ansible_state$" setup.sh | cut -d: -f1); venv=$(grep -n "^create_python_venv$" setup.sh | cut -d: -f1); [ -n "$note" ] && [ -n "$venv" ] && [ "$note" -lt "$venv" ]'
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

@test "roles_use_ansible_core_2_17_compatible_cleaning_flow" {
    run grep -R -nE "(^|[[:space:]-])(ansible\\.builtin\\.)?meta:[[:space:]]*end_role([[:space:]]|$)" ansible/roles
    assert_failure
}

@test "install_bats_helpers_pins_helper_refs" {
    local script_file=".github/scripts/install_bats_helpers.sh"

    run grep -F -q 'BATS_SUPPORT_REF' "$script_file"
    assert_success

    run grep -F -q 'BATS_ASSERT_REF' "$script_file"
    assert_success

    run grep -F -q -- '--branch "$bats_support_ref"' "$script_file"
    assert_success

    run grep -F -q -- '--branch "$bats_assert_ref"' "$script_file"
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

@test "the_audio_tuning_cleanup_owns_its_restart_handlers" {
    # The shared "Restart PipeWire" belongs to ovos_services, which is imported with
    # "when: not ovos_installer_is_cleaning" - and a static import applies that to its
    # handlers too. They also test facts only the install sets. So during an uninstall
    # they are registered but can never run: the files go and the sound server is
    # never told, which leaves the devices there until the user reboots. The cleanup
    # carries its own handlers instead.
    local handlers_file="ansible/roles/ovos_audio_tuning/handlers/main.yml"
    local uninstall_file="ansible/roles/ovos_audio_tuning/tasks/uninstall.yml"

    [ -f "$handlers_file" ]

    run grep -q "name: Restart PipeWire after audio tuning cleanup" "$handlers_file"
    assert_success

    run grep -q "name: Restart WirePlumber after audio tuning cleanup" "$handlers_file"
    assert_success

    # Nothing in the cleanup may notify the handlers that are not loaded.
    run grep -E -q "notify: Restart (PipeWire|WirePlumber)$" "$uninstall_file"
    assert_failure

    run grep -q "notify: Restart PipeWire after audio tuning cleanup" "$uninstall_file"
    assert_success

    # And they must not depend on facts only an install sets. Comments may name one
    # to explain why, so this looks at the code rather than the whole file.
    run bash -c "grep -v '^[[:space:]]*#' '$handlers_file' | grep -q 'ovos_sound_detect_sound_server'"
    assert_failure
}

@test "the_installer_says_how_to_talk_to_ovos_without_a_microphone" {
    # The package is ovos-tui-client and the command is ovos-tui, which nobody guesses.
    # It is the first thing to reach for after an install - it answers whether OVOS is
    # alive at all, separately from audio - and a user reported never finding it:
    # "I never found how to invoke the text-only GUI ... I'm not certain it ever
    # installed". So the installer says it, on the finish screen and in the play, since
    # a scenario install never sees the screen.
    #
    # Rendered rather than grepped: what matters is the command a given install is told
    # to run, and only where that command exists.
    local method profile out
    for method in virtualenv containers; do
        for profile in ovos server satellite; do
            run bash -c "export RUN_AS_HOME=/x METHOD=$method LOCALE=en-us PROFILE=$profile; \
                source tui/finish.sh >/dev/null 2>&1 || true; \
                printf '%s' \"\${OVOS_TEXT_CLIENT_COMMAND}\""
            assert_success
            out="$output"

            # A satellite has no core and no ovos_cli container, so it has no ovos-tui.
            if [ "$profile" = "satellite" ]; then
                [ -z "$out" ]
            elif [ "$method" = "containers" ] && [ "$profile" = "server" ]; then
                # docker-compose.server.yml defines no ovos_cli either.
                [ -z "$out" ]
            elif [ "$method" = "containers" ]; then
                [ "$out" = "docker exec -it ovos_cli ovos-tui" ]
            else
                [ "$out" = "ovos-tui" ]
            fi
        done
    done

    # Every locale has to print it, not just en-us. The service-scope hint next to it is
    # interpolated in en-us alone, so thirteen languages silently drop it - that is the
    # trap this guards against. Each locale is rendered, with the satellite case checked
    # too: a satellite has no ovos-tui and must be told nothing.
    local locale rendered
    for locale in tui/locales/*/; do
        locale="$(basename "$locale")"

        run bash -c "export RUN_AS_HOME=/x METHOD=virtualenv LOCALE=$locale PROFILE=ovos; \
            source tui/finish.sh >/dev/null 2>&1 || true; \
            source tui/locales/$locale/finish.sh; printf '%s' \"\$CONTENT\""
        assert_success
        assert_output --partial "ovos-tui"

        run bash -c "export RUN_AS_HOME=/x METHOD=containers LOCALE=$locale PROFILE=ovos; \
            source tui/finish.sh >/dev/null 2>&1 || true; \
            source tui/locales/$locale/finish.sh; printf '%s' \"\$CONTENT\""
        assert_success
        assert_output --partial "docker exec -it ovos_cli ovos-tui"

        run bash -c "export RUN_AS_HOME=/x METHOD=virtualenv LOCALE=$locale PROFILE=satellite \
            SATELLITE_KEY=0123456789abcdef HIVEMIND_HOST=h HIVEMIND_PORT=5678; \
            source tui/finish.sh >/dev/null 2>&1 || true; \
            source tui/locales/$locale/finish.sh; printf '%s' \"\$CONTENT\""
        assert_success
        refute_output --partial "ovos-tui"
    done

    # And the play says it too, for the installs that never reach the screen.
    run grep -q "ovos-tui" ansible/roles/ovos_finalize/tasks/main.yml
    assert_success

    run bash -c "grep -A14 -F -- 'Say how to talk to OVOS from a terminal' ansible/roles/ovos_finalize/tasks/main.yml | grep -q \"ovos_installer_profile != 'satellite'\""
    assert_success

    # The containers half of that condition, pinned exactly rather than through a line
    # window: docker-compose.server.yml defines no ovos_cli, so a containers server must
    # not be told to exec into one. Dropping this would otherwise leave the assertions
    # above passing.
    run grep -Fq -- "ovos_installer_method != 'containers' or (ovos_installer_is_desktop_profile | default(false) | bool)" ansible/roles/ovos_finalize/tasks/main.yml
    assert_success

    # The finish screen is shell and never sees Ansible's variables, so the container
    # name is a literal there while the play resolves ovos_containers_container_ovos_cli.
    # Two spellings of one name: tie them together so renaming the container breaks this
    # instead of quietly printing a command that execs into nothing.
    local cli_container
    cli_container="$(grep -E '^ovos_containers_container_ovos_cli:' ansible/roles/ovos_containers/defaults/main.yml | awk '{print $2}')"
    [ -n "$cli_container" ]

    run bash -c "export RUN_AS_HOME=/x METHOD=containers LOCALE=en-us PROFILE=ovos; \
        source tui/finish.sh >/dev/null 2>&1 || true; printf '%s' \"\${OVOS_TEXT_CLIENT_COMMAND}\""
    assert_success
    assert_output "docker exec -it ${cli_container} ovos-tui"
}

@test "uninstall_enables_package_removal_by_default" {
    run grep -q 'ovos_installer_uninstall_remove_packages: "{{ ovos_installer_is_cleaning | bool }}"' ansible/roles/ovos_installer/defaults/main.yml
    assert_success
}

@test "telemetry_uses_installer_detected_sound_fallback" {
    run grep -q "ovos_installer_sound_server" ansible/roles/ovos_telemetry/tasks/main.yml
    assert_success

    run grep -q "| trim" ansible/roles/ovos_telemetry/tasks/main.yml
    assert_success

    run grep -q "sound_server: \"{{ _telemetry_sound_server }}\"" ansible/roles/ovos_telemetry/tasks/main.yml
    assert_success

    run grep -q "display_server: \"{{ ovos_installer_display_server | default('unknown') | lower }}\"" ansible/roles/ovos_telemetry/tasks/main.yml
    assert_success

    run grep -q "ovos_telemetry_feature_llm" ansible/roles/ovos_telemetry/defaults/main.yml
    assert_success

    run grep -q "llm_feature: \"{{ ovos_telemetry_feature_llm | default(false) | bool }}\"" ansible/roles/ovos_telemetry/tasks/main.yml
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

@test "telemetry_is_withheld_from_continuous_integration_runs" {
    # A build is not a user. This installer's own CI reported sixty satellite installs in
    # nine days before anyone noticed, and correcting that workflow only fixed the one
    # repository - forks run the same workflow from their own copy and kept reporting.
    # So the refusal lives at the point of sending, where every caller passes through it.
    #
    # Asserted by running the decision, not by reading it: the earlier version of this
    # guard read ansible_env, which is populated only once facts are gathered. site.yml
    # gathers none, so that version answered "not CI" on a runner that plainly was one
    # and telemetry went out anyway. A grep for the variable name would still have passed.
    run grep -q "gather_facts: false" ansible/site.yml
    assert_success

    local defaults_file="$PWD/ansible/roles/ovos_telemetry/defaults/main.yml"
    local gate_playbook
    gate_playbook="$(mktemp "${BATS_TEST_TMPDIR:-/tmp}/telemetry_ci_gate.XXXXXX.yml")"
    cat >"$gate_playbook" <<YAML
- hosts: localhost
  gather_facts: false
  tasks:
    - ansible.builtin.include_vars:
        file: "$defaults_file"
    - ansible.builtin.assert:
        that:
          - (ovos_telemetry_should_share | bool) == (lookup('env', 'EXPECT_SHARE') == 'yes')
        fail_msg: >-
          should_share={{ ovos_telemetry_should_share }} but EXPECT_SHARE={{ lookup('env', 'EXPECT_SHARE') }}
          (markers seen: {{ ovos_telemetry_ci_markers_set }})
YAML

    # This suite runs inside CI itself, so the workstation cases only mean anything with
    # every marker cleared first.
    local -a clean=(env)
    local marker
    for marker in CI GITHUB_ACTIONS GITLAB_CI JENKINS_URL BUILDKITE CIRCLECI TRAVIS \
        TEAMCITY_VERSION TF_BUILD BITBUCKET_BUILD_NUMBER DRONE APPVEYOR; do
        clean+=("-u" "$marker")
    done

    # A runner that announces itself is not counted.
    run "${clean[@]}" CI=true EXPECT_SHARE=no ansible-playbook -i localhost, -c local "$gate_playbook"
    assert_success
    run "${clean[@]}" GITHUB_ACTIONS=true EXPECT_SHARE=no ansible-playbook -i localhost, -c local "$gate_playbook"
    assert_success
    run "${clean[@]}" GITLAB_CI=true EXPECT_SHARE=no ansible-playbook -i localhost, -c local "$gate_playbook"
    assert_success

    # CI=false is what several tools export to mean the opposite, so presence alone must
    # not be the test - that reading would silence telemetry on ordinary machines.
    run "${clean[@]}" CI=false EXPECT_SHARE=yes ansible-playbook -i localhost, -c local "$gate_playbook"
    assert_success
    run "${clean[@]}" CI= EXPECT_SHARE=yes ansible-playbook -i localhost, -c local "$gate_playbook"
    assert_success

    # With nothing set, a real install still reports. Without this case the guard would be
    # indistinguishable from one that switched telemetry off for everybody.
    run "${clean[@]}" EXPECT_SHARE=yes ansible-playbook -i localhost, -c local "$gate_playbook"
    assert_success

    # And someone deliberately exercising the telemetry path from a pipeline can still say so.
    run "${clean[@]}" CI=true EXPECT_SHARE=yes ansible-playbook -i localhost, -c local \
        -e ovos_telemetry_allow_in_ci=true "$gate_playbook"
    assert_success

    rm -f "$gate_playbook"

    # The role must consult the decision rather than carry its own copy of it.
    run grep -q "when: ovos_telemetry_should_share | bool" ansible/roles/ovos_telemetry/tasks/main.yml
    assert_success
}

@test "sound_role_never_writes_invalid_n_a_asound_defaults" {
    local defaults_file="ansible/roles/ovos_sound/defaults/main.yml"
    local tasks_file="ansible/roles/ovos_sound/tasks/install.yml"

    run grep -q "ovos_sound_supported_alsa_defaults" "$defaults_file"
    assert_success

    run grep -q "ovos_sound_mark2_default_server: pipewire" "$defaults_file"
    assert_success

    run grep -q "Resolve ALSA default backend for .asoundrc" "$tasks_file"
    assert_success

    run bash -c "grep -A14 -F -- \"- name: Resolve ALSA default backend for .asoundrc\" \"$tasks_file\" | grep -F -q -- \"ovos_sound_mark2_default_server\""
    assert_success

    run bash -c "grep -A22 -F -- \"- name: Resolve ALSA default backend for .asoundrc\" \"$tasks_file\" | grep -F -q -- \"_ovos_sound_mark2_fallback_server in ovos_sound_supported_alsa_defaults\""
    assert_success

    run grep -F -q "regex_search(ovos_installer_raspberry_pi_4_regex)" "$tasks_file"
    assert_success

    run bash -c "grep -A10 -F -- \"- name: Generate .asoundrc based on detected sound server (Raspberry Pi only)\" \"$tasks_file\" | grep -F -q -- \"pcm.!default {{ ovos_sound_asoundrc_server }}\""
    assert_success

    run bash -c "grep -A10 -F -- \"- name: Generate .asoundrc based on detected sound server (Raspberry Pi only)\" \"$tasks_file\" | grep -F -q -- \"ctl.!default {{ ovos_sound_asoundrc_server }}\""
    assert_success

    run bash -c "grep -A14 -F -- \"- name: Generate .asoundrc based on detected sound server (Raspberry Pi only)\" \"$tasks_file\" | grep -F -q -- \"ovos_sound_asoundrc_server | length > 0\""
    assert_success

    run grep -q "pcm.!default {{ ovos_sound_detect_sound_server.stdout }}" "$tasks_file"
    assert_failure
}

@test "sound_role_starts_sound_server_before_redetection" {
    local tasks_file="ansible/roles/ovos_sound/tasks/install.yml"

    run grep -q "Ensure PipeWire user sound services are running before detection" "$tasks_file"
    assert_success

    run grep -q "Ensure PulseAudio user sound service is running before detection" "$tasks_file"
    assert_success

    run bash -c "pipewire_line=\$(grep -n \"Ensure PipeWire user sound services are running before detection\" \"$tasks_file\" | head -n1 | cut -d: -f1); redetect_line=\$(grep -n \"Re-detect sound server\" \"$tasks_file\" | head -n1 | cut -d: -f1); [ -n \"\$pipewire_line\" ] && [ -n \"\$redetect_line\" ] && [ \"\$pipewire_line\" -lt \"\$redetect_line\" ]"
    assert_success

    run bash -c "pulseaudio_line=\$(grep -n \"Ensure PulseAudio user sound service is running before detection\" \"$tasks_file\" | head -n1 | cut -d: -f1); redetect_line=\$(grep -n \"Re-detect sound server\" \"$tasks_file\" | head -n1 | cut -d: -f1); [ -n \"\$pulseaudio_line\" ] && [ -n \"\$redetect_line\" ] && [ \"\$pulseaudio_line\" -lt \"\$redetect_line\" ]"
    assert_success
}

@test "homeassistant_settings_use_single_skill_directory" {
    run grep -q 'ovos_installer_homeassistant_skill_id: "skill-homeassistant.oscillatelabsllc"' ansible/roles/ovos_installer/defaults/main.yml
    assert_success

    run grep -q "ovos_installer_homeassistant_legacy_skill_ids" ansible/roles/ovos_installer/defaults/main.yml
    assert_failure

    run grep -q "_ovos_homeassistant_skill_id" ansible/roles/ovos_config/tasks/install.yml
    assert_success

    run grep -q "Write Home Assistant skill settings.json" ansible/roles/ovos_config/tasks/install.yml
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

@test "ovos_config_autoconfigure_merges_existing_config_for_virtualenv_and_containers" {
    local virtualenv_tasks="ansible/roles/ovos_virtualenv/tasks/venv.yml"
    local container_tasks="ansible/roles/ovos_containers/tasks/composer.yml"
    local defaults_file="$PWD/ansible/roles/ovos_installer/defaults/main.yml"
    local gate_playbook

    gate_playbook="$(mktemp)"
    cat > "$gate_playbook" <<YAML
- hosts: localhost
  gather_facts: false
  vars:
    ovos_installer_method: virtualenv
    ovos_virtualenv_run_ovos_config: true
  tasks:
    - ansible.builtin.include_vars:
        file: "$defaults_file"
    - ansible.builtin.assert:
        that:
          - ovos_installer_ovos_config_autoconfigure_enabled | bool
YAML

    run grep -q "ovos_virtualenv_mycroft_conf" "$virtualenv_tasks"
    assert_failure

    run grep -q "ovos_virtualenv_mycroft_conf.stat.exists" "$virtualenv_tasks"
    assert_failure

    run grep -F -q "{{ ovos_installer_ovos_config_tts_gender }}" "$virtualenv_tasks"
    assert_success

    run grep -F -q "ovos_installer_ovos_config_autoconfigure_enabled | default(false) | bool" "$virtualenv_tasks"
    assert_success

    run grep -F -q "{{ ovos_installer_ovos_config_tts_gender }}" "$container_tasks"
    assert_success

    # Always --online. Never neither: autoconfigure then goes hybrid (the voice on the
    # device, recognition on the public servers), which is not one of the two speech
    # choices the installer offers. And never --offline, not even for local speech:
    # local speech replaces each half it proves works afterwards, and --offline would
    # leave a half that fails on the offline recommendation that just failed - a
    # Spanish voice phoonnx cannot speak, and a mute device.
    run grep -F -q "ovos-config autoconfigure --lang {{ ovos_installer_locale }} --online" "$container_tasks"
    assert_success
    run bash -c "awk '/Merge ovos-config language recommendations into mycroft.conf/,/changed_when/' '$virtualenv_tasks' | grep -q -- '- --online$'"
    assert_success
    run bash -c "grep -h -v '^[[:space:]]*#' '$container_tasks' '$virtualenv_tasks' | grep -q -- '--offline'"
    assert_failure

    run grep -F -q "ovos_installer_ovos_config_autoconfigure_enabled | default(false) | bool" "$container_tasks"
    assert_success

    run ansible-playbook -i localhost, -c local "$gate_playbook"
    rm -f "$gate_playbook"
    assert_success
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

@test "homeassistant_url_defaults_port_only_for_http" {
    run grep -q 'if \[ "\$proto" == "http" \]; then' tui/homeassistant.sh
    assert_success

    run grep -q 'default_port="8123"' tui/homeassistant.sh
    assert_success

    run grep -q 'if \[ -n "\$default_port" \]; then' tui/homeassistant.sh
    assert_success

    run grep -q 'if \[ "\$proto" == "https" \]; then' tui/homeassistant.sh
    assert_success

    run grep -q 'authority="\${authority%:8123}"' tui/homeassistant.sh
    assert_success

    run grep -q 'normalize_homeassistant_url()' tui/homeassistant.sh
    assert_success

    run grep -q 'HOMEASSISTANT_URL="\$(normalize_homeassistant_url "\$ha_existing_url")"' tui/homeassistant.sh
    assert_success
}

@test "llm_feature_writes_openvoiceos_persona_profile_and_secret_extra_vars" {
    run grep -q "SCENARIO_ALLOWED_FEATURES=(skills extra_skills gui homeassistant llm)" utils/constants.sh
    assert_success

    run grep -q "SCENARIO_ALLOWED_OPTIONS=(features channel hardware share_telemetry share_usage_telemetry profile method uninstall raspberry_pi_tuning hivemind llm speech_engine wake_word)" utils/constants.sh
    assert_success

    run grep -q "SCENARIO_ALLOWED_LLM_OPTIONS=(api_url key model persona max_tokens temperature top_p)" utils/constants.sh
    assert_success

    run grep -q '\.llm | to_entries | map(\[.key, .value\] | join("=")) | .\[]' utils/scenario.sh
    assert_success

    run grep -q "case \"\$option\" in" utils/scenario.sh
    assert_success

    run grep -q "llm)" utils/scenario.sh
    assert_success

    run grep -q "export LLM_API_URL=" utils/scenario.sh
    assert_success

    run grep -q "export LLM_API_KEY=" utils/scenario.sh
    assert_success

    run grep -q "export LLM_MODEL=" utils/scenario.sh
    assert_success

    run grep -q "export LLM_PERSONA=" utils/scenario.sh
    assert_success

    run grep -q "export LLM_MAX_TOKENS=" utils/scenario.sh
    assert_success

    run grep -q "export LLM_TEMPERATURE=" utils/scenario.sh
    assert_success

    run grep -q "export LLM_TOP_P=" utils/scenario.sh
    assert_success

    run grep -q 'ovos_installer_feature_llm=${FEATURE_LLM}' setup.sh
    assert_success

    run grep -q "HOMEASSISTANT_API_KEY=\"\${HOMEASSISTANT_API_KEY:-}\" LLM_API_KEY=\"\${LLM_API_KEY:-}\" jq -c -n" setup.sh
    assert_success

    run grep -q '\[ "\${FEATURE_LLM:-false}" == "true" \]' setup.sh
    assert_success

    run grep -q '\[ -n "\${LLM_MODEL:-}" \]' setup.sh
    assert_success

    run grep -q '\[ -n "\${LLM_PERSONA:-}" \]' setup.sh
    assert_failure

    run grep -q "ovos_installer_llm_model: \$llm_model" setup.sh
    assert_success

    run grep -q "ovos_installer_llm_max_tokens: \$llm_max_tokens" setup.sh
    assert_success

    run grep -q "ovos_installer_llm_temperature: \$llm_temperature" setup.sh
    assert_success

    run grep -q "ovos_installer_llm_top_p: \$llm_top_p" setup.sh
    assert_success

    run grep -q "ovos_installer_llm_api_key: (env.LLM_API_KEY // \"\")" setup.sh
    assert_success

    run grep -q "ovos_installer_llm_model:" ansible/roles/ovos_installer/defaults/main.yml
    assert_success

    run grep -q 'ovos_installer_llm_model: ""' ansible/roles/ovos_installer/defaults/main.yml
    assert_success

    run grep -q "ovos_installer_llm_max_tokens: 300" ansible/roles/ovos_installer/defaults/main.yml
    assert_success

    run grep -q "ovos_installer_llm_temperature: 0.2" ansible/roles/ovos_installer/defaults/main.yml
    assert_success

    run grep -q "ovos_installer_llm_top_p: 0.1" ansible/roles/ovos_installer/defaults/main.yml
    assert_success

    run grep -F -q "ovos_installer_llm_persona: \"Respond in the same language as the user in a plain spoken style for a voice assistant." ansible/roles/ovos_installer/defaults/main.yml
    assert_success

    run grep -q "ovos_installer_llm_model | default('') | trim | length > 0" ansible/roles/ovos_installer/tasks/assert.yml
    assert_success

    run grep -F -q "(ovos_installer_llm_max_tokens | default(300, true) | string | trim | int) > 0" ansible/roles/ovos_installer/tasks/assert.yml
    assert_success

    run grep -F -q "(ovos_installer_llm_temperature | default(0.2) | string | trim) is match('^([0-9]+([.][0-9]+)?|[.][0-9]+)$')" ansible/roles/ovos_installer/tasks/assert.yml
    assert_success

    run grep -F -q "(ovos_installer_llm_temperature | default(0.2) | float) >= 0" ansible/roles/ovos_installer/tasks/assert.yml
    assert_success

    run grep -F -q "(ovos_installer_llm_temperature | default(0.2) | float) <= 2" ansible/roles/ovos_installer/tasks/assert.yml
    assert_success

    run grep -F -q "(ovos_installer_llm_top_p | default(0.1) | string | trim) is match('^([0-9]+([.][0-9]+)?|[.][0-9]+)$')" ansible/roles/ovos_installer/tasks/assert.yml
    assert_success

    run grep -F -q "(ovos_installer_llm_top_p | default(0.1) | float) >= 0" ansible/roles/ovos_installer/tasks/assert.yml
    assert_success

    run grep -F -q "(ovos_installer_llm_top_p | default(0.1) | float) <= 1" ansible/roles/ovos_installer/tasks/assert.yml
    assert_success

    run grep -q '"persona": {' ansible/roles/ovos_config/templates/mycroft.conf.j2
    assert_success

    run grep -q '"solvers": \[' ansible/roles/ovos_config/tasks/install.yml
    assert_success

    # Rendered with string numbers, which is what ansible-core 2.17 hands over.
    run python3 - <<'PY'
import json
import jinja2
import yaml

tasks = yaml.safe_load(open("ansible/roles/ovos_config/tasks/install.yml"))
block = next(t for t in tasks if t["name"].startswith("Configure ovos-persona LLM settings"))["block"]
write = next(t for t in block if t["name"] == "Write ovos-persona LLM profile")
env = jinja2.Environment()
env.filters["to_nice_json"] = json.dumps
profile = json.loads(env.from_string(write["ansible.builtin.copy"]["content"]).render(
    _ovos_llm_persona_name="OVOS Installer LLM", _ovos_llm_model="m1",
    ovos_installer_llm_api_url="https://x/v1", ovos_installer_llm_api_key="sk-x",
    ovos_installer_llm_persona="Be short.", _ovos_llm_max_tokens="320",
    _ovos_llm_temperature="0.2", _ovos_llm_top_p="0.1"))
engine = {"api_url": "https://x/v1", "key": "sk-x", "model": "m1", "system_prompt": "Be short.",
          "max_tokens": 320, "temperature": 0.2, "top_p": 0.1}
assert profile == {
    "name": "OVOS Installer LLM",
    "handlers": ["ovos-chat-openai-plugin"], "ovos-chat-openai-plugin": engine,
    "solvers": ["ovos-solver-openai-plugin"], "ovos-solver-openai-plugin": engine,
}, profile
PY
    assert_success

    run grep -q "_ovos_llm_model: \"{{ ovos_installer_llm_model | default('') | trim }}\"" ansible/roles/ovos_config/tasks/install.yml
    assert_success

    run grep -q "_ovos_llm_max_tokens: \"{{ ovos_installer_llm_max_tokens | default(300, true) | string | trim | int }}\"" ansible/roles/ovos_config/tasks/install.yml
    assert_success

    run grep -q "_ovos_llm_temperature: \"{{ ovos_installer_llm_temperature | default(0.2) | string | trim | float }}\"" ansible/roles/ovos_config/tasks/install.yml
    assert_success

    run grep -q "_ovos_llm_top_p: \"{{ ovos_installer_llm_top_p | default(0.1) | string | trim | float }}\"" ansible/roles/ovos_config/tasks/install.yml
    assert_success

    run grep -q '"model": _ovos_llm_model' ansible/roles/ovos_config/tasks/install.yml
    assert_success

    run grep -q '"model": ovos_installer_llm_model' ansible/roles/ovos_config/tasks/install.yml
    assert_failure

    run grep -q '"system_prompt": ovos_installer_llm_persona' ansible/roles/ovos_config/tasks/install.yml
    assert_success

    run grep -q '"max_tokens": _ovos_llm_max_tokens' ansible/roles/ovos_config/tasks/install.yml
    assert_success

    run grep -q '"temperature": _ovos_llm_temperature' ansible/roles/ovos_config/tasks/install.yml
    assert_success

    run grep -q '"top_p": _ovos_llm_top_p' ansible/roles/ovos_config/tasks/install.yml
    assert_success

    run grep -q '"persona": ovos_installer_llm_persona' ansible/roles/ovos_config/tasks/install.yml
    assert_failure

    run grep -q '.solvers\["ovos-solver-openai-plugin"\]\.system_prompt' tui/llm.sh
    assert_success

    run grep -F -q 'source "utils/llm_defaults.sh"' tui/llm.sh
    assert_success

    run grep -F -q '_llm_bootstrap_default_persona="$LLM_DEFAULT_PERSONA"' tui/llm.sh
    assert_success

    run grep -q 'normalize_llm_persona_default()' tui/llm.sh
    assert_success

    run grep -F -q 'LLM_PERSONA="${LLM_PERSONA:-$LLM_DEFAULT_PERSONA}"' tui/llm.sh
    assert_success

    run grep -F -q 'LLM_PERSONA="$(normalize_llm_persona_default "$LLM_PERSONA")"' tui/llm.sh
    assert_success

    run grep -F -q 'export LLM_PERSONA' tui/llm.sh
    assert_success

    run grep -F -q 'llm_persona_default="${LLM_PERSONA:-$LLM_DEFAULT_PERSONA}"' tui/llm.sh
    assert_success

    run grep -q '.solvers\["ovos-solver-openai-plugin"\]\.max_tokens' tui/llm.sh
    assert_success

    run grep -q '.solvers\["ovos-solver-openai-plugin"\]\.temperature' tui/llm.sh
    assert_success

    run grep -q '.solvers\["ovos-solver-openai-plugin"\]\.top_p' tui/llm.sh
    assert_success

    run grep -F -q 'source "utils/llm_defaults.sh"' utils/argparse.sh
    assert_success

    run grep -F -q 'export LLM_MAX_TOKENS="${LLM_MAX_TOKENS:-$LLM_DEFAULT_MAX_TOKENS}"' utils/argparse.sh
    assert_success

    run grep -F -q 'export LLM_TEMPERATURE="${LLM_TEMPERATURE:-$LLM_DEFAULT_TEMPERATURE}"' utils/argparse.sh
    assert_success

    run grep -F -q 'export LLM_TOP_P="${LLM_TOP_P:-$LLM_DEFAULT_TOP_P}"' utils/argparse.sh
    assert_success
}

@test "macos_precise_onnx_is_cpu_guarded_in_requirements" {
    run grep -q "{% if (ovos_installer_cpu_is_capable | default(false)) | bool %}" ansible/roles/ovos_virtualenv/templates/virtualenv/core-requirements.txt.j2
    assert_success

    run grep -q "{% if (ovos_installer_cpu_is_capable | default(false)) | bool %}" ansible/roles/ovos_virtualenv/templates/virtualenv/satellite-requirements.txt.j2
    assert_success
}

@test "virtualenv_requirements_explicitly_install_configured_vad_plugins" {
    local core_file="ansible/roles/ovos_virtualenv/templates/virtualenv/core-requirements.txt.j2"
    local satellite_file="ansible/roles/ovos_virtualenv/templates/virtualenv/satellite-requirements.txt.j2"
    local conf_file="ansible/roles/ovos_config/templates/mycroft.conf.j2"

    run grep -F -q 'ovos-vad-plugin-silero' "$core_file"
    assert_success

    run grep -F -q 'ovos-vad-plugin-webrtcvad' "$core_file"
    assert_success

    run grep -F -q 'ovos-vad-plugin-silero' "$satellite_file"
    assert_success

    run grep -F -q 'ovos-vad-plugin-webrtcvad' "$satellite_file"
    assert_success

    run grep -F -q '"module": "{{ '\''ovos-vad-plugin-silero'\'' if (ovos_installer_cpu_is_capable | default(false)) | bool else '\''ovos-vad-plugin-webrtcvad'\'' }}"' "$conf_file"
    assert_success
}

@test "installer_detects_and_passes_hardware_model" {
    run grep -q "detect_hardware_model" setup.sh
    assert_success

    run grep -F -q "ovos_installer_hardware='\${HARDWARE_MODEL}'" setup.sh
    assert_success
}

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

@test "readme_terminal_client_screenshot_is_present" {
    # The point of the section is that a reader sees there is a terminal they
    # can talk to OVOS through, so a missing image defeats it entirely.
    [ -f docs/images/ovos-tui-client.png ] || { echo "missing terminal client screenshot" >&2; return 1; }

    run grep -F -q 'docs/images/ovos-tui-client.png' README.md
    assert_success

    run grep -F -q 'docs/terminal-client.md' README.md
    assert_success
}

@test "readme_telemetry_charts_have_both_themes_and_are_generated" {
    # The charts are rendered by a script and refreshed by a workflow. A hand-
    # drawn one would go stale silently, and a light-only one is unreadable on
    # GitHub's dark theme, which is what <picture> is doing here.
    local chart

    for chart in telemetry-os telemetry-features; do
        [ -f "docs/images/${chart}-light.svg" ] || { echo "missing ${chart}-light.svg" >&2; return 1; }
        [ -f "docs/images/${chart}-dark.svg" ] || { echo "missing ${chart}-dark.svg" >&2; return 1; }

        run grep -F -q "docs/images/${chart}-dark.svg" README.md
        assert_success
        run grep -F -q "docs/images/${chart}-light.svg" README.md
        assert_success
    done

    run test -x scripts/render_telemetry_charts.py
    assert_success

    run grep -F -q 'render_telemetry_charts.py' .github/workflows/telemetry_charts.yml
    assert_success
}

@test "readme_telemetry_badges_are_rendered_from_the_public_summary" {
    # The badges are files in the repository, refreshed by the same script and
    # workflow as the charts. A live one shows "inaccessible" when the fetch fails.
    local badge

    for badge in installs distributions countries; do
        [ -f "docs/images/telemetry-badge-${badge}.svg" ] || { echo "missing telemetry-badge-${badge}.svg" >&2; return 1; }

        run grep -F -q "docs/images/telemetry-badge-${badge}.svg" README.md
        assert_success
    done

    run grep -F -q 'img.shields.io/badge/dynamic' README.md
    assert_failure

    run grep -F -q 'telemetry.smartgic.io/ovos-installer/dashboard-summary/' scripts/render_telemetry_charts.py
    assert_success
}

function anchors_of() {
    # GitHub builds a heading anchor by lowercasing, dropping anything that is
    # not a word character, space or hyphen, then joining on hyphens.
    grep -E '^#{1,6} ' "$1" 2>/dev/null | sed -E '
        s/^#{1,6}[[:space:]]+//
        s/`//g
        s/\[([^]]*)\]\([^)]*\)/\1/g
    ' | tr '[:upper:]' '[:lower:]' | sed -E '
        s/[^a-z0-9 _-]//g
        s/[[:space:]]+/-/g
    '
}

@test "docs_links_between_markdown_files_resolve" {
    # The README is deliberately short and hands the detail to docs/, which
    # only works while the links do. A renamed file otherwise reads fine and
    # goes nowhere.
    local file link target fragment missing=0

    for file in README.md docs/*.md; do
        while read -r link; do
            case "$link" in
                http*) continue ;;
            esac
            target="$(dirname "$file")/${link%%#*}"
            if [ -n "${link%%#*}" ] && [ ! -e "$target" ]; then
                echo "broken link in $file: $link" >&2
                missing=1
                continue
            fi

            # A fragment that no longer matches a heading is the quieter half
            # of this: the file still resolves, so the link looks fine and
            # lands at the top of the page instead of the section it names.
            case "$link" in
                *"#"*)
                    fragment="${link#*#}"
                    [ -n "${link%%#*}" ] || target="$file"
                    if ! anchors_of "$target" | grep -q -x -F "$fragment"; then
                        echo "broken anchor in $file: $link" >&2
                        missing=1
                    fi
                    ;;
            esac
        done < <(grep -oE '\]\([^)]+\)' "$file" | sed 's/^](//;s/)$//')
    done

    [ "$missing" -eq 0 ]
}

@test "readme_points_at_a_calibration_script_the_user_actually_has" {
    # installer.sh removes its clone once the install succeeds, and the
    # calibration helper is never deployed to the system, so telling people to
    # run it from a relative path sends them to a file that is not there.
    run grep -nE '^\s*(\./)?scripts/audio-calibrate\.sh' README.md docs/troubleshooting.md
    assert_failure

    run grep -F -q 'raw.githubusercontent.com/OpenVoiceOS/ovos-installer/main/scripts/audio-calibrate.sh' docs/troubleshooting.md
    assert_success
}

@test "readme_screenshots_all_exist" {
    # The screenshots are rendered from the TUI by scripts/render_screenshots.py,
    # so a renamed or dropped one shows up as a broken image in the README.
    local image
    local missing=0

    while read -r image; do
        if [ ! -f "$image" ]; then
            echo "missing $image" >&2
            missing=1
        fi
    done < <(grep -oE 'docs/images/[A-Za-z0-9_.-]+\.png' README.md | sort -u)

    [ "$missing" -eq 0 ]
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

@test "setup_forces_telemetry_off_for_existing_instance" {
    local file="setup.sh"

    run grep -q 'if \[ "\$EXISTING_INSTANCE" == "true" \]; then' "$file"
    assert_success

    run grep -q 'export SHARE_TELEMETRY="false"' "$file"
    assert_success

    run grep -q 'export SHARE_USAGE_TELEMETRY="false"' "$file"
    assert_success
}

@test "setup_successful_uninstall_clears_tui_state_directory" {
    # remove_installer_state does it; hardware_detection.bats runs it for real.
    run grep -E -q '^      remove_installer_state$' setup.sh
    assert_success
    run grep -F -q 'local state_directory="${RUN_AS_HOME}/.local/state/ovos"' utils/common.sh
    assert_success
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

@test "telemetry_uses_existing_hardware_field_with_installer_fallback" {
    run grep -q "ovos_installer_hardware" ansible/roles/ovos_telemetry/tasks/main.yml
    assert_success

    run grep -q "hardware_model:" ansible/roles/ovos_telemetry/tasks/main.yml
    assert_failure

    run grep -q "{%- set installer_hw = ovos_installer_hardware | default('n/a', true) | string | trim -%}" ansible/roles/ovos_telemetry/tasks/main.yml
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

@test "setup_exports_collection_paths_for_launchd_module_resolution" {
    run grep -q "ANSIBLE_COLLECTIONS_PATH" setup.sh
    assert_success

    run grep -F -q '${PWD}/.ansible/collections' setup.sh
    assert_success

    run grep -q "/var/root/.ansible/collections" setup.sh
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

@test "ansible_pi4_regex_matches_mark2_model_string" {
    run grep -F -q 'ovos_installer_raspberry_pi_4_regex: "(^|\\s)Raspberry\\s+Pi\\s+4([^0-9]|$)"' ansible/site.yml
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

@test "launchd_uninstall_uses_collection_module" {
    run grep -q "community.general.launchd" ansible/roles/ovos_services/tasks/uninstall-launchd.yml
    assert_success

    run grep -q "/bin/launchctl" ansible/roles/ovos_services/tasks/uninstall-launchd.yml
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

@test "launchd_uninstall_removes_plists_with_privilege_escalation" {
    run bash -c "grep -A4 -F -- \"- name: Remove OVOS launchd plist files\" ansible/roles/ovos_services/tasks/uninstall-launchd.yml | grep -q -- \"become: true\""
    assert_success

    run bash -c "grep -A4 -F -- \"- name: Remove legacy OVOS core launchd plist files\" ansible/roles/ovos_services/tasks/uninstall-launchd.yml | grep -q -- \"become: true\""
    assert_success

    run bash -c "grep -A4 -F -- \"- name: Remove wrapper script\" ansible/roles/ovos_services/tasks/uninstall-launchd.yml | grep -q -- \"become: true\""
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

@test "mycroft_conf_sanitizes_timezone_prefix" {
    run grep -F -q "regex_replace('(?i)^\\\\s*time\\\\s*zone\\\\s*:\\\\s*', '')" ansible/roles/ovos_config/templates/mycroft.conf.j2
    assert_success
}

@test "macos_cpu_detection_queries_leaf7_only_on_intel" {
    run grep -q 'machine_arch="$(uname -m' utils/common.sh
    assert_success

    run grep -q 'if \[ "\$machine_arch" = "x86_64" \] && sysctl -n machdep.cpu.leaf7_features' utils/common.sh
    assert_success
}

@test "macos_ci_runs_where_homebrew_still_builds_packages" {
    # Homebrew has stopped building packages for Intel Macs and rarely builds them
    # for macOS 14 (its Tier 3), and it will not install a formula without one
    # unless told to build it from source. The macOS jobs run on the two newest
    # Apple Silicon runners instead.
    run grep -F -q "macos-scenario-matrix:" .github/workflows/macos_ci.yml
    assert_success

    run grep -F -q "runs-on: \${{ matrix.runner }}" .github/workflows/macos_ci.yml
    assert_success

    run grep -E -- "macos-1[0-4]\b|macos-[0-9]+-intel|-large\b" .github/workflows/macos_ci.yml
    assert_failure

    local runner
    for runner in macos-15 macos-26; do
        run grep -F -q -- "\"runner\":\"${runner}\"" .github/workflows/macos_ci.yml
        assert_success
        run grep -F -q -- "'bats_runners=[\"macos-26\",\"macos-15\"]" .github/workflows/macos_ci.yml
        assert_success
    done
}

@test "workflows_enable_concurrency_cancel_in_progress" {
    run grep -F -q "cancel-in-progress: true" .github/workflows/linting.yml
    assert_success

    run grep -F -q "cancel-in-progress: true" .github/workflows/macos_ci.yml
    assert_success

    run grep -F -q "cancel-in-progress: true" .github/workflows/shell_testing.yml
    assert_success

    run grep -F -q "cancel-in-progress: true" .github/workflows/scenarios-ubuntu2404.yml
    assert_success

    run grep -F -q "cancel-in-progress: true" .github/workflows/scenarios-archlinux.yml
    assert_success
}

@test "archlinux_ci_covers_fann2_build_on_swig_4_5" {
    local workflow=".github/workflows/scenarios-archlinux.yml"
    local runner=".github/scripts/run_virtualenv_role.sh"

    run test -f "$workflow"
    assert_success

    # Ubuntu 24.04 still ships swig 4.2, so only a rolling distribution can
    # catch a regression in the swig2.0 shim fann2 1.0.7 needs.
    run grep -F -q "image: ghcr.io/archlinux/archlinux:base-devel" "$workflow"
    assert_success

    run grep -F -q "OVOS_SWIG_PY2_COMPAT" "$workflow"
    assert_success

    run grep -F -q "from fann2 import libfann" "$workflow"
    assert_success

    run test -x "$runner"
    assert_success

    run grep -F -q -- "--tags ovos_virtualenv" "$runner"
    assert_success

    run grep -F -q "ovos_installer_cleaning=\${cleaning}" "$runner"
    assert_success
}

@test "ci_uses_profile_tasks_callback_and_runtime_thresholds" {
    run grep -F -q "ANSIBLE_CALLBACKS_ENABLED=\"profile_tasks,timer\"" .github/workflows/macos_ci.yml
    assert_success

    run grep -F -q "OVOS_CI_MAX_INSTALL_SECONDS" .github/workflows/macos_ci.yml
    assert_success

    run grep -F -q "ANSIBLE_CALLBACKS_ENABLED=\"profile_tasks,timer\"" .github/workflows/scenarios-ubuntu2404.yml
    assert_success

    run grep -F -q "OVOS_CI_MAX_INSTALL_SECONDS" .github/workflows/scenarios-ubuntu2404.yml
    assert_success
}

@test "ci_restores_python_uv_and_collection_caches" {
    run grep -E -q "uses: actions/cache@[0-9a-f]{40} # v6" .github/workflows/linting.yml
    assert_success

    run grep -F -q "~/.cache/uv" .github/workflows/linting.yml
    assert_success

    run grep -F -q "~/.ansible/collections" .github/workflows/macos_ci.yml
    assert_success

    run grep -F -q "~/.ovos-installer/uv-cache" .github/workflows/scenarios-ubuntu2404.yml
    assert_success
}

function teardown() {
    rm -f "$LOG_FILE"
    unset RUN_AS RUN_AS_UID SUDO_USER SUDO_UID USER_ID SOUND_SERVER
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

@test "scenarios_assert_an_intent_engine_survived_the_install" {
    # padatious reaches the venv only through an ovos-core extra, so it can be
    # dropped without any task failing - the install reports failed=0 and has
    # no intent engine. Structure tests catch a changed gate; only a
    # post-install assertion catches a changed resolution.
    local script=".github/scripts/assert_intent_engine.sh"

    run test -x "$script"
    assert_success

    run grep -q "ovos-padatious" "$script"
    assert_success

    # The fann2 expectation must come from the installed padatious, not from a
    # channel name, or it goes stale the moment stable moves to a 2.x core.
    # Comments may name channels to explain that; the code may not branch on
    # one, so only non-comment lines are checked.
    run bash -c "grep -vE '^[[:space:]]*#' \"$script\" | grep -qE '\\b(stable|testing|alpha)\\b'"
    assert_failure

    # Every workflow that installs into a virtualenv has to run it.
    local workflow
    for workflow in macos_ci scenarios-archlinux scenarios-ubuntu2404; do
        run grep -q "assert_intent_engine.sh" ".github/workflows/${workflow}.yml"
        assert_success
    done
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

@test "installer_satisfies_the_contracts_of_the_repositories_it_clones" {
    # The containers method builds nothing: it clones ovos-docker and hivemind-docker at a
    # pinned ref and runs their compose files. The compose file names, the container names
    # docker_container_exec targets, and the variables the compose reads are therefore an
    # interface, and each has broken an install. The quietest is a variable with an inline
    # default that the installer is nonetheless meant to own - HIVEMIND_SITEID kept working
    # and silently reported the wrong site id - so the contracts mark those `owner: installer`
    # and this refuses to read "has a default" as "nobody needs to set it".
    run python3 scripts/check_contracts.py
    if [ "$status" -ne 0 ]; then
        echo "$output" >&2
        echo "refresh tests/contracts/ or fix env.j2; see scripts/check_contracts.py" >&2
    fi
    assert_success
}

@test "ci_updates_apt_without_the_unused_third_party_repositories" {
    # The runner image ships apt sources for Google Chrome and Microsoft that nothing
    # here installs from. A broken index on either fails apt-get update and kills the
    # job at setup with exit 100, before any test runs - which is what happened on
    # 2026-09-09 when dl.google.com served a Packages.gz that did not match its own
    # Release file, failing every Linux job at once.
    local script=".github/scripts/apt_update.sh"

    run test -x "$script"
    assert_success

    # matched by content, not by file name: the runner image has used both
    # google-chrome.list and the deb822 google-chrome.sources, and deleting a
    # fixed name silently does nothing when the other form is in use
    run grep -q "dl\\\\.google\\\\.com" "$script"
    assert_success

    # Every workflow must go through it rather than calling apt-get update directly.
    run bash -c "command grep -rn 'sudo apt-get update' .github/workflows/ | command grep -v apt_update.sh"
    assert_failure
}

# apt_update_against <how many calls hang> - run apt_update.sh with an apt-get that hangs
# on its first calls and then succeeds, a sudo that runs the command as it is, and no
# third-party sources to remove.
function apt_update_against() {
    command -v timeout >/dev/null 2>&1 || skip "apt_update.sh runs on the Linux runners, with GNU timeout"
    local bin="$BATS_TEST_TMPDIR/bin"
    mkdir -p "$bin" "$BATS_TEST_TMPDIR/sources"
    printf '#!/usr/bin/env bash\nexec "$@"\n' >"$bin/sudo"
    cat >"$bin/apt-get" <<'FAKE'
#!/usr/bin/env bash
calls=$(( $(cat "$BATS_TEST_TMPDIR/calls" 2>/dev/null || echo 0) + 1 ))
echo "$calls" >"$BATS_TEST_TMPDIR/calls"
[ "$calls" -le "$HANG" ] && exec sleep 60
echo "updated"
FAKE
    chmod +x "$bin/sudo" "$bin/apt-get"
    run env PATH="$bin:$PATH" HANG="$1" BATS_TEST_TMPDIR="$BATS_TEST_TMPDIR" \
        APT_SOURCES_DIR="$BATS_TEST_TMPDIR/sources" APT_UPDATE_SECONDS=1 APT_UPDATE_PAUSE=0 \
        .github/scripts/apt_update.sh
}

@test "apt_update_tries_a_stalled_mirror_again_instead_of_waiting_for_it" {
    # A mirror that stopped answering mid-transfer held three jobs over 40 minutes.
    apt_update_against 1
    assert_success
    assert_output --partial "still running after 1s (attempt 1 of 3)"
    assert_output --partial "updated"
}

@test "apt_update_gives_up_on_a_mirror_that_keeps_stalling" {
    apt_update_against 3
    assert_failure
    assert_output --partial "attempt 3 of 3"
    refute_output --partial "updated"
}

@test "workflow_actions_are_pinned_to_an_immutable_commit" {
    # A tag is not immutable: whoever owns the action can move v7 to any commit, and every
    # workflow here would run it on the next push - with the repository checked out and, in
    # some jobs, a token available. The version stays on the line as a comment so the pin is
    # still readable; Renovate updates both together.
    # awk, not grep: the first version of this matched a single space after "uses:" and
    # then filtered lines *containing* 40 hex characters anywhere, so "uses:  x/y@v7" was
    # never extracted and a trailing comment could satisfy the filter. A guard with a hole
    # in it is worse than none, because it reads as proof.
    run awk '
        match($0, /uses:[[:space:]]+[A-Za-z0-9._-]+\/[A-Za-z0-9._\/-]+@[^[:space:]#]+/) {
            ref = substr($0, RSTART, RLENGTH)
            sub(/^uses:[[:space:]]+/, "", ref)
            version = ref
            sub(/^[^@]*@/, "", version)
            if (version !~ /^[0-9a-f]{40}$/) {
                print FILENAME ": " ref
            }
        }
    ' .github/workflows/*.yml

    if [ -n "$output" ]; then
        echo "these actions are pinned to a movable ref:" >&2
        echo "$output" >&2
    fi
    assert_output ""
}

@test "contracts_workflow_installs_its_parser_by_artifact_hash" {
    # The same reasoning as the action pin, one layer down. This job parses files fetched from
    # other repositories, so the parser is part of what the check trusts. A version pin still
    # takes whatever the index serves for that version; --require-hashes makes the pin hold
    # against the artifact, and fails closed when it does not match.
    run grep -F -q -- "--require-hashes -r scripts/contracts-requirements.txt" \
        .github/workflows/contracts.yml
    assert_success

    # every requirement is version-pinned and carries at least one digest of its own, or pip
    # would refuse the file at install time rather than here. Counting digests across the whole
    # file would let one well-hashed requirement vouch for an unhashed one added after it, so
    # each requirement is tracked as its own stanza: a name==version line opens one and the
    # continuation lines that follow belong to it.
    run awk '
        /^[[:space:]]*#/ { next }
        /^[A-Za-z0-9._-]+[[:space:]]*==/ {
            if (name != "" && hashes == 0) { print "no digest for " name }
            name = $0
            sub(/[[:space:]].*$/, "", name)
            pinned++
            hashes = 0
        }
        /--hash=sha256:[0-9a-f]{64}/ { if (name != "") hashes++ }
        END {
            if (name != "" && hashes == 0) { print "no digest for " name }
            if (pinned < 1) { print "no version-pinned requirement found" }
        }
    ' scripts/contracts-requirements.txt
    assert_output ""
}

@test "every_real_install_proves_the_bus_core_and_skills_answer" {
    # The package check beside it proves ovos-padatious is on disk. Only this one proves
    # the deployment answers, and the gap between those is where an install that starts
    # and then talks to nobody used to pass.
    #
    # Enumerating the jobs is the point. The first version of this guard only checked
    # that the file was mentioned somewhere in the workflow, which four of the six jobs
    # that perform a real install silently failed while the guard stayed green.
    for job in linux-installer-scenarios-pr-smoke \
               linux-installer-scenarios-nightly-exhaustive \
               linux-idempotency; do
        run awk -v want="$job" '
            /^  [a-z][a-z0-9_-]*:$/ { j = $1; sub(":", "", j) }
            /assert_intent_roundtrip\.sh/ { if (j == want) { print "found"; exit } }
        ' .github/workflows/scenarios-ubuntu2404.yml
        assert_output "found"
    done

    run awk '
        /^  [a-z][a-z0-9_-]*:$/ { j = $1; sub(":", "", j) }
        /assert_intent_roundtrip\.sh/ { if (j == "macos-scenario-matrix") { print "found"; exit } }
    ' .github/workflows/macos_ci.yml
    assert_output "found"

    # Not gated on a method. The bus is on 127.0.0.1:8181 for both, because ovos-docker
    # publishes the messagebus with network_mode: host - so a guard here would silently
    # return the containers method to having nothing.
    run awk '
        /name: Validate the bus, core and skills/ { found = 1; next }
        found && /^[[:space:]]*if:/ { print "guarded"; exit }
        found && /^[[:space:]]*run:/ { found = 0 }
    ' .github/workflows/scenarios-ubuntu2404.yml
    assert_output ""

    # Two jobs are excluded deliberately, and both would be permanently red if added.
    # linux-negative-scenarios feeds invalid scenarios and asserts the install FAILS, so
    # there is no deployment to answer. linux-satellite-scenario installs the satellite
    # profile, which runs hivemind-docker's satellite compose against a REMOTE hub -
    # hivemind_satellite and hivemind_cli, no ovos-core and no local messagebus.
    # linux-key-role-idempotency is excluded for a different reason: its own
    # "Assert key role idempotency" step cannot run. setup.sh removes the installer
    # venv on every successful run, and that step requires the ansible-playbook inside
    # it, so the job exits 1 before reaching anything placed after it. A check there
    # would never execute while reading as coverage.
    for job in linux-negative-scenarios linux-satellite-scenario \
               linux-key-role-idempotency; do
        run awk -v want="$job" '
            /^  [a-z][a-z0-9_-]*:$/ { j = $1; sub(":", "", j) }
            /assert_intent_roundtrip\.sh/ { if (j == want) { print "wrongly added"; exit } }
        ' .github/workflows/scenarios-ubuntu2404.yml
        assert_output ""
    done

    # Arch is excluded for the same reason: that job runs inside a container with no
    # systemd, so setup.sh starts no service and there is no bus to answer.
    run grep -q "assert_intent_roundtrip" .github/workflows/scenarios-archlinux.yml
    assert_failure
}

@test "the_speak_rung_runs_where_skills_exist_and_names_no_skill" {
    # Every other rung stops at the intent, which core resolves itself through its own
    # stop pipeline - so none of them involves a skill. This is the only assertion that
    # a skill answered, and it can only hold where skills were installed.
    # POSIX character classes, not \s: that is a GNU awk extension and the macOS
    # runners use BSD awk, where the pattern silently matches nothing.
    run awk '
        /name: Validate a skill answers out loud/ { found = 1; next }
        found && /^[[:space:]]*if:/ { print $0; exit }
        found && /^[[:space:]]*run:/ { print "UNGATED"; exit }
    ' .github/workflows/scenarios-ubuntu2404.yml
    assert_output --partial "feature_set.outputs.skills"

    # macOS carries it too, on the one leg that installs skills. The condition is spelled
    # from the matrix there because the scenario file sets skills from a shell variable
    # rather than a step output, so there is nothing to read from steps.
    run awk '
        /name: Validate a skill answers out loud/ { found = 1; next }
        found && /^[[:space:]]*if:/ { print $0; exit }
        found && /^[[:space:]]*run:/ { print "UNGATED"; exit }
    ' .github/workflows/macos_ci.yml
    # The whole condition, values included. "matrix.feature_set" alone also passes for a
    # reversed test, or for a gate on a different feature set entirely.
    assert_output --partial "if: matrix.feature_set == 'all' && matrix.profile == 'ovos'"

    # And that pair really is the leg that installs skills: the scenario step decides
    # skills from the same two values, so asserting the gate without asserting what the
    # gate selects would survive skills moving to another feature set.
    run awk '
        index($0, "matrix.feature_set }}\" = \"all\"") \
            && index($0, "matrix.profile }}\" = \"ovos\"") { found = 1; next }
        found && index($0, "skills=") { print $0; exit }
    ' .github/workflows/macos_ci.yml
    assert_output --partial "skills=true"

    # It must not name the skill that answers, on either platform. Both methods install
    # ovos-skill-fallback-unknown, which answers whatever nobody else claims, so the
    # assertion survives the skill set changing underneath it - naming one would make it
    # break for a reason that has nothing to do with the installer.
    for workflow in .github/workflows/scenarios-ubuntu2404.yml .github/workflows/macos_ci.yml; do
        run grep -A12 "name: Validate a skill answers out loud" "$workflow"
        refute_output --partial "--expect-skill"
        refute_output --partial "--expect-pipeline"

        # The probe must be given longer than its default here. The rung above asks
        # about "stop", which core answers from its own stop pipeline; this one asks
        # about an utterance a skill claims, which means padatious - and padatious
        # trains as the skills load, so the skills service reports ready before the
        # first real match can be served. macOS timed out at the 30s default.
        assert_output --partial "--reply-timeout"
    done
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

@test "an_empty_port_or_site_id_does_not_reach_the_env_file" {
    # default(x) only replaces an UNDEFINED value. The port and site id prompts come
    # pre-filled, but a user who clears one leaves the variable defined and empty, and
    # setup.sh passes it on that way - so the plain form writes VOICE_SAT_PORT= into
    # .env. hivemind-voice-sat reads --port as an integer, so that empty value stopped
    # the satellite container with a click error about an integer
    # (JarbasHiveMind/hivemind-docker#75). default(x, true) is the form that falls back
    # on an empty value too.
    local env_file="ansible/roles/ovos_containers/templates/docker/env.j2"

    run bash -c "grep -E '^VOICE_SAT_PORT=' '$env_file' | grep -q 'default(.*, *true)'"
    assert_success

    run bash -c "grep -E '^HIVEMIND_SITEID=' '$env_file' | grep -q 'default(.*, *true)'"
    assert_success

    # Rendered, because the point is the value that comes out and not the spelling.
    if ! python3 -c 'import jinja2' 2>/dev/null; then
        skip "jinja2 is not available"
    fi
    run python3 -c "
import sys
from jinja2 import Environment
src = open('$env_file', encoding='utf-8').read()
lines = [l for l in src.splitlines() if l.startswith(('VOICE_SAT_PORT=', 'HIVEMIND_SITEID='))]
env = Environment()
env.globals['env'] = lambda v: str(v)
out = []
for l in lines:
    out.append(env.from_string(l).render(ovos_installer_listener_port='',
                                         ovos_installer_site_id='',
                                         ovos_containers_listener_port_default=5678,
                                         ovos_containers_site_id_default='default'))
print(' '.join(out))
"
    assert_success
    assert_output --partial "VOICE_SAT_PORT=5678"
    assert_output --partial "HIVEMIND_SITEID=default"
    refute_output --partial "VOICE_SAT_PORT="$'\n'
}

@test "a_satellite_install_says_what_the_listener_still_has_to_allow" {
    # The grant lives in the listener's database, so a satellite install cannot make it -
    # this machine has neither that database nor the hivemind-core command. What it can
    # do is say so, rather than leave a satellite that authenticates and is then refused
    # on everything it says looking like broken hardware.
    #
    # The note itself is a translated string; every locale rendering it is checked
    # separately. What is checked here is that the installer asks for it, and only when
    # it applies.
    run awk '
        /SHOW_HIVEMIND_SATELLITE_NOTE=""/ { found = 1; next }
        found && /if \[\[/ { print $0; exit }
    ' tui/finish.sh
    assert_output --partial "satellite"

    # Enough of the access key to pick this satellite out of list-clients, and no more:
    # an install log is a thing people paste into bug reports, and the key is a
    # credential. Asserted by rendering rather than by matching an expansion: a pattern
    # that rejects ${SATELLITE_KEY} still passes for the unbraced $SATELLITE_KEY, which
    # leaks the whole key. What matters is the value that comes out, so that is what is
    # checked - and it holds however the assignment is spelled.
    satellite_key_sentinel="0123456789abcdef0123456789abcdef"
    run bash -c "export RUN_AS_HOME=/x METHOD=virtualenv LOCALE=en-us PROFILE=satellite \
        SATELLITE_KEY='${satellite_key_sentinel}' HIVEMIND_HOST=hub.example HIVEMIND_PORT=5678; \
        source tui/finish.sh >/dev/null 2>&1 || true; \
        printf '%s' \"\${HIVEMIND_KEY_PREFIX-UNSET}\""
    assert_success
    assert_output "${satellite_key_sentinel:0:8}"
    refute_output --partial "${satellite_key_sentinel}"

    # A scenario install never reaches the finish screen, and a scenario install is
    # exactly how a fleet of satellites gets built - so the play says it too.
    run grep -q "allow-msg recognizer_loop:utterance" ansible/roles/ovos_finalize/tasks/main.yml
    assert_success
    run grep -q "\[:8\]" ansible/roles/ovos_finalize/tasks/main.yml
    assert_success
    run grep -q "ovos_installer_listener_host" ansible/roles/ovos_finalize/tasks/main.yml
    assert_success

    # An empty port is not an absent one. A user who clears the port prompt leaves the
    # variable defined and empty, which Jinja's default() and the shell's ${VAR-word}
    # both preserve - the note would name an address ending in a bare colon. The forms
    # that fall back on an empty value are default(x, true) and ${VAR:-word}, and the
    # port is the one placeholder that can use the colon form safely because a number
    # can never contain the apostrophe that broke three locales.
    run grep -q "default(5678, true)" ansible/roles/ovos_finalize/tasks/main.yml
    assert_success
    for dir in tui/locales/*/; do
        run bash -c "export HIVEMIND_HOST=hub.example HIVEMIND_PORT= \
            HIVEMIND_KEY_PREFIX=deadbeef SHOW_HIVEMIND_SATELLITE_NOTE=1 \
            CONFIG_FILE=/x OVOS_SERVICE_SCOPE_HINT=; \
            source '${dir}finish.sh'; printf '%s' \"\$CONTENT\""
        assert_success
        assert_output --partial "hub.example:5678"
    done

    # The translated source is what the generator reads; editing the generated locale
    # alone is undone by the next sync.
    run grep -q "hivemind_satellite_note" translations/en-us/strings.json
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

@test "a_hub_grants_satellites_permission_to_send_utterances" {
    local tasks="ansible/roles/ovos_services/tasks/hivemind-permissions.yml"

    # hivemind-core denies a client every message type until one is allowed, and
    # recognizer_loop:utterance stopped being granted by default - so a satellite
    # connects, authenticates, and has everything it says silently refused.
    run grep -q "allow-msg recognizer_loop:utterance" "$tasks"
    assert_success

    # The grant lives in the hub's database and is made per client, so it can only run
    # where hivemind-core and that database exist. A satellite installs
    # hivemind-voice-sat and hivemind-bus-client, not hivemind-core, so gating on the
    # hub profiles is what keeps this from being a task that cannot work.
    run grep -A6 "Include HiveMind permission tasks" ansible/roles/ovos_services/tasks/main.yml
    assert_output --partial "ovos_services_enable_listener_or_server"

    # Idempotent by reading what hivemind-core reports rather than by exit status: it
    # prints "already allowed" and exits 0 when the grant is present, and prints
    # "Invalid Node ID!" and ALSO exits 0 when it cannot resolve the client - which
    # would otherwise be an unnoticed no-op.
    run grep -q "changed_when: \"'Allowed' in" "$tasks"
    assert_success
    run grep -q "'Invalid Node ID' in ovos_services_hivemind_allow.stdout" "$tasks"
    assert_success

    # failed_when REPLACES the return-code check rather than adding to it, so a crashed
    # allow-msg passes for success unless the return code is restated alongside the
    # stdout test. Same reason export-clients must not be failed_when: false - a failure
    # there yields no client ids, the loop does nothing, and the play reports success
    # having granted nothing.
    #
    # Scoped to the task rather than searched file-wide: a file-wide match is satisfied
    # by the right text in the wrong task. Each task is folded onto one line, so the
    # complete failed_when of the task that actually runs allow-msg can be asserted.
    flatten_tasks() {
        awk '
            /^-[[:space:]]/ { if (block != "") print block; block = ""; }
            {
                line = $0
                sub(/^[[:space:]]+/, "", line)
                if (line ~ /^#/) next
                block = block " " line
            }
            END { if (block != "") print block }
        ' "$1"
    }

    run bash -c "$(declare -f flatten_tasks); flatten_tasks '$tasks' | grep -- 'allow-msg'"
    assert_success
    assert_output --partial "failed_when: >- ovos_services_hivemind_allow.rc != 0 or 'Invalid Node ID' in ovos_services_hivemind_allow.stdout"

    # And no task in the file opts out of failing. YAML spells false four ways, and
    # "failed_when: false" only finds one of them.
    run bash -c "$(declare -f flatten_tasks); flatten_tasks '$tasks' \
        | grep -qiE 'failed_when:[[:space:]]*(false|no|off|n)([[:space:]]|\$)'"
    assert_failure

    # Client ids are picked by shape, not by position: hivemind-core logs its database
    # backend to stdout before the CSV, so the header is not the first line and counting
    # from the top hands the literal string "client_id" to allow-msg.
    run grep -q "export-clients" "$tasks"
    assert_success
    run grep -A3 "ovos_services_hivemind_client_ids" ansible/roles/ovos_services/defaults/main.yml
    assert_output --partial "select('match', '^[0-9]+,')"
    refute_output --partial "[1:]"
}

@test "no_ci_job_reports_a_real_install_to_telemetry" {
    # A CI run is not an install. The satellite job copied the shipped example scenario
    # verbatim, and that example has telemetry on because it is written for somebody
    # installing a real satellite - so every pull request and every push posted a genuine
    # install event, several times an hour, indistinguishable in the dashboard from a
    # person actually installing one.
    #
    # Checked by value rather than by counting occurrences: a scenario that names the
    # setting at all must name it false, wherever a workflow writes or edits one.
    for workflow in .github/workflows/scenarios-ubuntu2404.yml \
                    .github/workflows/scenarios-archlinux.yml \
                    .github/workflows/macos_ci.yml; do
        [ -f "$workflow" ] || continue
        run grep -nE '^[[:space:]]*share_(usage_)?telemetry: true' "$workflow"
        assert_output ""
    done

    # Every shipped scenario keeps telemetry on - they are advice to real users, not test
    # fixtures - so any workflow that copies one has to turn it off afterwards. Stated
    # over whichever files are actually copied, so adding a job that reuses a different
    # scenario is covered without anyone remembering this test exists.
    # Scoped to the copying step, not merely to the file: every workflow here already
    # contains "share_telemetry: false" somewhere, in the scenarios it writes inline, so
    # a file-wide grep passes while the copied scenario still reports.
    while read -r workflow; do
        run awk '
            /^[[:space:]]*cp scenarios\/.*\.yml/ { copying = 1; next }
            copying && /share_telemetry: false/   { off = 1 }
            copying && /^[[:space:]]*- name:/     { copying = 0 }
            END { print (off ? "disabled" : "REPORTS") }
        ' "$workflow"
        assert_output "disabled"
    done < <(grep -rlE '^[[:space:]]*cp scenarios/.*\.yml' .github/workflows/ || true)

    # And the substitution has to still match the file it edits: rename the key upstream
    # and the sed silently does nothing, which is how this got missed the first time.
    run grep -qE '^share_telemetry: true$' scenarios/scenario-satellite.yml
    assert_success
    run grep -qE '^share_usage_telemetry: true$' scenarios/scenario-satellite.yml
    assert_success
}

@test "contract_checker_decision_logic_and_reporting_are_tested_offline" {
    # Two suites, both offline, discovered by pattern rather than by name so that adding a
    # third does not silently go unrun - which is what happened to the reporting suite, whose
    # tests existed and were never executed by CI.
    #
    # image_coherence: the check needs a registry, so its decisions are exercised against a
    # throwaway git repository instead - which side of the pin an image sits on, whether the
    # producer's own selector says it would be rebuilt, and that an image behind the pin by a
    # harmless commit stays quiet. That last one is the whole reason the check is not simply
    # "revision >= pinned ref": images are rebuilt when constraints move, with no commit here
    # at all, so being behind is the normal state rather than a defect.
    #
    # check_contracts: what a run REPORTS. An audit found four ways it could establish nothing
    # about any image and still exit 0, all of them ending in a note, and a note cannot fail a
    # job. These drive main() and assert the exit status, because the exit status is the only
    # part of this program the scheduled job can act on. Asserting it here rather than grepping
    # the source for "images checked:" is the point - the string was present the whole time the
    # behaviour was wrong.
    run python3 -m unittest discover -s scripts -p "test_*.py" -q
    assert_success
}

@test "an_alpha_install_gets_the_wake_word_engine_its_default_configuration_names" {
    local core_file="ansible/roles/ovos_virtualenv/templates/virtualenv/core-requirements.txt.j2"
    local satellite_file="ansible/roles/ovos_virtualenv/templates/virtualenv/satellite-requirements.txt.j2"
    local conf_file="ansible/roles/ovos_config/templates/mycroft.conf.j2"

    # ovos-config#336 makes wakeforge the default wake word engine on the alpha channel:
    # "hey_mycroft" becomes the wakehubert_hey_mycroft model and the precise, vosk and
    # pocketsphinx fallback chain leaves the default configuration. Nothing else in these
    # files installs that engine - ovos-dinkum-listener's [extras] carries vosk and
    # precise-onnx and nothing newer - so without this line an alpha install comes up with
    # a listener and no wake word at all.
    #
    # The floor is where the model lives, not cosmetics. Both ends were run against the
    # real index: 0.7.0a1 fetches from TigreGotico/wakehubert-tiny and raises
    # "ValueError: Model not found: wakehubert_hey_mycroft", while 0.8.0a1 is the first
    # release that reads OpenVoiceOS/wakehubert-wakewords, where that model is published,
    # and it loads both default hotwords.
    run grep -F -q 'ovos-ww-plugin-wakeforge>=0.8.0a1' "$core_file"
    assert_success

    run grep -F -q 'ovos-ww-plugin-wakeforge>=0.8.0a1' "$satellite_file"
    assert_success

    # Rendered, because what matters is which channels ask for it. The engine belongs to
    # the alpha default configuration only: stable and testing still default to the precise
    # chain, and the stable channel pins ovos-plugin-manager < 0.10 while this plugin needs
    # >= 2.1.0 - an unconditional line would make every stable install unresolvable
    # ("No solution found", confirmed with uv 0.12.23 against constraints-stable.txt).
    if ! python3 -c 'import jinja2' 2>/dev/null; then
        skip "jinja2 is not available"
    fi
    run python3 -c "
import re
from jinja2 import Environment, FileSystemLoader
env = Environment(loader=FileSystemLoader('ansible/roles/ovos_virtualenv/templates/virtualenv'),
                  trim_blocks=True, lstrip_blocks=True)
env.filters['bool'] = lambda v: str(v).strip().lower() in ('true', 'yes', '1', 'on') if isinstance(v, str) else bool(v)
env.filters['regex_search'] = lambda v, p, *a, **k: (lambda m: m.group(0) if m else None)(re.search(p, str(v)))
common = dict(ansible_facts={'system': 'Linux', 'architecture': 'x86_64'},
              ovos_installer_raspberrypi='', ovos_installer_raspberry_pi_4_regex='Raspberry Pi 4',
              ovos_installer_i2c_devices=[], ovos_installer_cpu_is_capable=True,
              ovos_virtualenv_needs_fann2=False, ovos_installer_locale='en-us',
              ovos_installer_feature_gui=False, ovos_installer_enable_ggwave=False,
              ovos_virtualenv_setuptools_package='setuptools<82')
for template in ('core-requirements.txt.j2', 'satellite-requirements.txt.j2'):
    for channel in ('stable', 'testing', 'alpha'):
        out = env.get_template(template).render(ovos_installer_channel=channel, **common)
        asked = [l for l in out.splitlines() if 'wakeforge' in l and not l.lstrip().startswith('#')]
        expected = 1 if channel == 'alpha' else 0
        assert len(asked) == expected, (template, channel, asked)
        print(f'{template}:{channel}:{len(asked)}')
"
    assert_success
    for template in core satellite; do
        assert_output --partial "${template}-requirements.txt.j2:alpha:1"
        assert_output --partial "${template}-requirements.txt.j2:testing:0"
        assert_output --partial "${template}-requirements.txt.j2:stable:0"
    done
    # Named per template, because one count per channel reads the same whichever
    # template produced it: a satellite install that stopped asking for the engine
    # would still leave an "alpha:1" in the output.
    refute_output --partial ":alpha:0"
    refute_output --partial ":testing:1"
    refute_output --partial ":stable:1"

    # The installer writes its own hey_mycroft hotword on the paths that need one (macOS,
    # and any install with audio tuning), and a hotword that replaces only "module" keeps
    # the rest of the default entry through the configuration merge - including the "model"
    # the default names for ITS engine. precise-onnx reads "model" as a path or a URL, so
    # an alpha default of "wakehubert_hey_mycroft" reaches it as a filename, raises
    # "ValueError: Model not found" and the install has no wake word. Naming the model
    # precise-onnx would download anyway keeps that out, on every channel.
    run bash -c "grep -A14 -F '\"module\": \"ovos-ww-plugin-precise-onnx\",' '$conf_file' | grep -q '\"model\": \"https://'"
    assert_success
}

@test "local_speech_is_wired_from_requirements_to_telemetry" {
    # The plugins are only installed when local speech was chosen, and onnx-asr
    # needs its hub extra: without huggingface_hub it cannot fetch a model at all.
    local requirements
    for requirements in core-requirements satellite-requirements; do
        local file="ansible/roles/ovos_virtualenv/templates/virtualenv/${requirements}.txt.j2"
        run bash -c "awk \"/ovos_installer_speech_engine/,/endif/\" '$file'"
        assert_output --partial "ovos-stt-plugin-onnx-asr"
        assert_output --partial "onnx-asr[cpu,hub]"
        assert_output --partial "phoonnx"
    done

    # The models come from the ovos-config installed in the virtualenv, so the
    # speech configuration runs after the install and only for local speech.
    local venv_tasks="ansible/roles/ovos_virtualenv/tasks/venv.yml"
    run grep -q "tasks_from: speech.yml" "$venv_tasks"
    assert_success
    run bash -c "awk '/Configure local speech/,0' '$venv_tasks' | grep -q \"ovos_installer_speech_engine | default('public')) == 'local'\""
    assert_success

    # Only what speech_setup.py proved works here is written - it also downloads the
    # models, within a memory budget - and the public STT server stays as the fallback.
    local speech_tasks="ansible/roles/ovos_config/tasks/speech.yml"
    run grep -q "speech_setup.py" "$speech_tasks"
    assert_success
    run grep -q "ovos_config_speech_stt_memory_budget_mb" "$speech_tasks"
    assert_success
    run grep -q "'fallback_module': ovos_config_speech_stt_fallback" "$speech_tasks"
    assert_success
    run grep -q "^ovos_config_speech_stt_fallback: ovos-stt-plugin-server$" ansible/roles/ovos_config/defaults/main.yml
    assert_success

    # A re-run keeps the sections the last run wrote instead of dropping them.
    run grep -q "ovos_config_speech_current" ansible/roles/ovos_config/templates/mycroft.conf.j2
    assert_success

    # Running services only reload a mycroft.conf rewritten in place, and the speech
    # write replaces it, so a run that changes it restarts the systemd units too.
    run bash -c "grep -A8 'ovos_installer_systemd_state:' ansible/roles/ovos_services/tasks/systemd.yml | grep -q 'ovos_config_speech_configuration.changed'"
    assert_success
    run grep -q "register: ovos_config_speech_configuration" "$speech_tasks"
    assert_success

    # Telemetry reports where speech ended up, and uninstall removes the models.
    local telemetry="ansible/roles/ovos_telemetry/tasks/main.yml"
    run grep -q 'stt_engine: "{{ ovos_telemetry_stt_engine }}"' "$telemetry"
    assert_success
    run grep -q 'tts_engine: "{{ ovos_telemetry_tts_engine }}"' "$telemetry"
    assert_success
    run grep -q "local_speech_capable:" "$telemetry"
    assert_success
    run grep -q "/.local/share/ovos_stt_plugin_onnxasr" ansible/roles/ovos_services/defaults/main.yml
    assert_success
}

@test "local_speech_is_exercised_by_scenarios" {
    # The example scenario asks for local speech where it is available.
    local scenario="scenarios/scenario-local-speech.yml"
    run grep -qE '^speech_engine: local$' "$scenario"
    assert_success
    run grep -qE '^channel: alpha$' "$scenario"
    assert_success
    run grep -qE '^method: virtualenv$' "$scenario"
    assert_success

    # The nightly matrix installs it through a scenario file, then checks that the
    # device speaks and hears without the public servers. That the uninstall takes
    # the models away, their directories or their volumes, is proven by the machine
    # comparison after every uninstall
    # (every_ci_job_that_uninstalls_proves_the_machine_was_given_back).
    local workflow=".github/workflows/scenarios-ubuntu2404.yml"
    run grep -qF 'speech_engine: ${{ matrix.speech_engine }}' "$workflow"
    assert_success
    run grep -qF '.github/scripts/assert_local_speech.sh' "$workflow"
    assert_success
    [ -x .github/scripts/assert_local_speech.sh ]

    # Containers too: the voice speaks in ovos_audio and the listener hears it in
    # ovos_listener.
    run grep -qF '.github/scripts/assert_local_speech.sh --containers' "$workflow"
    assert_success

    # The running services are asked too, not only the file: a mycroft.conf that
    # names the local plugins passes every check on the file while services that
    # never reloaded it stay on the public servers.
    [ -x .github/scripts/assert_local_speech_bus.py ]
    run grep -qF 'assert_local_speech_bus.py' .github/scripts/assert_local_speech.sh
    assert_success
}

@test "local_speech_reaches_containers_only_when_ovos_docker_can_run_it" {
    local composer="ansible/roles/ovos_containers/tasks/composer.yml"

    # The compose of the pinned release must give the listener room for the model and a
    # volume to keep it in, and the pulled images must carry both plugins; short of
    # either, containers stay public instead of OOM-killing or crash-looping the listener.
    run grep -F -q "'LISTENER_MEMORY_LIMIT' in _compose and 'ovos_stt_models' in _compose" "$composer"
    assert_success
    run grep -F -q "'ovos-stt-plugin-onnx-asr' in find_stt_plugins()" "$composer"
    assert_success
    run grep -F -q "'ovos-tts-plugin-phoonnx' in find_tts_plugins()" "$composer"
    assert_success

    # Local speech is configured through the same tasks as the virtualenv, run in the
    # cli, listener and audio containers.
    run bash -c "awk '/- name: Configure local speech/,/- name: Compute optional skills flags/' '$composer' | grep -q 'ovos_config_speech_containers:'"
    assert_success
    run grep -q "^ovos_containers_container_ovos_listener: ovos_listener$" ansible/roles/ovos_containers/defaults/main.yml
    assert_success
    run grep -q "^ovos_containers_container_ovos_audio: ovos_audio$" ansible/roles/ovos_containers/defaults/main.yml
    assert_success

    # The listener and audio service are up before local speech replaces
    # mycroft.conf, and they do not see a replaced file: they are restarted when it
    # changed, or they would stay on the public servers until the next boot.
    run bash -c "awk '/- name: Restart the listener and audio services on their local speech/,/- name: Compute optional skills flags/' '$composer' | grep -q 'state: restarted'"
    assert_success
    run bash -c "awk '/- name: Restart the listener and audio services on their local speech/,/- name: Compute optional skills flags/' '$composer' | grep -q 'ovos_config_speech_configuration is changed'"
    assert_success

    # The raised limits only go into .env when local speech was asked for.
    local env_template="ansible/roles/ovos_containers/templates/docker/env.j2"
    run bash -c "grep -B1 '^LISTENER_MEMORY_LIMIT=' '$env_template' | grep -q \"ovos_installer_speech_engine | default('public')) == 'local'\""
    assert_success
    run bash -c "grep -B1 '^AUDIO_MEMORY_LIMIT=' '$env_template' | grep -q \"ovos_installer_speech_engine | default('public')) == 'local'\""
    assert_success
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

@test "community_general_is_held_at_12_until_ansible_is_upgraded" {
    # Newer majors need ansible-core 2.19, and Pythons below 3.12 get an older one (see
    # ansible_core_version_for). Ansible only warns about that, so nothing else would fail.
    local version
    version="$(awk '/name: community.general/ { getline; print $2; exit }' ansible/requirements.yml)"
    [[ "$version" == 12.* ]]

    run python3 -c '
import json
rules = json.load(open("renovate.json")).get("packageRules", [])
assert any(r.get("matchPackageNames") == ["community.general"] and r.get("allowedVersions") == "<13" for r in rules)
'
    assert_success
}

@test "telemetry_verifies_the_server_certificate" {
    run grep -x "ovos_telemetry_validate_certs: true" ansible/roles/ovos_telemetry/defaults/main.yml
    assert_success
}

@test "mycroft_conf_gives_runtime_skill_installs_the_channel_constraints" {
    local conf_file="ansible/roles/ovos_config/templates/mycroft.conf.j2"

    run grep -F '"constraints": "{{ ovos_config_skills_constraints_url }}"' "$conf_file"
    assert_success

    run grep -F '"allow_alphas": {{ (ovos_installer_channel == '"'"'alpha'"'"') | lower }}' "$conf_file"
    assert_success
}

@test "runtime_skill_constraints_address_renders_the_channel" {
    if ! command -v ansible-playbook >/dev/null 2>&1; then
        skip "ansible-playbook is not available"
    fi
    # Without the virtualenv role's address, as in a run that does not load it.
    local play base
    base="https://raw.githubusercontent.com/OpenVoiceOS/ovos-releases/refs/heads/main"
    play="$(mktemp "${BATS_TEST_TMPDIR:-/tmp}/render.XXXXXX.yml")"
    cat >"$play" <<YAML
- hosts: localhost
  gather_facts: false
  vars_files:
    - $PWD/ansible/roles/ovos_config/defaults/main.yml
  tasks:
    - ansible.builtin.debug:
        msg: "address={{ ovos_config_skills_constraints_url }}"
YAML

    run ansible-playbook -i localhost, -c local "$play" -e ovos_installer_channel=testing
    assert_success
    assert_output --partial "address=${base}/constraints-testing.txt"

    run ansible-playbook -i localhost, -c local "$play" -e ovos_installer_channel=stable \
        -e ovos_virtualenv_constraints_url=https://example.org/pins.txt
    assert_success
    assert_output --partial "address=https://example.org/pins.txt"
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

@test "ci_replays_the_ansible_core_the_installer_ships" {
    local workflow
    for workflow in scenarios-archlinux scenarios-ubuntu2404; do
        run grep -F -q 'ansible_core_version_for "$1"' ".github/workflows/${workflow}.yml"
        assert_success
        run grep -E 'ansible(-core)?==[0-9]' ".github/workflows/${workflow}.yml"
        assert_failure
    done

    local docker requests
    docker="$(awk -F'"' '/^[[:space:]]*local docker_version="/ { print $2; exit }' utils/common.sh)"
    requests="$(awk -F'"' '/^[[:space:]]*local requests_version="/ { print $2; exit }' utils/common.sh)"
    run grep -F -q "\"docker==${docker}\" \"requests==${requests}\"" .github/workflows/scenarios-ubuntu2404.yml
    assert_success
}

@test "renovate_reads_every_pin_the_installer_and_its_ci_make" {
    run python3 - <<'PY'
import json, pathlib, re
config = json.load(open("renovate.json"))
found = {}
for manager in config["customManagers"]:
    files = [p for p in [pathlib.Path("utils/common.sh"), *pathlib.Path(".github/workflows").glob("*.yml")]
             if any(re.search(pattern.strip("/"), p.as_posix()) for pattern in manager["managerFilePatterns"])]
    for path in files:
        for expression in manager["matchStrings"]:
            for match in re.finditer(expression.replace("(?<", "(?P<"), path.read_text()):
                name = manager.get("depNameTemplate") or match["depName"]
                found.setdefault(path.name, set()).add(name)
for name in sorted(found):
    print(name, " ".join(sorted(found[name])))
PY
    assert_success
    assert_line "common.sh ansible-core docker requests"
    assert_line "scenarios-ubuntu2404.yml docker requests"

    # Minor updates of ansible-core are off, and Renovate proposes only the newest
    # release of a major unless patches are looked up on their own.
    run python3 -c 'import json
rules = json.load(open("renovate.json"))["packageRules"]
print(any(r.get("separateMinorPatch") and r.get("matchPackageNames") == ["ansible-core"]
          and "matchUpdateTypes" not in r for r in rules))'
    assert_output "True"
}

@test "pipelining_applies_to_the_local_connection_the_playbook_uses" {
    run awk '/^\[/ { section = $0 } /^pipelining *= *True/ { print section }' ansible.cfg
    assert_output "[connection]"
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

@test "bats_files_share_no_fixed_paths_so_they_can_run_in_parallel" {
    # CI runs the test files side by side. A fixed path in /tmp that two of them
    # write, or a tracked file one removes and restores, makes them fail at random.
    run grep -nE '^[[:space:]]*(export )?[A-Z_]+(FILE|PATH|HOME|RELEASE)="?/tmp/[A-Za-z0-9._-]+"?$' tests/bats/*.bats
    assert_failure

    run grep -nE '^[[:space:]]*rm .*utils/detect_(sound|display)\.py' tests/bats/*.bats
    assert_failure

    # BATS_TMPDIR is /tmp itself, shared by every file; BATS_TEST_TMPDIR is not.
    run bash -c "grep -nE '\\$\\{?BATS_TMPDIR' tests/bats/*.bats | grep -v mktemp"
    assert_output ""

    # A locale added to the checkout is seen by the tests that walk tui/locales.
    run awk '/^@test/ { scratch = 0 } /scratch_checkout/ { scratch = 1 }
             /mkdir -p "\$SCRATCH_LOCALE_DIR"/ && !scratch { print FNR }' tests/bats/tui_lists.bats
    assert_output ""

    run grep -F -q -- "--no-parallelize-within-files" .github/workflows/shell_testing.yml
    assert_success
    run grep -F -q -- "--no-parallelize-within-files" .github/workflows/macos_ci.yml
    assert_success
}

@test "closing_a_pull_request_cancels_the_runs_of_every_pull_request_workflow" {
    local workflow name
    for workflow in .github/workflows/*.yml; do
        grep -q '^  pull_request:' "$workflow" || continue
        [ "$workflow" = ".github/workflows/cancel_on_close.yml" ] && continue
        name="$(sed -n 's/^name: //p' "$workflow")"
        run grep -F -x -- "          - ${name}" .github/workflows/cancel_on_close.yml
        assert_success
        run grep -F -q 'group: ${{ github.workflow }}-${{ github.event.pull_request.number || github.ref }}' "$workflow"
        assert_success
    done
}

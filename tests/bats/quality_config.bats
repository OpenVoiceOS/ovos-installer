#!/usr/bin/env bats

load quality_helper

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

@test "ovos_config_defaults_guard_ansible_facts_system_references" {
    local file="ansible/roles/ovos_config/defaults/main.yml"

    run grep -F -q "(ansible_facts.system | default('')) == 'Linux'" "$file"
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

@test "mycroft_conf_sanitizes_timezone_prefix" {
    run grep -F -q "regex_replace('(?i)^\\\\s*time\\\\s*zone\\\\s*:\\\\s*', '')" ansible/roles/ovos_config/templates/mycroft.conf.j2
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

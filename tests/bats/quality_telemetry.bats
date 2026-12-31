#!/usr/bin/env bats

load quality_helper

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

@test "setup_forces_telemetry_off_for_existing_instance" {
    local file="setup.sh"

    run grep -q 'if \[ "\$EXISTING_INSTANCE" == "true" \]; then' "$file"
    assert_success

    run grep -q 'export SHARE_TELEMETRY="false"' "$file"
    assert_success

    run grep -q 'export SHARE_USAGE_TELEMETRY="false"' "$file"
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

@test "telemetry_verifies_the_server_certificate" {
    run grep -x "ovos_telemetry_validate_certs: true" ansible/roles/ovos_telemetry/defaults/main.yml
    assert_success
}

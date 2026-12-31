#!/usr/bin/env bats

load quality_helper

@test "macos_includes_precise_onnx_in_virtualenv_requirements" {
    run grep -q "ovos-ww-plugin-precise-onnx" ansible/roles/ovos_virtualenv/templates/virtualenv/core-requirements.txt.j2
    assert_success

    run grep -q "ovos-ww-plugin-precise-onnx" ansible/roles/ovos_virtualenv/templates/virtualenv/satellite-requirements.txt.j2
    assert_success
}

@test "macos_never_requests_precise_lite_plugin" {
    run grep -R -n "ovos-ww-plugin-precise-lite" ansible/roles/ovos_virtualenv/templates/virtualenv
    assert_failure

    run grep -q "ovos-dinkum-listener\\[{{ 'extras' if ansible_facts.system == 'Darwin' else 'extras,linux' }}\\]" ansible/roles/ovos_virtualenv/templates/virtualenv/core-requirements.txt.j2
    assert_success

    run grep -q "ovos-dinkum-listener\\[{{ 'extras' if ansible_facts.system == 'Darwin' else 'extras,linux' }}\\]" ansible/roles/ovos_virtualenv/templates/virtualenv/satellite-requirements.txt.j2
    assert_success
}

@test "ggwave_is_disabled_by_default" {
    local defaults_file="ansible/roles/ovos_installer/defaults/main.yml"

    run grep -q "^ovos_installer_enable_ggwave: false$" "$defaults_file"
    assert_success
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

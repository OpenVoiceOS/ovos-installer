#!/usr/bin/env bats
#
# The installer offers a few wake words (#724). Hey Mycroft stays the default and
# leaves the configuration as it was.

function setup() {
    load "$HOME/shell-testing/test_helper/bats-support/load"
    load "$HOME/shell-testing/test_helper/bats-assert/load"
    T="$BATS_TEST_TMPDIR"
}

# render <wake word, or empty> <tuned: true|false> [profile] - print the listener settings.
function render() {
    command -v ansible-playbook >/dev/null 2>&1 || skip "ansible-playbook is not available"
    cat >"$T/play.yml" <<YAML
- hosts: localhost
  gather_facts: true
  vars_files:
    - $PWD/ansible/roles/ovos_config/defaults/main.yml
  tasks:
    - ansible.builtin.template:
        src: $PWD/ansible/roles/ovos_config/templates/mycroft.conf.j2
        dest: $T/mycroft.conf
        mode: "0600"
YAML
    run ansible-playbook -i localhost, -c local "$T/play.yml" \
        -e ovos_installer_method=virtualenv -e "ovos_installer_profile=${3:-ovos}" \
        -e ovos_installer_channel=testing -e ovos_installer_locale=en-us \
        -e "ovos_installer_tuning=$2" -e ovos_installer_feature_gui=false \
        -e ovos_installer_usage_telemetry=false -e "ovos_installer_wake_word=$1" \
        -e ovos_installer_raspberry_pi_4_regex="'Raspberry Pi 4'" \
        -e '{"ovos_config_existing_logs": {}, "ovos_config_existing_logging": {}, "ovos_config_state_tmpfs_enabled": false}' \
        -e '{"ovos_installer_system_unit": "metric", "ovos_installer_temperature_unit": "celsius", "ovos_installer_precipitation_unit": "mm", "ovos_installer_windspeed_unit": "kmh", "ovos_installer_time_format": "full", "ovos_installer_spoken_time_format": "full", "ovos_installer_date_format": "DMY", "ovos_installer_messagebus_host": "127.0.0.1"}'
    assert_success
    run python3 - "$T/mycroft.conf" <<'PY'
import json, sys
conf = json.load(open(sys.argv[1]))
listener = conf.get("listener", {})
word = listener.get("wake_word")
hotwords = conf.get("hotwords", {})
hotword = hotwords.get(word, {})
print(f"word={word} hotwords={sorted(hotwords)} multiplier={'multiplier' in listener}")
print(f"model={hotword.get('model', '').rsplit('/', 1)[-1]} active={hotword.get('active')} listen={hotword.get('listen')}")
PY
    assert_success
}

@test "wake_word_default_leaves_an_untuned_install_as_it_was" {
    render "" false
    assert_output --partial "word=None hotwords=[] multiplier=False"
    render hey_mycroft false
    assert_output --partial "word=None hotwords=[] multiplier=False"
}

@test "wake_word_choice_is_written_without_the_tuning_settings" {
    render hey_scout false
    assert_output --partial "word=hey_scout hotwords=['hey_scout'] multiplier=False"
    assert_output --partial "model=hey_scout.onnx active=True listen=True"
}

@test "wake_word_tuned_install_keeps_its_settings_with_either_word" {
    render "" true
    assert_output --partial "word=hey_mycroft hotwords=['hey_mycroft'] multiplier=True"
    assert_output --partial "model=hey_mycroft.onnx"
    render sheila true
    assert_output --partial "word=sheila hotwords=['sheila'] multiplier=True"
    assert_output --partial "model=sheila.onnx"
}

@test "wake_word_is_not_written_for_a_server" {
    render hey_kit false server
    assert_output --partial "word=None hotwords=[]"
}

@test "wake_word_from_a_scenario_is_accepted_or_refused_by_name" {
    run bash -c 'source utils/constants.sh; source utils/common.sh
        for word in hey_mycroft hey_scout hey_kit sheila computer "hey_kit sheila" ""; do
            is_supported_wake_word "$word" && echo yes || echo no
        done'
    assert_success
    assert_output "$(printf 'yes\nyes\nyes\nyes\nno\nno\nno')"
    run grep -F -q 'scenario_reject "wake_word"' utils/scenario.sh
    assert_success
}

@test "wake_word_from_the_environment_falls_back_to_hey_mycroft" {
    run bash -c 'source utils/constants.sh; source utils/common.sh; LOG_FILE=/dev/null
        WAKE_WORD=hey_kit; normalize_wake_word; echo "$WAKE_WORD"
        unset WAKE_WORD; normalize_wake_word; echo "$WAKE_WORD"
        WAKE_WORD="hey_kit sheila"; normalize_wake_word; echo "$WAKE_WORD"'
    assert_success
    assert_line --index 0 "hey_kit"
    assert_line --index 1 "hey_mycroft"
    assert_line --index 3 "hey_mycroft"
}

@test "wake_word_is_the_same_list_everywhere_it_is_written" {
    run bash -c 'source utils/constants.sh; printf "%s" "${SUPPORTED_WAKE_WORDS[*]}"'
    local words="$output"
    run grep -F -q "for wake_word in $words; do" tui/wake_word.sh
    assert_success
    run grep -F -q "    ${words// /|})" tui/wake_word.sh
    assert_success
}

@test "wake_word_screen_exists_in_every_language" {
    local locale
    for locale in tui/locales/*/; do
        run bash -euc 'source "$1wake_word.sh"; test -n "$TITLE"; test -n "$CONTENT"' _ "$locale"
        assert_success
    done
}

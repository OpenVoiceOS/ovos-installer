#!/usr/bin/env bats
#
# ansible-core 2.19 and later refuse a condition that is not true or false, and
# keep a lookup that found nothing as None. Raspberry Pi tasks never run in CI,
# so their conditions are checked here.

function setup() {
    load "$HOME/shell-testing/test_helper/bats-support/load"
    load "$HOME/shell-testing/test_helper/bats-assert/load"
    T="$BATS_TEST_TMPDIR"
}

@test "no_condition_ends_in_a_regex_lookup" {
    run python3 - <<'PY'
import pathlib, re, sys, yaml

class Loader(yaml.SafeLoader):
    pass

Loader.add_multi_constructor("!", lambda loader, suffix, node: None)

def conditions(data):
    if isinstance(data, dict):
        for key, value in data.items():
            if key in ("when", "that", "until", "failed_when", "changed_when"):
                for item in value if isinstance(value, list) else [value]:
                    if isinstance(item, str):
                        yield item
            yield from conditions(value)
    elif isinstance(data, list):
        for item in data:
            yield from conditions(item)

bare = re.compile(r"\|\s*regex_(search|match|findall)\s*\([^|]*\)[\s)]*$")
found = [f"{path}: {text}" for path in pathlib.Path("ansible").rglob("*.yml")
         for text in conditions(yaml.load(path.read_text(), Loader))
         if bare.search(text) and not text.startswith("not ")]
sys.exit("\n".join(found) if found else 0)
PY
    assert_success
}

# play <model> - evaluate the Pi 4 conditions, as the files write them.
function play() {
    command -v ansible-playbook >/dev/null 2>&1 || skip "ansible-playbook is not available"
    python3 - "$T/play.yml" <<'PY'
import sys
marker = "is search(ovos_installer_raspberry_pi_4_regex)"
files = ("ansible/site.yml", "ansible/roles/ovos_hardware_mark2/tasks/touchscreen.yml",
         "ansible/roles/ovos_virtualenv/tasks/gui.yml", "ansible/roles/ovos_virtualenv/tasks/uninstall.yml")
play = ["- hosts: localhost", "  gather_facts: false",
        "  vars:", "    ovos_installer_raspberry_pi_4_regex: 'Raspberry Pi 4'", "  tasks:"]
for path in files:
    lines = [line.strip()[2:] for line in open(path) if marker in line]
    assert len(lines) == 1, (path, lines)
    play += ["    - ansible.builtin.debug:", f"        msg: \"PI4HIT {path}\"", "      when:", f"        - {lines[0]}"]
open(sys.argv[1], "w").write("\n".join(play) + "\n")
PY
    run ansible-playbook -i localhost, -c local "$T/play.yml" -e "{\"ovos_installer_raspberrypi\": \"$1\"}"
}

@test "pi4_conditions_hold_on_a_pi4_and_not_elsewhere" {
    play "Raspberry Pi 4 Model B Rev 1.5"
    assert_success
    assert_equal "$(grep -c 'PI4HIT ' <<<"$output")" 4
    play "N/A"
    assert_success
    refute_output --partial 'PI4HIT '
}

# evaluate <file> <variable> <name> <value> - the file's own expression for <variable>.
function evaluate() {
    command -v ansible-playbook >/dev/null 2>&1 || skip "ansible-playbook is not available"
    python3 - "$1" "$2" "$T/play.yml" <<'PY'
import sys, yaml
def walk(data):
    if isinstance(data, dict):
        if sys.argv[2] in data:
            yield data[sys.argv[2]]
        for value in data.values():
            yield from walk(value)
    elif isinstance(data, list):
        for item in data:
            yield from walk(item)
expression, = walk(yaml.safe_load(open(sys.argv[1])))
yaml.safe_dump([{"hosts": "localhost", "gather_facts": False, "tasks": [
    {"ansible.builtin.set_fact": {"result": expression}},
    {"ansible.builtin.debug": {"msg": "got=[{{ result }}] length={{ result | string | length }}"}},
    {"ansible.builtin.debug": {"msg": "LENGTH-WAS-MEASURED"}, "when": "result | length > 0"},
]}], open(sys.argv[3], "w"))
PY
    run ansible-playbook -i localhost, -c local "$T/play.yml" -e "{\"$3\": $4}"
}

@test "mark2_firmware_reboot_lookup_that_finds_nothing_is_still_text" {
    local file="ansible/roles/ovos_hardware_mark2/tasks/firmware.yml"
    evaluate "$file" ovos_hardware_mark2_eeprom_reboot ovos_hardware_mark2_eeprom_status '{"stdout": "up to date"}'
    assert_success
    assert_output --partial "got=[] length=0"
    evaluate "$file" ovos_hardware_mark2_eeprom_reboot ovos_hardware_mark2_eeprom_status '{"stdout": "please reboot"}'
    assert_success
    assert_output --partial 'LENGTH-WAS-MEASURED'
}

@test "only_a_bluetooth_source_counts_as_bluetooth" {
    command -v ansible-playbook >/dev/null 2>&1 || skip "ansible-playbook is not available"
    local file="ansible/roles/ovos_audio_tuning/tasks/main.yml" source expected
    local expression
    expression="$(grep -F "regex_search('^bluez_input')" "$file" | sed 's/^ *//')"
    printf -- '- hosts: localhost\n  gather_facts: false\n  tasks:\n    - ansible.builtin.debug:\n        msg: >-\n          bluetooth=%s\n' "$expression" >"$T/play.yml"
    for source in "alsa_input.usb-mic:False" "bluez_input.AA_BB:True"; do
        expected="${source##*:}"
        run ansible-playbook -i localhost, -c local "$T/play.yml" \
            -e "ovos_audio_tuning_pipewire_default_source=${source%:*}"
        assert_success
        assert_output --partial "bluetooth=$expected"
    done
}

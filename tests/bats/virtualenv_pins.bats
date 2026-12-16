#!/usr/bin/env bats
#
# hivemind-bus-client 0.4.4 asks for bitstring>=4.1.1 and imports BitStream, which
# bitstring 5.0.0 removed: every fresh hivemind install failed with
# "ImportError: cannot import name 'BitStream' from 'bitstring'". The installer pins
# bitstring<5 in the constraints file it hands to pip. These run the real task file.

function setup() {
    load "$HOME/shell-testing/test_helper/bats-support/load"
    load "$HOME/shell-testing/test_helper/bats-assert/load"

    if ! command -v ansible-playbook >/dev/null 2>&1; then
        skip "ansible-playbook is not available"
    fi

    WORK="$(mktemp -d)"
    export WORK
    cat >"$WORK/pins.yml" <<'YAML'
- hosts: localhost
  gather_facts: false
  vars_files:
    - "{{ repo }}/ansible/roles/ovos_virtualenv/defaults/main.yml"
  tasks:
    - name: Run the pins
      ansible.builtin.include_role:
        name: ovos_virtualenv
        tasks_from: constraints-pins.yml
YAML
}

function teardown() {
    rm -rf "$WORK"
}

function run_pins() {
    run ansible-playbook -i localhost, -c local "$WORK/pins.yml" -e "{
        \"repo\": \"$PWD\",
        \"ansible_become\": false,
        \"ovos_installer_channel\": \"testing\",
        \"ovos_virtualenv_constraints_path\": \"$WORK/constraints.txt\"
        ${1:+, $1}
    }"
}

@test "virtualenv pins: bitstring is held below 5 in the constraints pip is given" {
    printf 'hivemind-bus-client>=0.4.4,<1.0.0\nhivemind-core>=4.0.0,<5.0.0\n' >"$WORK/constraints.txt"
    run_pins
    assert_success

    run grep -x "bitstring<5" "$WORK/constraints.txt"
    assert_success
    run grep -c "hivemind-core>=4.0.0,<5.0.0" "$WORK/constraints.txt"
    assert_output "1"
}

@test "virtualenv pins: a second run, and a refreshed download, end with one block" {
    printf 'hivemind-bus-client>=0.4.4,<1.0.0\n' >"$WORK/constraints.txt"
    run_pins
    assert_success
    run_pins
    assert_success
    assert_output --regexp "changed=0"

    printf 'hivemind-bus-client>=0.4.4,<1.0.0\n' >"$WORK/constraints.txt"
    run_pins
    assert_success
    run grep -c "^bitstring<5$" "$WORK/constraints.txt"
    assert_output "1"
}

@test "virtualenv pins: a missing constraints file is not created by the pins" {
    run_pins
    assert_success
    [ ! -e "$WORK/constraints.txt" ]
}

@test "virtualenv pins: no extra pins means the file is left alone" {
    printf 'hivemind-bus-client>=0.4.4,<1.0.0\n' >"$WORK/constraints.txt"
    run_pins '"ovos_virtualenv_extra_constraints": []'
    assert_success
    run cat "$WORK/constraints.txt"
    assert_output "hivemind-bus-client>=0.4.4,<1.0.0"
}

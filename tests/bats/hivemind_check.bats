#!/usr/bin/env bats
#
# The satellite tries to sign in to its HiveMind listener, and says how it went.
# The client is a stand-in that behaves as hivemind-bus-client 0.4.4 does: it
# answers at once when it is accepted, and never returns when it is not.

function setup() {
    load "$HOME/shell-testing/test_helper/bats-support/load"
    load "$HOME/shell-testing/test_helper/bats-assert/load"
    T="$BATS_TEST_TMPDIR"
}

# play <client behaviour> - run the playbook's own two tasks against the stand-in.
function play() {
    command -v ansible-playbook >/dev/null 2>&1 || skip "ansible-playbook is not available"
    mkdir -p "$T/venv/bin"
    ln -sf "$(command -v python3)" "$T/venv/bin/python"
    printf '#!/bin/sh\necho "$@" >"%s/asked"\n%s\n' "$T" "$1" >"$T/venv/bin/hivemind-client"
    chmod +x "$T/venv/bin/hivemind-client"
    python3 - ansible/roles/ovos_virtualenv/tasks/venv.yml "$T/tasks.yml" <<'PY'
import sys, yaml
keep = ("Check that the HiveMind listener accepts this satellite",
        "Record whether the HiveMind listener accepted this satellite")
tasks = [t for t in yaml.safe_load(open(sys.argv[1])) if t.get("name") in keep]
assert len(tasks) == 2, tasks
for task in tasks:
    task.pop("become", None)
    task.pop("become_user", None)
yaml.safe_dump(tasks, open(sys.argv[2], "w"), sort_keys=False)
PY
    cat >"$T/play.yml" <<YAML
- hosts: localhost
  gather_facts: false
  vars:
    ovos_installer_profile: satellite
    ovos_installer_user: tester
    ovos_virtualenv_path: $T/venv
    ovos_installer_hivemind_check_seconds: 3
  tasks:
    - ansible.builtin.import_tasks: $T/tasks.yml
    - ansible.builtin.debug:
        msg: "signed_in={{ ovos_installer_hivemind_signed_in | bool }}"
YAML
    run ansible-playbook -i localhost, -c local "$T/play.yml"
}

@test "hivemind_check_reports_a_listener_that_accepts_the_satellite" {
    play 'echo "== Identity successfully connected to HiveMind!"'
    assert_success
    assert_output --partial "signed_in=True"
    assert_equal "$(<"$T/asked")" "test-identity"
}

@test "hivemind_check_gives_up_on_a_client_that_never_returns_and_stops_it" {
    # The stand-in waits in Python: the task's PATH holds the venv only, so there
    # is no sleep to call. It writes "finished" only if nothing stops it.
    play "echo \$\$ >'$T/pid'; exec '$T/venv/bin/python' -c 'import time; time.sleep(20); open(\"$T/finished\", \"w\")'"
    assert_success
    assert_output --partial "signed_in=False"
    [ ! -e "$T/finished" ]
    run kill -0 "$(<"$T/pid")"
    assert_failure
}

@test "hivemind_check_does_not_fail_the_install_when_the_client_fails" {
    play 'echo "HiveMind refused this identity" >&2; exit 1'
    assert_success
    assert_output --partial "signed_in=False"
}

# finish <result> [locale] - what the finish screen says, as whiptail is handed it.
function finish() {
    printf '%s' "$1" >"$T/result"
    mkdir -p "$T/bin"
    printf '#!/bin/sh\nprintf "%%s\\n" "$@" >"%s/screen"\n' "$T" >"$T/bin/whiptail"
    chmod +x "$T/bin/whiptail"
    rm -f "$T/screen"
    PATH="$T/bin:$PATH" TERM=xterm run bash -euc '
        source utils/common.sh
        LOCALE="$2" PROFILE=satellite METHOD=virtualenv RUN_AS_HOME=/home/tester
        HIVEMIND_HOST=hub.example HIVEMIND_PORT=5678 SATELLITE_KEY=0123456789abcdef
        HIVEMIND_CHECK_FILE="$1" TUI_WINDOW_HEIGHT=20 TUI_WINDOW_WIDTH=80
        source tui/finish.sh
        printf "%s" "$TITLE" >"$3/title"
        printf "%s" "$HIVEMIND_SIGNED_IN_NOTE" >"$3/ok.note"
        printf "%s" "$HIVEMIND_NOT_SIGNED_IN_NOTE" >"$3/failed.note"
    ' _ "$T/result" "${2:-en-us}" "$T"
    assert_success
    output="$(<"$T/screen")"
}

# opens_with <ok|failed> - the screen's text starts with the locale's own note.
function opens_with() {
    local note
    note="$(<"$T/$1.note")"
    [[ "$output" == *"$(<"$T/title")"$'\n'"$note"* ]]
}

@test "finish_screen_opens_with_how_the_sign_in_went_in_every_language" {
    local locale
    for locale in tui/locales/*/; do
        locale="$(basename "$locale")"
        finish ok "$locale"
        opens_with ok
        refute_output --partial "$(<"$T/failed.note")"
        finish failed "$locale"
        opens_with failed
        refute_output --partial "$(<"$T/ok.note")"
    done
}

@test "finish_screen_names_the_listener_in_english" {
    finish ok
    assert_output --partial "listener at hub.example:5678 accepted this satellite"
    finish failed
    assert_output --partial "could not sign in to the HiveMind listener at hub.example:5678"
}

@test "finish_screen_says_nothing_about_a_sign_in_that_was_not_tried" {
    finish ""
    assert_output --partial "allow-msg"
    refute_output --partial "accepted this satellite"
    refute_output --partial "could not sign in"
}

@test "only_a_satellite_gets_a_result_file_and_it_is_removed" {
    run bash -euc '
        source utils/common.sh
        LOG_FILE=/dev/null TMPDIR="$1"
        PROFILE=ovos; prepare_hivemind_check_file; [ -z "$HIVEMIND_CHECK_FILE" ]
        PROFILE=satellite; prepare_hivemind_check_file; [ -f "$HIVEMIND_CHECK_FILE" ]
        file="$HIVEMIND_CHECK_FILE"; cleanup_hivemind_check_file; [ ! -e "$file" ]
    ' _ "$T"
    assert_success
    run grep -F -- '-e "ovos_installer_hivemind_check_file=${HIVEMIND_CHECK_FILE}"' setup.sh
    assert_success
}

@test "containers_hivemind_check_has_a_time_limit_and_cannot_fail_the_install" {
    run python3 - ansible/roles/ovos_containers/tasks/composer.yml <<'PY'
import sys, yaml
def walk(tasks):
    for task in tasks:
        yield task
        yield from walk(task.get("block", []))
task = next(t for t in walk(yaml.safe_load(open(sys.argv[1])))
            if t.get("name") == "Check that the HiveMind listener accepts this satellite")
command = task["community.docker.docker_container_exec"]["command"]
assert command.startswith("timeout ") and command.rstrip().endswith("test-identity"), command
assert task["failed_when"] is False and task["no_log"] is True
PY
    assert_success
}

# report <signed in> - run the closing tasks of the playbook.
function report() {
    command -v ansible-playbook >/dev/null 2>&1 || skip "ansible-playbook is not available"
    python3 - ansible/roles/ovos_finalize/tasks/main.yml "$T/tasks.yml" <<'PY'
import sys, yaml
keep = ("Say whether the HiveMind listener accepted this satellite",
        "Keep the HiveMind check result for the finish screen")
tasks = [t for t in yaml.safe_load(open(sys.argv[1])) if t.get("name") in keep]
assert len(tasks) == 2, tasks
yaml.safe_dump(tasks, open(sys.argv[2], "w"), sort_keys=False)
PY
    printf -- '- hosts: localhost\n  gather_facts: false\n  tasks:\n    - ansible.builtin.import_tasks: %s\n' "$T/tasks.yml" >"$T/play.yml"
    run ansible-playbook -i localhost, -c local "$T/play.yml" \
        -e ovos_installer_profile=satellite -e ovos_installer_listener_host=hub.example \
        -e "ovos_installer_hivemind_signed_in=$1" -e "ovos_installer_hivemind_check_file=$T/result"
}

@test "the_play_says_how_the_sign_in_went_and_hands_it_to_the_finish_screen" {
    report true
    assert_success
    assert_output --partial "hub.example:5678 accepted this satellite"
    assert_equal "$(<"$T/result")" "ok"
    report false
    assert_success
    assert_output --partial "WARNING: this satellite could not sign in"
    assert_equal "$(<"$T/result")" "failed"
}

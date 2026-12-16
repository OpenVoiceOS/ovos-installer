#!/usr/bin/env bats
#
# ovos-wait-ready: a hardware driver's ready stage waits for it, so the ready
# signal means that the voice assistant is up. The caller bounds the wait.

function setup() {
    load "$HOME/shell-testing/test_helper/bats-support/load"
    load "$HOME/shell-testing/test_helper/bats-assert/load"

    HELPER="$BATS_TEST_DIRNAME/../../ansible/roles/ovos_stage_ready/files/ovos-wait-ready"
    FAKE="$(mktemp -d)"
    ME="$(id -un)"
    mkdir -p "$FAKE/bin" "$FAKE/units"
    # FAKE_ACTIVE lists the active units. FAKE_DOWN_CALLS is the number of
    # is-active calls that fail first, as with a user manager that is not up yet.
    cat >"$FAKE/bin/systemctl" <<'EOF2'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$FAKE/systemctl.calls"
[ "$1" = --user ] && shift
unit="${*: -1}"
if [ "$1" = is-active ]; then
    n=$(wc -l <"$FAKE/systemctl.calls")
    [ "$n" -le "${FAKE_DOWN_CALLS:-0}" ] && exit 1
    [[ " $FAKE_ACTIVE " == *" $unit "* ]]
fi
EOF2
    # runuser: record the user, drop it, run the command.
    cat >"$FAKE/bin/runuser" <<'EOF2'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$FAKE/runuser.calls"
shift 3
exec "$@"
EOF2
    chmod +x "$FAKE/bin/systemctl" "$FAKE/bin/runuser"
    # The venv python: exit status is the answer of the skills service.
    # shellcheck disable=SC2016
    printf '%s\n' '#!/usr/bin/env bash' 'cat >/dev/null' 'exit "${FAKE_SKILLS_STATUS:-0}"' >"$FAKE/python"
    chmod +x "$FAKE/python"
    export FAKE OVOS_WAIT_READY_INTERVAL=0.1
}

function teardown() {
    rm -rf "$FAKE"
}

# Portable stand-in for timeout(1), which macOS does not ship: run the command,
# kill it after $1 seconds and return 124, as timeout does.
function bounded() {
    local secs="$1" flag="$FAKE/timed-out" pid watcher rc=0
    shift
    "$@" &
    pid=$!
    (
        sleep "$secs"
        : >"$flag"
        kill -TERM "$pid" 2>/dev/null
    ) >/dev/null 2>&1 &
    watcher=$!
    wait "$pid" || rc=$?
    kill "$watcher" 2>/dev/null || true
    wait "$watcher" 2>/dev/null || true
    if [ -e "$flag" ]; then
        rm -f "$flag"
        return 124
    fi
    return "$rc"
}

function wait_ready() {
    run bounded 3 env PATH="$FAKE/bin:$PATH" bash "$HELPER" --unit-dir "$FAKE/units" --user "$ME" --python "$FAKE/python" "$@"
}

@test "stage ready: no OVOS unit file means nothing to wait for" {
    wait_ready --scope system
    assert_success
}

@test "stage ready: core is ready once the unit is active and the skills answer" {
    touch "$FAKE/units/ovos-core.service"
    FAKE_ACTIVE="ovos-core.service" wait_ready --scope system
    assert_success
}

@test "stage ready: core waits while the skills are not ready" {
    touch "$FAKE/units/ovos-core.service"
    FAKE_ACTIVE="ovos-core.service" FAKE_SKILLS_STATUS=1 wait_ready --scope system
    assert_failure 124
}

@test "stage ready: core waits while the unit is not active" {
    touch "$FAKE/units/ovos-core.service"
    FAKE_ACTIVE="" wait_ready --scope system
    assert_failure 124
}

@test "stage ready: a missing venv python falls back to the unit state" {
    touch "$FAKE/units/ovos-core.service"
    FAKE_ACTIVE="ovos-core.service" run bounded 3 env PATH="$FAKE/bin:$PATH" bash "$HELPER" \
        --unit-dir "$FAKE/units" --user "$ME" --python "$FAKE/missing" --scope system
    assert_success
}

@test "stage ready: the satellite is ready when its unit is active, whatever the bus says" {
    touch "$FAKE/units/hivemind-satellite.service" "$FAKE/units/ovos-core.service"
    FAKE_ACTIVE="hivemind-satellite.service" FAKE_SKILLS_STATUS=1 wait_ready --scope system
    assert_success
}

@test "stage ready: the satellite waits while its unit is not active" {
    touch "$FAKE/units/hivemind-satellite.service"
    FAKE_ACTIVE="" wait_ready --scope system
    assert_failure 124
}

@test "stage ready: the user scope asks the user manager through runuser, with no --machine" {
    touch "$FAKE/units/ovos-core.service"
    FAKE_ACTIVE="ovos-core.service" wait_ready --scope user
    assert_success
    run cat "$FAKE/systemctl.calls"
    assert_line "--user is-active --quiet ovos-core.service"
    run grep -c -- "--machine" "$FAKE/systemctl.calls"
    assert_output 0
    run cat "$FAKE/runuser.calls"
    assert_line --partial "-u $ME -- env XDG_RUNTIME_DIR=/run/user/$(id -u) systemctl --user is-active"
}

@test "stage ready: the skills check runs as the user, not as root" {
    touch "$FAKE/units/ovos-core.service"
    FAKE_ACTIVE="ovos-core.service" wait_ready --scope system
    assert_success
    run cat "$FAKE/runuser.calls"
    assert_line "-u $ME -- $FAKE/python -"
}

@test "stage ready: a user manager that is not up yet delays ready until it is" {
    touch "$FAKE/units/ovos-core.service"
    FAKE_DOWN_CALLS=3 FAKE_ACTIVE="ovos-core.service" wait_ready --scope user
    assert_success
    # grep -c, not wc -l: BSD wc pads the count with spaces, which assert_output reads as a difference.
    run grep -c "" "$FAKE/systemctl.calls"
    assert_output 4
}

@test "stage ready: a user manager that never comes up holds until the caller's timeout" {
    touch "$FAKE/units/ovos-core.service"
    FAKE_DOWN_CALLS=1000 FAKE_ACTIVE="ovos-core.service" wait_ready --scope user
    assert_failure 124
}

@test "stage ready: an unknown option is refused" {
    wait_ready --bogus 1
    assert_failure 2
}

@test "stage ready: the role writes one drop-in per driver unit with the 120 s cap" {
    run cat "$BATS_TEST_DIRNAME/../../ansible/roles/ovos_stage_ready/templates/ovos.conf.j2"
    assert_line --partial "ExecStartPre=-/usr/bin/timeout {{ ovos_stage_ready_timeout }} {{ ovos_stage_ready_helper_path }}"
    run grep -c "stage-ready.service" "$BATS_TEST_DIRNAME/../../ansible/roles/ovos_stage_ready/defaults/main.yml"
    assert_output 4
    run grep -n "^ovos_stage_ready_timeout: 120$" "$BATS_TEST_DIRNAME/../../ansible/roles/ovos_stage_ready/defaults/main.yml"
    assert_success
}

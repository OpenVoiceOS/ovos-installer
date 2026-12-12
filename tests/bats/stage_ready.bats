#!/usr/bin/env bats
#
# ovos-wait-ready: a hardware driver's ready stage waits for it, so the ready
# signal means that the voice assistant is up. The caller bounds the wait.

function setup() {
    load "$HOME/shell-testing/test_helper/bats-support/load"
    load "$HOME/shell-testing/test_helper/bats-assert/load"

    HELPER="$BATS_TEST_DIRNAME/../../ansible/roles/ovos_stage_ready/files/ovos-wait-ready"
    FAKE="$(mktemp -d)"
    mkdir -p "$FAKE/bin"
    # FAKE_INSTALLED and FAKE_ACTIVE are lists of unit names; the first
    # argument that is not an option is the verb.
    cat >"$FAKE/bin/systemctl" <<'EOF2'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$FAKE/systemctl.calls"
while [[ "$1" == --* ]]; do shift; done
verb="$1"
unit="${*: -1}"
case "$verb" in
cat) [[ " $FAKE_INSTALLED " == *" $unit "* ]] ;;
is-active) [[ " $FAKE_ACTIVE " == *" $unit "* ]] ;;
esac
EOF2
    chmod +x "$FAKE/bin/systemctl"
    # The venv python: exit status is the answer of the skills service.
    # shellcheck disable=SC2016
    printf '%s\n' '#!/usr/bin/env bash' 'cat >/dev/null' 'exit "${FAKE_SKILLS_STATUS:-0}"' >"$FAKE/python"
    chmod +x "$FAKE/python"
    export FAKE OVOS_WAIT_READY_INTERVAL=0.1
}

function teardown() {
    rm -rf "$FAKE"
}

function wait_ready() {
    run env PATH="$FAKE/bin:$PATH" timeout 3 bash "$HELPER" "$@"
}

@test "stage ready: no OVOS unit installed means nothing to wait for" {
    FAKE_INSTALLED="" wait_ready --scope system --user ovos --python "$FAKE/python"
    assert_success
}

@test "stage ready: core is ready once the unit is active and the skills answer" {
    FAKE_INSTALLED="ovos-core.service" FAKE_ACTIVE="ovos-core.service" wait_ready --scope system --user ovos --python "$FAKE/python"
    assert_success
}

@test "stage ready: core waits while the skills are not ready" {
    FAKE_INSTALLED="ovos-core.service" FAKE_ACTIVE="ovos-core.service" FAKE_SKILLS_STATUS=1 wait_ready --scope system --user ovos --python "$FAKE/python"
    assert_failure 124
}

@test "stage ready: core waits while the unit is not active" {
    FAKE_INSTALLED="ovos-core.service" FAKE_ACTIVE="" wait_ready --scope system --user ovos --python "$FAKE/python"
    assert_failure 124
}

@test "stage ready: a missing venv python falls back to the unit state" {
    FAKE_INSTALLED="ovos-core.service" FAKE_ACTIVE="ovos-core.service" wait_ready --scope system --user ovos --python "$FAKE/missing"
    assert_success
}

@test "stage ready: the satellite is ready when its unit is active, whatever the bus says" {
    FAKE_INSTALLED="hivemind-satellite.service ovos-core.service" FAKE_ACTIVE="hivemind-satellite.service" FAKE_SKILLS_STATUS=1 \
        wait_ready --scope system --user ovos --python "$FAKE/python"
    assert_success
}

@test "stage ready: the satellite waits while its unit is not active" {
    FAKE_INSTALLED="hivemind-satellite.service" FAKE_ACTIVE="" wait_ready --scope system --user ovos --python "$FAKE/python"
    assert_failure 124
}

@test "stage ready: the user scope asks the user manager of the installer user" {
    FAKE_INSTALLED="ovos-core.service" FAKE_ACTIVE="ovos-core.service" wait_ready --scope user --user mark --python "$FAKE/python"
    assert_success
    run cat "$FAKE/systemctl.calls"
    assert_line "--user --machine=mark@.host cat ovos-core.service"
    assert_line "--user --machine=mark@.host is-active --quiet ovos-core.service"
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

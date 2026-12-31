#!/usr/bin/env bats

load quality_helper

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

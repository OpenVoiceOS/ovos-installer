#!/usr/bin/env bats

load quality_helper

@test "site_includes_shared_input_contract_role" {
    run grep -q "role: ovos_contract" ansible/site.yml
    assert_success

    run grep -q "Assert shared installer input contract" ansible/roles/ovos_contract/tasks/main.yml
    assert_success
}

@test "every_ci_job_that_uninstalls_proves_the_machine_was_given_back" {
    # An uninstall step that only has to exit zero proved nothing for two years: the
    # scenario "uninstall" was an install, and the cleanup it runs had not run since
    # March. Any job that uninstalls has to snapshot the machine before its install
    # and compare it after the uninstall.
    local workflow
    for workflow in .github/workflows/scenarios-ubuntu2404.yml .github/workflows/macos_ci.yml; do
        run awk '
            /^  [a-z0-9-]+:$/ { if (job != "" && uninstalls && !(snap && compare)) bad = bad " " job
                                 job = $1; uninstalls = snap = compare = 0 }
            /uninstall: true|scenario-uninstall\.yml|s\/\^uninstall: false\$\/uninstall: true\// { uninstalls = 1 }
            /machine_state\.sh snapshot/ { snap = 1 }
            /machine_state\.sh compare/ { compare = 1 }
            END { if (job != "" && uninstalls && !(snap && compare)) bad = bad " " job
                  if (bad != "") { print "uninstalls without proving it:" bad; exit 1 } }
        ' "$workflow"
        assert_success
    done

    [ -x .github/scripts/machine_state.sh ]
    # Every allowed difference carries its reason on the lines above it.
    run awk '/^#/ { reasoned = 1 } /^[[:space:]]*$/ { reasoned = 0 }
             /^[a-z]+ (added|removed) / { if (!reasoned) { print "no reason for: " $0; exit 1 } }' .github/scripts/machine_state.allow
    assert_success
}

@test "the_ci_proves_an_uninstall_keeps_the_users_own_virtualenvs" {
    # setup.sh removed ~/.venvs whole after every uninstall, and with it every
    # virtualenv the user kept beside the installer's. The runners have none, so the
    # comparison could not see it until the CI planted one before the install.
    run grep -nE 'rm -rf "?[$][{]?(venv_root|RUN_AS_HOME[}]?/[.]venvs)[}"]*$' setup.sh utils/common.sh
    assert_failure
    local workflow
    for workflow in .github/workflows/scenarios-ubuntu2404.yml .github/workflows/macos_ci.yml; do
        run grep -c 'mkdir -p .*~/[.]venvs/users-own' "$workflow"
        assert_output "1"
    done
}

@test "install_bats_helpers_pins_helper_refs" {
    local script_file=".github/scripts/install_bats_helpers.sh"

    run grep -F -q 'BATS_SUPPORT_REF' "$script_file"
    assert_success

    run grep -F -q 'BATS_ASSERT_REF' "$script_file"
    assert_success

    run grep -F -q -- '--branch "$bats_support_ref"' "$script_file"
    assert_success

    run grep -F -q -- '--branch "$bats_assert_ref"' "$script_file"
    assert_success
}

@test "macos_ci_runs_where_homebrew_still_builds_packages" {
    # Homebrew has stopped building packages for Intel Macs and rarely builds them
    # for macOS 14 (its Tier 3), and it will not install a formula without one
    # unless told to build it from source. The macOS jobs run on the two newest
    # Apple Silicon runners instead.
    run grep -F -q "macos-scenario-matrix:" .github/workflows/macos_ci.yml
    assert_success

    run grep -F -q "runs-on: \${{ matrix.runner }}" .github/workflows/macos_ci.yml
    assert_success

    run grep -E -- "macos-1[0-4]\b|macos-[0-9]+-intel|-large\b" .github/workflows/macos_ci.yml
    assert_failure

    local runner
    for runner in macos-15 macos-26; do
        run grep -F -q -- "\"runner\":\"${runner}\"" .github/workflows/macos_ci.yml
        assert_success
        run grep -F -q -- "'bats_runners=[\"macos-26\",\"macos-15\"]" .github/workflows/macos_ci.yml
        assert_success
    done
}

@test "workflows_enable_concurrency_cancel_in_progress" {
    run grep -F -q "cancel-in-progress: true" .github/workflows/linting.yml
    assert_success

    run grep -F -q "cancel-in-progress: true" .github/workflows/macos_ci.yml
    assert_success

    run grep -F -q "cancel-in-progress: true" .github/workflows/shell_testing.yml
    assert_success

    run grep -F -q "cancel-in-progress: true" .github/workflows/scenarios-ubuntu2404.yml
    assert_success

    run grep -F -q "cancel-in-progress: true" .github/workflows/scenarios-archlinux.yml
    assert_success
}

@test "archlinux_ci_covers_fann2_build_on_swig_4_5" {
    local workflow=".github/workflows/scenarios-archlinux.yml"
    local runner=".github/scripts/run_virtualenv_role.sh"

    run test -f "$workflow"
    assert_success

    # Ubuntu 24.04 still ships swig 4.2, so only a rolling distribution can
    # catch a regression in the swig2.0 shim fann2 1.0.7 needs.
    run grep -F -q "image: ghcr.io/archlinux/archlinux:base-devel" "$workflow"
    assert_success

    run grep -F -q "OVOS_SWIG_PY2_COMPAT" "$workflow"
    assert_success

    run grep -F -q "from fann2 import libfann" "$workflow"
    assert_success

    run test -x "$runner"
    assert_success

    run grep -F -q -- "--tags ovos_virtualenv" "$runner"
    assert_success

    run grep -F -q "ovos_installer_cleaning=\${cleaning}" "$runner"
    assert_success
}

@test "ci_uses_profile_tasks_callback_and_runtime_thresholds" {
    run grep -F -q "ANSIBLE_CALLBACKS_ENABLED=\"profile_tasks,timer\"" .github/workflows/macos_ci.yml
    assert_success

    run grep -F -q "OVOS_CI_MAX_INSTALL_SECONDS" .github/workflows/macos_ci.yml
    assert_success

    run grep -F -q "ANSIBLE_CALLBACKS_ENABLED=\"profile_tasks,timer\"" .github/workflows/scenarios-ubuntu2404.yml
    assert_success

    run grep -F -q "OVOS_CI_MAX_INSTALL_SECONDS" .github/workflows/scenarios-ubuntu2404.yml
    assert_success
}

@test "ci_restores_python_uv_and_collection_caches" {
    run grep -E -q "uses: actions/cache@[0-9a-f]{40} # v6" .github/workflows/linting.yml
    assert_success

    run grep -F -q "~/.cache/uv" .github/workflows/linting.yml
    assert_success

    run grep -F -q "~/.ansible/collections" .github/workflows/macos_ci.yml
    assert_success

    run grep -F -q "~/.ovos-installer/uv-cache" .github/workflows/scenarios-ubuntu2404.yml
    assert_success
}

@test "scenarios_assert_an_intent_engine_survived_the_install" {
    # padatious reaches the venv only through an ovos-core extra, so it can be
    # dropped without any task failing - the install reports failed=0 and has
    # no intent engine. Structure tests catch a changed gate; only a
    # post-install assertion catches a changed resolution.
    local script=".github/scripts/assert_intent_engine.sh"

    run test -x "$script"
    assert_success

    run grep -q "ovos-padatious" "$script"
    assert_success

    # The fann2 expectation must come from the installed padatious, not from a
    # channel name, or it goes stale the moment stable moves to a 2.x core.
    # Comments may name channels to explain that; the code may not branch on
    # one, so only non-comment lines are checked.
    run bash -c "grep -vE '^[[:space:]]*#' \"$script\" | grep -qE '\\b(stable|testing|alpha)\\b'"
    assert_failure

    # Every workflow that installs into a virtualenv has to run it.
    local workflow
    for workflow in macos_ci scenarios-archlinux scenarios-ubuntu2404; do
        run grep -q "assert_intent_engine.sh" ".github/workflows/${workflow}.yml"
        assert_success
    done
}

@test "installer_satisfies_the_contracts_of_the_repositories_it_clones" {
    # The containers method builds nothing: it clones ovos-docker and hivemind-docker at a
    # pinned ref and runs their compose files. The compose file names, the container names
    # docker_container_exec targets, and the variables the compose reads are therefore an
    # interface, and each has broken an install. The quietest is a variable with an inline
    # default that the installer is nonetheless meant to own - HIVEMIND_SITEID kept working
    # and silently reported the wrong site id - so the contracts mark those `owner: installer`
    # and this refuses to read "has a default" as "nobody needs to set it".
    run python3 scripts/check_contracts.py
    if [ "$status" -ne 0 ]; then
        echo "$output" >&2
        echo "refresh tests/contracts/ or fix env.j2; see scripts/check_contracts.py" >&2
    fi
    assert_success
}

@test "ci_updates_apt_without_the_unused_third_party_repositories" {
    # The runner image ships apt sources for Google Chrome and Microsoft that nothing
    # here installs from. A broken index on either fails apt-get update and kills the
    # job at setup with exit 100, before any test runs - which is what happened on
    # 2026-09-09 when dl.google.com served a Packages.gz that did not match its own
    # Release file, failing every Linux job at once.
    local script=".github/scripts/apt_update.sh"

    run test -x "$script"
    assert_success

    # matched by content, not by file name: the runner image has used both
    # google-chrome.list and the deb822 google-chrome.sources, and deleting a
    # fixed name silently does nothing when the other form is in use
    run grep -q "dl\\\\.google\\\\.com" "$script"
    assert_success

    # Every workflow must go through it rather than calling apt-get update directly.
    run bash -c "command grep -rn 'sudo apt-get update' .github/workflows/ | command grep -v apt_update.sh"
    assert_failure
}

# apt_update_against <how many calls hang> - run apt_update.sh with an apt-get that hangs
# on its first calls and then succeeds, a sudo that runs the command as it is, and no
# third-party sources to remove.
function apt_update_against() {
    command -v timeout >/dev/null 2>&1 || skip "apt_update.sh runs on the Linux runners, with GNU timeout"
    local bin="$BATS_TEST_TMPDIR/bin"
    mkdir -p "$bin" "$BATS_TEST_TMPDIR/sources"
    printf '#!/usr/bin/env bash\nexec "$@"\n' >"$bin/sudo"
    cat >"$bin/apt-get" <<'FAKE'
#!/usr/bin/env bash
calls=$(( $(cat "$BATS_TEST_TMPDIR/calls" 2>/dev/null || echo 0) + 1 ))
echo "$calls" >"$BATS_TEST_TMPDIR/calls"
[ "$calls" -le "$HANG" ] && exec sleep 60
echo "updated"
FAKE
    chmod +x "$bin/sudo" "$bin/apt-get"
    run env PATH="$bin:$PATH" HANG="$1" BATS_TEST_TMPDIR="$BATS_TEST_TMPDIR" \
        APT_SOURCES_DIR="$BATS_TEST_TMPDIR/sources" APT_UPDATE_SECONDS=1 APT_UPDATE_PAUSE=0 \
        .github/scripts/apt_update.sh
}

@test "apt_update_tries_a_stalled_mirror_again_instead_of_waiting_for_it" {
    # A mirror that stopped answering mid-transfer held three jobs over 40 minutes.
    apt_update_against 1
    assert_success
    assert_output --partial "still running after 1s (attempt 1 of 3)"
    assert_output --partial "updated"
}

@test "apt_update_gives_up_on_a_mirror_that_keeps_stalling" {
    apt_update_against 3
    assert_failure
    assert_output --partial "attempt 3 of 3"
    refute_output --partial "updated"
}

@test "workflow_actions_are_pinned_to_an_immutable_commit" {
    # A tag is not immutable: whoever owns the action can move v7 to any commit, and every
    # workflow here would run it on the next push - with the repository checked out and, in
    # some jobs, a token available. The version stays on the line as a comment so the pin is
    # still readable; Renovate updates both together.
    # awk, not grep: the first version of this matched a single space after "uses:" and
    # then filtered lines *containing* 40 hex characters anywhere, so "uses:  x/y@v7" was
    # never extracted and a trailing comment could satisfy the filter. A guard with a hole
    # in it is worse than none, because it reads as proof.
    run awk '
        match($0, /uses:[[:space:]]+[A-Za-z0-9._-]+\/[A-Za-z0-9._\/-]+@[^[:space:]#]+/) {
            ref = substr($0, RSTART, RLENGTH)
            sub(/^uses:[[:space:]]+/, "", ref)
            version = ref
            sub(/^[^@]*@/, "", version)
            if (version !~ /^[0-9a-f]{40}$/) {
                print FILENAME ": " ref
            }
        }
    ' .github/workflows/*.yml

    if [ -n "$output" ]; then
        echo "these actions are pinned to a movable ref:" >&2
        echo "$output" >&2
    fi
    assert_output ""
}

@test "contracts_workflow_installs_its_parser_by_artifact_hash" {
    # The same reasoning as the action pin, one layer down. This job parses files fetched from
    # other repositories, so the parser is part of what the check trusts. A version pin still
    # takes whatever the index serves for that version; --require-hashes makes the pin hold
    # against the artifact, and fails closed when it does not match.
    run grep -F -q -- "--require-hashes -r scripts/contracts-requirements.txt" \
        .github/workflows/contracts.yml
    assert_success

    # every requirement is version-pinned and carries at least one digest of its own, or pip
    # would refuse the file at install time rather than here. Counting digests across the whole
    # file would let one well-hashed requirement vouch for an unhashed one added after it, so
    # each requirement is tracked as its own stanza: a name==version line opens one and the
    # continuation lines that follow belong to it.
    run awk '
        /^[[:space:]]*#/ { next }
        /^[A-Za-z0-9._-]+[[:space:]]*==/ {
            if (name != "" && hashes == 0) { print "no digest for " name }
            name = $0
            sub(/[[:space:]].*$/, "", name)
            pinned++
            hashes = 0
        }
        /--hash=sha256:[0-9a-f]{64}/ { if (name != "") hashes++ }
        END {
            if (name != "" && hashes == 0) { print "no digest for " name }
            if (pinned < 1) { print "no version-pinned requirement found" }
        }
    ' scripts/contracts-requirements.txt
    assert_output ""
}

@test "every_real_install_proves_the_bus_core_and_skills_answer" {
    # The package check beside it proves ovos-padatious is on disk. Only this one proves
    # the deployment answers, and the gap between those is where an install that starts
    # and then talks to nobody used to pass.
    #
    # Enumerating the jobs is the point. The first version of this guard only checked
    # that the file was mentioned somewhere in the workflow, which four of the six jobs
    # that perform a real install silently failed while the guard stayed green.
    for job in linux-installer-scenarios-pr-smoke \
               linux-installer-scenarios-nightly-exhaustive \
               linux-idempotency; do
        run awk -v want="$job" '
            /^  [a-z][a-z0-9_-]*:$/ { j = $1; sub(":", "", j) }
            /assert_intent_roundtrip\.sh/ { if (j == want) { print "found"; exit } }
        ' .github/workflows/scenarios-ubuntu2404.yml
        assert_output "found"
    done

    run awk '
        /^  [a-z][a-z0-9_-]*:$/ { j = $1; sub(":", "", j) }
        /assert_intent_roundtrip\.sh/ { if (j == "macos-scenario-matrix") { print "found"; exit } }
    ' .github/workflows/macos_ci.yml
    assert_output "found"

    # Not gated on a method. The bus is on 127.0.0.1:8181 for both, because ovos-docker
    # publishes the messagebus with network_mode: host - so a guard here would silently
    # return the containers method to having nothing.
    run awk '
        /name: Validate the bus, core and skills/ { found = 1; next }
        found && /^[[:space:]]*if:/ { print "guarded"; exit }
        found && /^[[:space:]]*run:/ { found = 0 }
    ' .github/workflows/scenarios-ubuntu2404.yml
    assert_output ""

    # Two jobs are excluded deliberately, and both would be permanently red if added.
    # linux-negative-scenarios feeds invalid scenarios and asserts the install FAILS, so
    # there is no deployment to answer. linux-satellite-scenario installs the satellite
    # profile, which runs hivemind-docker's satellite compose against a REMOTE hub -
    # hivemind_satellite and hivemind_cli, no ovos-core and no local messagebus.
    # linux-key-role-idempotency is excluded for a different reason: its own
    # "Assert key role idempotency" step cannot run. setup.sh removes the installer
    # venv on every successful run, and that step requires the ansible-playbook inside
    # it, so the job exits 1 before reaching anything placed after it. A check there
    # would never execute while reading as coverage.
    for job in linux-negative-scenarios linux-satellite-scenario \
               linux-key-role-idempotency; do
        run awk -v want="$job" '
            /^  [a-z][a-z0-9_-]*:$/ { j = $1; sub(":", "", j) }
            /assert_intent_roundtrip\.sh/ { if (j == want) { print "wrongly added"; exit } }
        ' .github/workflows/scenarios-ubuntu2404.yml
        assert_output ""
    done

    # Arch is excluded for the same reason: that job runs inside a container with no
    # systemd, so setup.sh starts no service and there is no bus to answer.
    run grep -q "assert_intent_roundtrip" .github/workflows/scenarios-archlinux.yml
    assert_failure
}

@test "the_speak_rung_runs_where_skills_exist_and_names_no_skill" {
    # Every other rung stops at the intent, which core resolves itself through its own
    # stop pipeline - so none of them involves a skill. This is the only assertion that
    # a skill answered, and it can only hold where skills were installed.
    # POSIX character classes, not \s: that is a GNU awk extension and the macOS
    # runners use BSD awk, where the pattern silently matches nothing.
    run awk '
        /name: Validate a skill answers out loud/ { found = 1; next }
        found && /^[[:space:]]*if:/ { print $0; exit }
        found && /^[[:space:]]*run:/ { print "UNGATED"; exit }
    ' .github/workflows/scenarios-ubuntu2404.yml
    assert_output --partial "feature_set.outputs.skills"

    # macOS carries it too, on the one leg that installs skills. The condition is spelled
    # from the matrix there because the scenario file sets skills from a shell variable
    # rather than a step output, so there is nothing to read from steps.
    run awk '
        /name: Validate a skill answers out loud/ { found = 1; next }
        found && /^[[:space:]]*if:/ { print $0; exit }
        found && /^[[:space:]]*run:/ { print "UNGATED"; exit }
    ' .github/workflows/macos_ci.yml
    # The whole condition, values included. "matrix.feature_set" alone also passes for a
    # reversed test, or for a gate on a different feature set entirely.
    assert_output --partial "if: matrix.feature_set == 'all' && matrix.profile == 'ovos'"

    # And that pair really is the leg that installs skills: the scenario step decides
    # skills from the same two values, so asserting the gate without asserting what the
    # gate selects would survive skills moving to another feature set.
    run awk '
        index($0, "matrix.feature_set }}\" = \"all\"") \
            && index($0, "matrix.profile }}\" = \"ovos\"") { found = 1; next }
        found && index($0, "skills=") { print $0; exit }
    ' .github/workflows/macos_ci.yml
    assert_output --partial "skills=true"

    # It must not name the skill that answers, on either platform. Both methods install
    # ovos-skill-fallback-unknown, which answers whatever nobody else claims, so the
    # assertion survives the skill set changing underneath it - naming one would make it
    # break for a reason that has nothing to do with the installer.
    for workflow in .github/workflows/scenarios-ubuntu2404.yml .github/workflows/macos_ci.yml; do
        run grep -A12 "name: Validate a skill answers out loud" "$workflow"
        refute_output --partial "--expect-skill"
        refute_output --partial "--expect-pipeline"

        # The probe must be given longer than its default here. The rung above asks
        # about "stop", which core answers from its own stop pipeline; this one asks
        # about an utterance a skill claims, which means padatious - and padatious
        # trains as the skills load, so the skills service reports ready before the
        # first real match can be served. macOS timed out at the 30s default.
        assert_output --partial "--reply-timeout"
    done
}

@test "no_ci_job_reports_a_real_install_to_telemetry" {
    # A CI run is not an install. The satellite job copied the shipped example scenario
    # verbatim, and that example has telemetry on because it is written for somebody
    # installing a real satellite - so every pull request and every push posted a genuine
    # install event, several times an hour, indistinguishable in the dashboard from a
    # person actually installing one.
    #
    # Checked by value rather than by counting occurrences: a scenario that names the
    # setting at all must name it false, wherever a workflow writes or edits one.
    for workflow in .github/workflows/scenarios-ubuntu2404.yml \
                    .github/workflows/scenarios-archlinux.yml \
                    .github/workflows/macos_ci.yml; do
        [ -f "$workflow" ] || continue
        run grep -nE '^[[:space:]]*share_(usage_)?telemetry: true' "$workflow"
        assert_output ""
    done

    # Every shipped scenario keeps telemetry on - they are advice to real users, not test
    # fixtures - so any workflow that copies one has to turn it off afterwards. Stated
    # over whichever files are actually copied, so adding a job that reuses a different
    # scenario is covered without anyone remembering this test exists.
    # Scoped to the copying step, not merely to the file: every workflow here already
    # contains "share_telemetry: false" somewhere, in the scenarios it writes inline, so
    # a file-wide grep passes while the copied scenario still reports.
    while read -r workflow; do
        run awk '
            /^[[:space:]]*cp scenarios\/.*\.yml/ { copying = 1; next }
            copying && /share_telemetry: false/   { off = 1 }
            copying && /^[[:space:]]*- name:/     { copying = 0 }
            END { print (off ? "disabled" : "REPORTS") }
        ' "$workflow"
        assert_output "disabled"
    done < <(grep -rlE '^[[:space:]]*cp scenarios/.*\.yml' .github/workflows/ || true)

    # And the substitution has to still match the file it edits: rename the key upstream
    # and the sed silently does nothing, which is how this got missed the first time.
    run grep -qE '^share_telemetry: true$' scenarios/scenario-satellite.yml
    assert_success
    run grep -qE '^share_usage_telemetry: true$' scenarios/scenario-satellite.yml
    assert_success
}

@test "contract_checker_decision_logic_and_reporting_are_tested_offline" {
    # Two suites, both offline, discovered by pattern rather than by name so that adding a
    # third does not silently go unrun - which is what happened to the reporting suite, whose
    # tests existed and were never executed by CI.
    #
    # image_coherence: the check needs a registry, so its decisions are exercised against a
    # throwaway git repository instead - which side of the pin an image sits on, whether the
    # producer's own selector says it would be rebuilt, and that an image behind the pin by a
    # harmless commit stays quiet. That last one is the whole reason the check is not simply
    # "revision >= pinned ref": images are rebuilt when constraints move, with no commit here
    # at all, so being behind is the normal state rather than a defect.
    #
    # check_contracts: what a run REPORTS. An audit found four ways it could establish nothing
    # about any image and still exit 0, all of them ending in a note, and a note cannot fail a
    # job. These drive main() and assert the exit status, because the exit status is the only
    # part of this program the scheduled job can act on. Asserting it here rather than grepping
    # the source for "images checked:" is the point - the string was present the whole time the
    # behaviour was wrong.
    run python3 -m unittest discover -s scripts -p "test_*.py" -q
    assert_success
}

@test "community_general_is_held_at_12_until_ansible_is_upgraded" {
    # Newer majors need ansible-core 2.19, and Pythons below 3.12 get an older one (see
    # ansible_core_version_for). Ansible only warns about that, so nothing else would fail.
    local version
    version="$(awk '/name: community.general/ { getline; print $2; exit }' ansible/requirements.yml)"
    [[ "$version" == 12.* ]]

    run python3 -c '
import json
rules = json.load(open("renovate.json")).get("packageRules", [])
assert any(r.get("matchPackageNames") == ["community.general"] and r.get("allowedVersions") == "<13" for r in rules)
'
    assert_success
}

@test "ci_replays_the_ansible_core_the_installer_ships" {
    local workflow
    for workflow in scenarios-archlinux scenarios-ubuntu2404; do
        run grep -F -q 'ansible_core_version_for "$1"' ".github/workflows/${workflow}.yml"
        assert_success
        run grep -E 'ansible(-core)?==[0-9]' ".github/workflows/${workflow}.yml"
        assert_failure
    done

    local docker requests
    docker="$(awk -F'"' '/^[[:space:]]*local docker_version="/ { print $2; exit }' utils/common.sh)"
    requests="$(awk -F'"' '/^[[:space:]]*local requests_version="/ { print $2; exit }' utils/common.sh)"
    run grep -F -q "\"docker==${docker}\" \"requests==${requests}\"" .github/workflows/scenarios-ubuntu2404.yml
    assert_success
}

@test "renovate_reads_every_pin_the_installer_and_its_ci_make" {
    run python3 - <<'PY'
import json, pathlib, re
config = json.load(open("renovate.json"))
found = {}
for manager in config["customManagers"]:
    files = [p for p in [pathlib.Path("utils/common.sh"), *pathlib.Path(".github/workflows").glob("*.yml")]
             if any(re.search(pattern.strip("/"), p.as_posix()) for pattern in manager["managerFilePatterns"])]
    for path in files:
        for expression in manager["matchStrings"]:
            for match in re.finditer(expression.replace("(?<", "(?P<"), path.read_text()):
                name = manager.get("depNameTemplate") or match["depName"]
                found.setdefault(path.name, set()).add(name)
for name in sorted(found):
    print(name, " ".join(sorted(found[name])))
PY
    assert_success
    assert_line "common.sh ansible-core docker requests"
    assert_line "scenarios-ubuntu2404.yml docker requests"

    # Minor updates of ansible-core are off, and Renovate proposes only the newest
    # release of a major unless patches are looked up on their own.
    run python3 -c 'import json
rules = json.load(open("renovate.json"))["packageRules"]
print(any(r.get("separateMinorPatch") and r.get("matchPackageNames") == ["ansible-core"]
          and "matchUpdateTypes" not in r for r in rules))'
    assert_output "True"
}

@test "bats_files_share_no_fixed_paths_so_they_can_run_in_parallel" {
    # CI runs the test files side by side. A fixed path in /tmp that two of them
    # write, or a tracked file one removes and restores, makes them fail at random.
    run grep -nE '^[[:space:]]*(export )?[A-Z_]+(FILE|PATH|HOME|RELEASE)="?/tmp/[A-Za-z0-9._-]+"?$' tests/bats/*.bats
    assert_failure

    run grep -nE '^[[:space:]]*rm .*utils/detect_(sound|display)\.py' tests/bats/*.bats
    assert_failure

    # BATS_TMPDIR is /tmp itself, shared by every file; BATS_TEST_TMPDIR is not.
    run bash -c "grep -nE '\\$\\{?BATS_TMPDIR' tests/bats/*.bats | grep -v mktemp"
    assert_output ""

    # A locale added to the checkout is seen by the tests that walk tui/locales.
    run awk '/^@test/ { scratch = 0 } /scratch_checkout/ { scratch = 1 }
             /mkdir -p "\$SCRATCH_LOCALE_DIR"/ && !scratch { print FNR }' tests/bats/tui_lists.bats
    assert_output ""

    run grep -F -q -- "--no-parallelize-within-files" .github/workflows/shell_testing.yml
    assert_success
    run grep -F -q -- "--no-parallelize-within-files" .github/workflows/macos_ci.yml
    assert_success
}

@test "closing_a_pull_request_cancels_the_runs_of_every_pull_request_workflow" {
    local workflow name
    for workflow in .github/workflows/*.yml; do
        grep -q '^  pull_request:' "$workflow" || continue
        [ "$workflow" = ".github/workflows/cancel_on_close.yml" ] && continue
        name="$(sed -n 's/^name: //p' "$workflow")"
        run grep -F -x -- "          - ${name}" .github/workflows/cancel_on_close.yml
        assert_success
        run grep -F -q 'group: ${{ github.workflow }}-${{ github.event.pull_request.number || github.ref }}' "$workflow"
        assert_success
    done
}

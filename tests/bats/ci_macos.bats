#!/usr/bin/env bats

function setup() {
    load "$HOME/shell-testing/test_helper/bats-support/load"
    load "$HOME/shell-testing/test_helper/bats-assert/load"
    WORKFLOW=.github/workflows/macos_ci.yml
}

# matrix <event> - "<runner> <profile> <feature_set> <uninstall>" for each scenario.
function matrix() {
    local script
    script="$(awk '/- name: Choose the scenario matrix/ { step = 1 }
                   step && /^  [a-z]/ { exit }
                   step && run { sub(/^          /, ""); print }
                   step && /^        run: \|/ { run = 1 }' "$WORKFLOW")"
    # the workflow appends, so a second call would read both matrices
    : >"$BATS_TEST_TMPDIR/out"
    GITHUB_OUTPUT="$BATS_TEST_TMPDIR/out" bash -c "${script//\$\{\{ github.event_name \}\}/$1}"
    sed -n 's/^scenarios=//p' "$BATS_TEST_TMPDIR/out" |
        python3 -c 'import json, sys
for s in json.load(sys.stdin):
    print(s["runner"], s["profile"], s["feature_set"], str(s["uninstall"]).lower())'
}

@test "macos_ci_takes_the_whole_grid_nightly_and_not_on_every_push" {
    grep -q '^  schedule:' "$WORKFLOW"
    run matrix schedule
    assert_success
    assert_equal "${#lines[@]}" 6
    run matrix pull_request
    assert_success
    assert_equal "${#lines[@]}" 3

    # the pull request already ran the others on the same code
    run matrix push
    assert_success
    assert_output "macos-26 ovos all true"
}

@test "macos_ci_uninstalls_in_one_scenario_of_a_pull_request_and_all_of_them_nightly" {
    run matrix pull_request
    assert_line "macos-26 ovos all true"
    assert_equal "$(grep -c ' true$' <<<"$output")" 1

    run matrix schedule
    assert_success
    assert_equal "${#lines[@]}" 6
    refute_output --partial " false"
}

@test "macos_ci_checks_the_uninstall_only_where_it_uninstalls" {
    local name
    for name in "Create uninstall scenario" "Run uninstall smoke test" "Validate the uninstall gave the machine back"; do
        run grep -A1 -F -- "- name: $name" "$WORKFLOW"
        assert_line --partial "if: matrix.uninstall"
    done
}

@test "macos_ci_takes_no_runner_for_a_draft_and_starts_when_it_leaves_draft" {
    run grep -F "if: github.event_name != 'pull_request' || !github.event.pull_request.draft" "$WORKFLOW"
    assert_success
    run grep -F "types: [opened, synchronize, reopened, ready_for_review]" "$WORKFLOW"
    assert_success
}

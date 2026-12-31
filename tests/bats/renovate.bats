#!/usr/bin/env bats

function setup() {
    load "$HOME/shell-testing/test_helper/bats-support/load"
    load "$HOME/shell-testing/test_helper/bats-assert/load"
}

@test "renovate_opens_no_dependency_dashboard_issue" {
    # config:recommended switches the dashboard on, and Renovate brings a closed
    # one back, so only this setting keeps the issue closed.
    run python3 -c 'import json; print(json.load(open("renovate.json"))["dependencyDashboard"])'
    assert_success
    assert_output "False"
}

#!/usr/bin/env bats
#
# The README badges are SVG files rendered from the telemetry summary. They were
# live shields.io badges, which showed "inaccessible" whenever shields.io could not
# reach the telemetry server.

function setup() {
    load "$HOME/shell-testing/test_helper/bats-support/load"
    load "$HOME/shell-testing/test_helper/bats-assert/load"

    REPO="$PWD"
    # bats removes BATS_TEST_TMPDIR itself
    WORK="$BATS_TEST_TMPDIR"
    cat >"$WORK/summary.json" <<'JSON'
{
  "meta": {"record_count": 4321, "fetched_at_utc": "2026-01-02T03:04:05+00:00"},
  "aggregates": {
    "os": [{"name": "debian", "value": 4000}, {"name": "fedora", "value": 321}],
    "country": [{"name": "A"}, {"name": "B"}, {"name": "C"}],
    "feature_adoption": [{"label": "Skills", "percent": 90}]
  }
}
JSON
}

function render() {
    run bash -c 'cd "$1" && python3 "$2/scripts/render_telemetry_charts.py" --offline "$3"' _ "$WORK" "$REPO" "$1"
}

@test "telemetry badges: each badge carries its number from the summary" {
    render "$WORK/summary.json"
    assert_success
    run grep -F "<title>installs reported: 4321</title>" "$WORK/docs/images/telemetry-badge-installs.svg"
    assert_success
    run grep -F "<title>distributions: 2</title>" "$WORK/docs/images/telemetry-badge-distributions.svg"
    assert_success
    run grep -F "<title>countries: 3</title>" "$WORK/docs/images/telemetry-badge-countries.svg"
    assert_success
}

@test "telemetry badges: a summary that cannot be read leaves the last badges in place" {
    render "$WORK/summary.json"
    assert_success
    printf 'Bad Gateway' >"$WORK/broken.json"
    render "$WORK/broken.json"
    assert_failure
    run grep -F "<title>installs reported: 4321</title>" "$WORK/docs/images/telemetry-badge-installs.svg"
    assert_success
}

@test "telemetry badges: the README shows the committed files and fetches nothing live" {
    local badge
    for badge in installs distributions countries; do
        run grep -F "](docs/images/telemetry-badge-${badge}.svg)]" README.md
        assert_success
        [ -s "docs/images/telemetry-badge-${badge}.svg" ]
    done
    run grep -F "img.shields.io/badge/dynamic" README.md
    assert_failure
}

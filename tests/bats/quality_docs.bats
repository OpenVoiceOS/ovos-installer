#!/usr/bin/env bats

load quality_helper

@test "readme_terminal_client_screenshot_is_present" {
    # The point of the section is that a reader sees there is a terminal they
    # can talk to OVOS through, so a missing image defeats it entirely.
    [ -f docs/images/ovos-tui-client.png ] || { echo "missing terminal client screenshot" >&2; return 1; }

    run grep -F -q 'docs/images/ovos-tui-client.png' README.md
    assert_success

    run grep -F -q 'docs/terminal-client.md' README.md
    assert_success
}

@test "readme_telemetry_charts_have_both_themes_and_are_generated" {
    # The charts are rendered by a script and refreshed by a workflow. A hand-
    # drawn one would go stale silently, and a light-only one is unreadable on
    # GitHub's dark theme, which is what <picture> is doing here.
    local chart

    for chart in telemetry-os telemetry-features; do
        [ -f "docs/images/${chart}-light.svg" ] || { echo "missing ${chart}-light.svg" >&2; return 1; }
        [ -f "docs/images/${chart}-dark.svg" ] || { echo "missing ${chart}-dark.svg" >&2; return 1; }

        run grep -F -q "docs/images/${chart}-dark.svg" README.md
        assert_success
        run grep -F -q "docs/images/${chart}-light.svg" README.md
        assert_success
    done

    run test -x scripts/render_telemetry_charts.py
    assert_success

    run grep -F -q 'render_telemetry_charts.py' .github/workflows/telemetry_charts.yml
    assert_success
}

@test "readme_telemetry_badges_are_rendered_from_the_public_summary" {
    # The badges are files in the repository, refreshed by the same script and
    # workflow as the charts. A live one shows "inaccessible" when the fetch fails.
    local badge

    for badge in installs distributions countries; do
        [ -f "docs/images/telemetry-badge-${badge}.svg" ] || { echo "missing telemetry-badge-${badge}.svg" >&2; return 1; }

        run grep -F -q "docs/images/telemetry-badge-${badge}.svg" README.md
        assert_success
    done

    run grep -F -q 'img.shields.io/badge/dynamic' README.md
    assert_failure

    run grep -F -q 'telemetry.smartgic.io/ovos-installer/dashboard-summary/' scripts/render_telemetry_charts.py
    assert_success
}

function anchors_of() {
    # GitHub builds a heading anchor by lowercasing, dropping anything that is
    # not a word character, space or hyphen, then joining on hyphens.
    grep -E '^#{1,6} ' "$1" 2>/dev/null | sed -E '
        s/^#{1,6}[[:space:]]+//
        s/`//g
        s/\[([^]]*)\]\([^)]*\)/\1/g
    ' | tr '[:upper:]' '[:lower:]' | sed -E '
        s/[^a-z0-9 _-]//g
        s/[[:space:]]+/-/g
    '
}

@test "docs_links_between_markdown_files_resolve" {
    # The README is deliberately short and hands the detail to docs/, which
    # only works while the links do. A renamed file otherwise reads fine and
    # goes nowhere.
    local file link target fragment missing=0

    for file in README.md docs/*.md; do
        while read -r link; do
            case "$link" in
                http*) continue ;;
            esac
            target="$(dirname "$file")/${link%%#*}"
            if [ -n "${link%%#*}" ] && [ ! -e "$target" ]; then
                echo "broken link in $file: $link" >&2
                missing=1
                continue
            fi

            # A fragment that no longer matches a heading is the quieter half
            # of this: the file still resolves, so the link looks fine and
            # lands at the top of the page instead of the section it names.
            case "$link" in
                *"#"*)
                    fragment="${link#*#}"
                    [ -n "${link%%#*}" ] || target="$file"
                    if ! anchors_of "$target" | grep -q -x -F "$fragment"; then
                        echo "broken anchor in $file: $link" >&2
                        missing=1
                    fi
                    ;;
            esac
        done < <(grep -oE '\]\([^)]+\)' "$file" | sed 's/^](//;s/)$//')
    done

    [ "$missing" -eq 0 ]
}

@test "readme_points_at_a_calibration_script_the_user_actually_has" {
    # installer.sh removes its clone once the install succeeds, and the
    # calibration helper is never deployed to the system, so telling people to
    # run it from a relative path sends them to a file that is not there.
    run grep -nE '^\s*(\./)?scripts/audio-calibrate\.sh' README.md docs/troubleshooting.md
    assert_failure

    run grep -F -q 'raw.githubusercontent.com/OpenVoiceOS/ovos-installer/main/scripts/audio-calibrate.sh' docs/troubleshooting.md
    assert_success
}

@test "readme_screenshots_all_exist" {
    # The screenshots are rendered from the TUI by scripts/render_screenshots.py,
    # so a renamed or dropped one shows up as a broken image in the README.
    local image
    local missing=0

    while read -r image; do
        if [ ! -f "$image" ]; then
            echo "missing $image" >&2
            missing=1
        fi
    done < <(grep -oE 'docs/images/[A-Za-z0-9_.-]+\.png' README.md | sort -u)

    [ "$missing" -eq 0 ]
}

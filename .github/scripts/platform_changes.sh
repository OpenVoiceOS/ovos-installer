#!/usr/bin/env bash
# Decide which of a platform's jobs need to run for the changes in a pull
# request.
#
#   run=   the install jobs of the platform
#   bats=  macOS only: the BATS suite on macOS. Linux runs BATS in
#          shell_testing.yml, which has its own paths.
#
# Windows has no jobs of its own: the installer reaches it through WSL2, which
# is a Linux install.
#
# The rule is deliberately one-sided: skip only when every changed file is
# provably unable to affect the job. Skipping a job that was needed is far
# worse than running one that was not, so anything shared, anything
# unrecognised, and anything outside a pull request all mean "run".
set -euo pipefail

platform="${1:?usage: platform_changes.sh <macos|linux> [base_sha]}"
base_sha="${2:-}"

# Prose, pictures and repository furniture: no job here reads them. Nearly
# every pull request updates MAINTENANCE_REPORT.md and AUDIT.md, so Markdown
# anywhere has to count, or nothing is ever skipped.
docs='\.md$
^LICENSE$
^docs/
^\.github/CODEOWNERS$
^\.github/ISSUE_TEMPLATE/
^\.jekyllignore$
^\.nojekyll$
^\.well-known/'

# Files no install job executes, on any platform. Every install job runs from a
# scenario file, so the text interface under tui/ is never loaded; BATS covers
# it, as it covers the tests themselves. scripts/ is not here: a failed install
# runs scripts/sanitize_error_log.py.
no_install='^tests/
^tui/
^translations/
^\.tx/
^\.ansible-lint$
^\.shellcheckrc$
^\.yamllint
^\.gitignore$
^renovate\.json$
^\.github/actionlint\.yaml$
^\.github/scripts/(install_bats_helpers|assert_pi_packages)\.sh$
^\.github/workflows/(linting|shell_testing|cancel_on_close|contracts|sync_tx|telemetry_charts|raspberrypi_packages)\.yml$'

# Files that only a Linux job uses. Containers are Linux only here: the macOS
# matrix installs virtualenv.
linux_only='^ansible/roles/ovos_containers/
^ansible/roles/ovos_hardware_mark[12]/
^ansible/roles/ovos_(network|performance|storage|audio)_tuning/
^ansible/roles/ovos_services/tasks/systemd
^ansible/roles/ovos_services/templates/virtualenv/
^ansible/roles/ovos_installer/tasks/package_tracking_prepare_linux\.yml$
^\.github/scripts/(apt_update|container_diagnostics|run_virtualenv_role)\.sh$
^\.github/scripts/assert_local_speech(_bus)?\.(sh|py)$
^utils/raspberrypi_packages\.sh$
^\.github/workflows/scenarios-
^tests/bats/(i2c|raspberrypi)\.bats$'

# Files that only a macOS job uses.
macos_only='^ansible/roles/ovos_services/tasks/launchd\.yml$
^ansible/roles/ovos_services/tasks/uninstall-launchd\.yml$
^ansible/roles/ovos_services/templates/launchd/
^ansible/roles/ovos_installer/tasks/package_tracking_(prepare|release)_macos\.yml$
^\.github/workflows/macos_ci\.yml$'

case "$platform" in
    macos) other_platform_only="$linux_only" ;;
    linux) other_platform_only="$macos_only" ;;
    *) printf 'unknown platform: %s\n' "$platform" >&2; exit 2 ;;
esac

changed=""
# No base to compare against means there is nothing to reason about.
if [ -n "$base_sha" ]; then
    changed="$(git diff --name-only "${base_sha}...HEAD")"
fi

# needed <list>... - true unless every changed file matches one of the lists.
#
# The files are fed in as a here-string rather than through a pipe. grep -q
# stops at its first match, which leaves the writer of a pipe holding a
# closed pipe, and under pipefail that SIGPIPE becomes the status of the
# whole pipeline. On a large enough change set that turned "a shared file
# was touched" into "skip", which is the one answer this must never give by
# accident.
needed() {
    local irrelevant
    [ -n "$changed" ] || return 0
    irrelevant="$(printf '%s\n' "$@" | paste -sd'|' -)"
    grep -qvE "$irrelevant" <<<"$changed"
}

if needed "$docs" "$no_install" "$other_platform_only"; then
    printf 'run=true\n'
else
    printf 'run=false\n'
fi

if [ "$platform" == "macos" ]; then
    if needed "$docs" "$linux_only"; then
        printf 'bats=true\n'
    else
        printf 'bats=false\n'
    fi
fi

#!/usr/bin/env bash
set -euo pipefail
#
# Functions in this file are mostly called by setup.sh but most of
# the exported variables are consumed within the Ansible playbook.

# $'...' so these hold the actual escape bytes: printf '%s' and echo both
# render them, and no consumer has to interpret backslashes to get colour.
done_format=$'\e[32mdone\e[0m'
fail_format=$'\e[31mfail\e[0m'

function log_info() {
    printf '%s\n' "$*"
}

function log_warn() {
    printf '%s\n' "$*" >&2
}

function log_error() {
    printf '%s\n' "$*" >&2
}

# The language tag OpenVoiceOS is configured with for a translation folder. Danish
# keeps its folder name from the translation platform, which has no region, while
# every other language reaches OpenVoiceOS as language-region.
function ovos_language_tag() {
    case "$1" in
    da) echo "da-dk" ;;
    *) echo "$1" ;;
    esac
}

# Whether the terminal can draw the status marks (→, ⚠) and the drinks. A shell cannot
# see the font, but it can see the usual reasons a mark comes out as an empty square:
# the Linux text console (a Raspberry Pi or a Mark II on its screen), whose font has
# none of them; a dumb or serial terminal; a locale that is not UTF-8. The locale is
# the user's own, from before setup.sh replaces it. OVOS_INSTALLER_ASCII=1 asks for
# plain text anyway, and OVOS_INSTALLER_ASCII=0 for the marks.
function terminal_draws_symbols() {
    case "${OVOS_INSTALLER_ASCII:-}" in
        1 | true | yes) return 1 ;;
        0 | false | no) return 0 ;;
    esac
    case "${TERM:-dumb}" in
        dumb | linux | vt100 | vt102 | vt220 | ansi | cons25) return 1 ;;
    esac
    case "${OVOS_INSTALLER_TERMINAL_LOCALE-${LC_ALL:-${LC_CTYPE:-${LANG:-}}}}" in
        *[Uu][Tt][Ff]-8* | *[Uu][Tt][Ff]8*) return 0 ;;
    esac
    return 1
}

# STATUS_MARK starts each step, WARNING_MARK a warning, and STARTUP_DRINKS follows the
# start of the playbook: the marks where the terminal draws them, plain text elsewhere.
# The arrow is →, not the ➤ the installer used to print: a UTF-8 terminal says nothing
# about its font, and ➤ is in almost no monospace font (of Liberation, Noto Sans, Source
# Code Pro, JetBrains Mono and a Nerd Font, none has it), so it came out as a square in
# kitty over SSH to a Mark II. → is in all of them. The drinks come from the emoji font
# every desktop ships, which no monospace font replaces.
function set_status_marks() {
    if terminal_draws_symbols; then
        STATUS_MARK="→"
        WARNING_MARK="⚠"
        STARTUP_DRINKS=" ☕🍵🧋"
    else
        STATUS_MARK=">"
        WARNING_MARK="WARNING:"
        STARTUP_DRINKS=""
    fi
    export STATUS_MARK WARNING_MARK STARTUP_DRINKS
}
set_status_marks

# Strip ANSI escape sequences from a stream before writing to plain-text logs.
function strip_ansi_stream() {
    if command -v perl >/dev/null 2>&1; then
        perl -pe 's/\e\[[0-9;?]*[ -\/]*[@-~]//g'
    else
        sed -E $'s/\x1B\\[[0-9;?]*[ -/]*[@-~]//g'
    fi
}

# Acquire a process-wide installer lock to prevent concurrent runs from
# mutating installer state simultaneously.
function acquire_installer_lock() {
    local lock_file="${OVOS_INSTALLER_LOCK_FILE:-}"
    local lock_dir="${lock_file}.d"
    local lock_parent=""

    if [ -z "$lock_file" ]; then
        if [ -d /run/lock ] && [ -w /run/lock ]; then
            lock_file="/run/lock/ovos-installer.lock"
        elif [ -n "${HOME:-}" ]; then
            lock_file="${HOME}/.cache/ovos-installer/ovos-installer.lock"
        else
            lock_file="/run/ovos-installer.lock"
        fi
        lock_dir="${lock_file}.d"
    fi
    lock_parent="$(dirname "$lock_file")"
    if [ ! -d "$lock_parent" ] && ! mkdir -p "$lock_parent" 2>>"$LOG_FILE"; then
        log_error "Unable to initialize installer lock directory: ${lock_parent}"
        return "${EXIT_MISSING_DEPENDENCY}"
    fi
    if [[ "$lock_parent" == *"/.cache/ovos-installer"* ]]; then
        chmod 0700 "$lock_parent" 2>>"$LOG_FILE" || true
    fi

    export OVOS_INSTALLER_LOCK_FILE="$lock_file"
    unset OVOS_INSTALLER_LOCK_FD OVOS_INSTALLER_LOCK_DIR || true

    if command -v flock &>>"$LOG_FILE"; then
        exec {OVOS_INSTALLER_LOCK_FD}>"$lock_file"
        if ! flock -n "$OVOS_INSTALLER_LOCK_FD"; then
            log_error "Another OVOS installer process is already running (lock: ${lock_file})."
            return "${EXIT_ALREADY_RUNNING}"
        fi
        export OVOS_INSTALLER_LOCK_FD
    else
        if ! mkdir "$lock_dir" 2>/dev/null; then
            log_error "Another OVOS installer process is already running (lock: ${lock_file})."
            return "${EXIT_ALREADY_RUNNING}"
        fi
        export OVOS_INSTALLER_LOCK_DIR="$lock_dir"
    fi

    return 0
}

function release_installer_lock() {
    if [ -n "${OVOS_INSTALLER_LOCK_FD:-}" ]; then
        flock -u "$OVOS_INSTALLER_LOCK_FD" 2>/dev/null || true
        exec {OVOS_INSTALLER_LOCK_FD}>&-
        unset OVOS_INSTALLER_LOCK_FD
    fi

    if [ -n "${OVOS_INSTALLER_LOCK_DIR:-}" ]; then
        rmdir "${OVOS_INSTALLER_LOCK_DIR}" 2>/dev/null || true
        unset OVOS_INSTALLER_LOCK_DIR
    fi
}

# Remove Home Assistant extra-vars temp file if created (used by setup.sh traps).
function cleanup_ha_extra_vars_file() {
    if [ -n "${ha_extra_vars_file:-}" ]; then
        rm -f "$ha_extra_vars_file" 2>/dev/null || true
        ha_extra_vars_file=""
    fi
}

# A file the playbook writes "ok" or "failed" into after it tried to sign a
# satellite in to its HiveMind listener; the finish screen reads it. Without one the
# screen says nothing about it, so a failure to create it is not a reason to stop.
function prepare_hivemind_check_file() {
    HIVEMIND_CHECK_FILE=""
    if [ "${PROFILE:-}" == "satellite" ]; then
        HIVEMIND_CHECK_FILE="$(mktemp "${TMPDIR:-/tmp}/ovos-hivemind-check.XXXXXX" 2>>"$LOG_FILE" || true)"
    fi
}

function cleanup_hivemind_check_file() {
    if [ -n "${HIVEMIND_CHECK_FILE:-}" ]; then
        rm -f "$HIVEMIND_CHECK_FILE" 2>/dev/null || true
        HIVEMIND_CHECK_FILE=""
    fi
}

# Remove the temporary installer-only pip configuration override when present.
function cleanup_installer_pip_config() {
    local pip_config_file="${OVOS_INSTALLER_PIP_CONFIG_FILE:-}"

    if [ -n "$pip_config_file" ]; then
        rm -f "$pip_config_file" 2>/dev/null || true
    fi

    if [ -n "$pip_config_file" ] && [ "${PIP_CONFIG_FILE:-}" == "$pip_config_file" ]; then
        unset PIP_CONFIG_FILE
    fi

    unset OVOS_INSTALLER_PIP_CONFIG_FILE
}

# Consolidated runtime cleanup hook used by setup.sh EXIT/INT/TERM handling.
function cleanup_installer_runtime() {
    cleanup_ha_extra_vars_file
    cleanup_hivemind_check_file
    cleanup_installer_pip_config
    release_installer_lock
}

# Reset any pre-existing reboot flag before a new installer run starts.
# The installer only honors reboot requests created by the current run.
function reset_reboot_request_for_current_run() {
    if [ -f "$REBOOT_FILE_PATH" ]; then
        rm -f "$REBOOT_FILE_PATH"
    fi
}

# Attempt the deferred reboot requested by the playbook and preserve the
# reboot flag when the shutdown command fails so the failure is visible.
function reboot_if_requested() {
    if [ ! -f "$REBOOT_FILE_PATH" ]; then
        return 0
    fi

    log_info ""
    log_info "${STATUS_MARK} Rebooting system now..."
    if shutdown -r now; then
        rm -f "$REBOOT_FILE_PATH"
        return 0
    fi

    log_error "Reboot was requested but could not be started. Leaving $REBOOT_FILE_PATH in place."
    return 1
}

function exit_with_signal_code() {
    local signal_code="$1"
    cleanup_installer_runtime
    exit "$signal_code"
}

# Run a command while preserving the caller's errexit state.
function run_with_errexit_guard() {
    local errexit_set=0
    [[ $- == *e* ]] && errexit_set=1
    set +e
    "$@"
    local status=$?
    if [ "$errexit_set" -eq 1 ]; then
        set -e
    else
        set +e
    fi
    return "$status"
}

# Return success when an OCI runtime hosts an instance the installer deployed.
function container_runtime_has_ovos_instance() {
    local runtime_cmd="$1"
    local runtime_label="$2"
    local name_regex="$3"
    local runtime_names=""
    local runtime_status=0
    local project=""
    local errexit_set=0

    # The compose projects the installer deploys under, same list the
    # uninstall role tears down.
    local -a compose_projects=(ovos hivemind)

    if ! command -v "$runtime_cmd" &>>"$LOG_FILE"; then
        return 1
    fi

    [[ $- == *e* ]] && errexit_set=1

    # Match the compose project rather than the container name. Plenty of
    # unrelated images are called ovos-something, an ovos-tts-server or an
    # ovos-stt-server next to an unrelated stack is not a deployed instance.
    for project in "${compose_projects[@]}"; do
        set +e
        runtime_names="$("$runtime_cmd" ps -a --filter "label=com.docker.compose.project=${project}" --format '{{.Names}}' 2>>"$LOG_FILE")"
        runtime_status=$?
        if [ "$errexit_set" -eq 1 ]; then
            set -e
        else
            set +e
        fi

        if [ "$runtime_status" -ne 0 ]; then
            break
        fi

        if [ -n "${runtime_names//[[:space:]]/}" ]; then
            export EXISTING_INSTANCE="true"
            export INSTANCE_TYPE="containers"
            printf '%s\n' "[info] Existing OVOS instance detected via ${runtime_label} compose project ${project}" &>>"$LOG_FILE"
            return 0
        fi
    done

    # Anything started outside compose carries no project label, so fall back
    # to the exact names the installer gives its own containers.
    if [ "$runtime_status" -eq 0 ]; then
        set +e
        runtime_names="$("$runtime_cmd" ps -a --format '{{.Names}}' 2>>"$LOG_FILE")"
        runtime_status=$?
        if [ "$errexit_set" -eq 1 ]; then
            set -e
        else
            set +e
        fi

        if [ "$runtime_status" -eq 0 ] && printf '%s\n' "$runtime_names" | grep -Eq "$name_regex"; then
            export EXISTING_INSTANCE="true"
            export INSTANCE_TYPE="containers"
            printf '%s\n' "[info] Existing OVOS instance detected via ${runtime_label} containers" &>>"$LOG_FILE"
            return 0
        fi
    fi

    if [ "$runtime_status" -ne 0 ]; then
        # The CLI is installed but the daemon did not answer, so this runtime
        # could still be hosting an instance we are unable to see. Remember it
        # so detect_existing_instance() can warn instead of reporting nothing.
        if [ -n "${CONTAINER_RUNTIME_PROBE_FAILED:-}" ]; then
            CONTAINER_RUNTIME_PROBE_FAILED="${CONTAINER_RUNTIME_PROBE_FAILED} and ${runtime_label}"
        else
            CONTAINER_RUNTIME_PROBE_FAILED="${runtime_label}"
        fi
        export CONTAINER_RUNTIME_PROBE_FAILED
        printf '%s\n' "[info] ${runtime_label} detected but daemon unavailable (${runtime_cmd} ps exit ${runtime_status})" &>>"$LOG_FILE"
    fi

    return 1
}

# Standalone installations ask before uploading ovos-installer.log.
# Wizard launchers can explicitly enable automatic reporting below.
function ask_optin() {
    # If not running interactively, assume NO to avoid hanging CI/CD pipelines
    if [ ! -t 0 ] && [ "${OVOS_INSTALLER_ASSUME_INTERACTIVE:-}" != "true" ]; then
        return 1
    fi

    while true; do
        read -rp "Upload the log on ${PASTE_URL} website? (yes/no) " yn || return 1
        case $yn in
        [Yy]*)
            return 0
            ;;
        [Nn]*)
            return 1
            ;;
        *) printf '%s\n' "Please answer (y)es or (n)o." ;;
        esac
    done
}

# Upload the installer log to the paste service and return the URL (empty on failure).
function upload_logs() {
    local debug_url=""
    local upload_log_path="$LOG_FILE"
    local temp_log=""
    local max_upload_bytes="${OVOS_INSTALLER_LOG_UPLOAD_MAX:-1500000}"
    local log_size=0
    local tmpdir="${TMPDIR:-/tmp}"

    if [ ! -f "$LOG_FILE" ]; then
        unset OVOS_INSTALLER_LOG_TRUNCATED OVOS_INSTALLER_LOG_TRUNCATED_BYTES
        echo ""
        return 1
    fi

    log_size=$(wc -c <"$LOG_FILE" 2>/dev/null || echo 0)
    if [ "${log_size:-0}" -gt "$max_upload_bytes" ]; then
        if temp_log="$(mktemp "${tmpdir%/}/ovos-installer-log.XXXXXX" 2>/dev/null)"; then
            if tail -c "$max_upload_bytes" "$LOG_FILE" >"$temp_log" 2>/dev/null; then
                upload_log_path="$temp_log"
                export OVOS_INSTALLER_LOG_TRUNCATED="true"
                export OVOS_INSTALLER_LOG_TRUNCATED_BYTES="$max_upload_bytes"
            else
                rm -f "$temp_log"
                temp_log=""
                upload_log_path="$LOG_FILE"
                unset OVOS_INSTALLER_LOG_TRUNCATED OVOS_INSTALLER_LOG_TRUNCATED_BYTES
            fi
        else
            temp_log=""
            upload_log_path="$LOG_FILE"
            unset OVOS_INSTALLER_LOG_TRUNCATED OVOS_INSTALLER_LOG_TRUNCATED_BYTES
        fi
    else
        unset OVOS_INSTALLER_LOG_TRUNCATED OVOS_INSTALLER_LOG_TRUNCATED_BYTES
    fi

    if command -v curl >/dev/null 2>&1; then
        debug_url="$(curl -sSf -m 20 -F "content=<${upload_log_path}" "${PASTE_URL}/api/" 2>/dev/null || true)"
        if [ -z "$debug_url" ]; then
            debug_url="$(curl -sSf -m 20 -F "content=@${upload_log_path}" "${PASTE_URL}/api/" 2>/dev/null || true)"
        fi
        if [ -z "$debug_url" ]; then
            # Retry without certificate verification to tolerate self-signed paste endpoints
            debug_url="$(curl -sSkf -m 20 -F "content=<${upload_log_path}" "${PASTE_URL}/api/" 2>/dev/null || true)"
        fi
        if [ -z "$debug_url" ]; then
            debug_url="$(curl -sSkf -m 20 -F "content=@${upload_log_path}" "${PASTE_URL}/api/" 2>/dev/null || true)"
        fi
    fi

    if [ -z "$debug_url" ] && command -v python3 >/dev/null 2>&1; then
        debug_url="$(UPLOAD_LOG_FILE="${upload_log_path}" python3 - <<'PY' 2>/dev/null || true
import os
import uuid
import urllib.request

paste_url = os.environ.get("PASTE_URL", "")
log_file = os.environ.get("UPLOAD_LOG_FILE", os.environ.get("LOG_FILE", ""))
if not paste_url or not log_file or not os.path.isfile(log_file):
    raise SystemExit(0)

boundary = uuid.uuid4().hex
with open(log_file, "rb") as fh:
    body = b"\r\n".join(
        [
            b"--" + boundary.encode(),
            b'Content-Disposition: form-data; name="content"',
            b"Content-Type: text/plain",
            b"",
            fh.read(),
            b"--" + boundary.encode() + b"--",
            b"",
        ]
    )

req = urllib.request.Request(
    paste_url.rstrip("/") + "/api/",
    data=body,
    headers={"Content-Type": f"multipart/form-data; boundary={boundary}"},
)
with urllib.request.urlopen(req, timeout=20) as resp:
    print(resp.read().decode("utf-8", "ignore"))
PY
)"
    fi

    if [ -n "$temp_log" ]; then
        rm -f "$temp_log"
    fi

    echo "$debug_url"
}

# Automatic reports use only the fresh run log, including the Ansible output
# already captured by setup.sh. A sanitizer failure never falls back to raw logs.
function upload_wizard_logs() (
    # Error reporting immediately precedes exit; never trace secret assignments.
    case "$-" in *x*) set +x ;; esac
    automatic_error_report_enabled || return 1
    [ "${OVOS_INSTALLER_CURRENT_LOG:-}" = "true" ] || return 1
    [ -f "$LOG_FILE" ] || return 1
    local report_file="" report_url report_limit
    # Keep cleanup local to this upload without replacing the installer's traps.
    trap '[ -z "$report_file" ] || rm -f -- "$report_file"' EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    trap 'exit 129' HUP
    report_limit="${OVOS_INSTALLER_LOG_UPLOAD_MAX:-1500000}"
    report_file="$(mktemp "${TMPDIR:-/tmp}/ovos-wizard-report.XXXXXX")" || return 1
    if ! chmod 0600 "$report_file" || ! \
        HOMEASSISTANT_API_KEY="${report_homeassistant_api_key:-${HOMEASSISTANT_API_KEY:-}}" \
        LLM_API_KEY="${report_llm_api_key:-${LLM_API_KEY:-}}" \
        SATELLITE_KEY="${report_satellite_key:-${SATELLITE_KEY:-}}" \
        SATELLITE_PASSWORD="${report_satellite_password:-${SATELLITE_PASSWORD:-}}" \
        python3 scripts/sanitize_error_log.py "$LOG_FILE" "$report_limit" >"$report_file"; then
        return 1
    fi
    # -q must be first to ignore curlrc; no redirects, TLS bypass or raw fallback.
    report_url="$(curl -q -sSf --proto '=https' --connect-timeout 10 -m 20 \
        -F "content=<${report_file}" 'https://paste.uoi.io/api/' 2>/dev/null)" || report_url=""
    [[ "$report_url" =~ ^https://paste\.uoi\.io/[A-Za-z0-9_-]{1,128}/?$ ]] || return 1
    printf '%s\n' "$report_url"
)

# Automatic uploads are enabled only by an explicit wizard launch contract.
# A zero-byte write verifies that FD 3 is writable without changing its receipt.
# A missing Python runtime or descriptor prevents the automatic upload.
function automatic_error_report_enabled() {
    [ "${OVOS_INSTALLER_AUTO_REPORT:-}" = "1" ] || return 1
    [ "${OVOS_INSTALLER_REPORT_FD:-}" = "3" ] || return 1
    command -v python3 >/dev/null 2>&1 || return 1
    python3 -c 'import os; os.write(3, b"")' 2>/dev/null
}

# Report only an authorized paste URL to an optional launcher-owned FD.
# The installer never opens a caller-provided path or sends logs to the launcher.
function report_upload_url() {
    [ "${OVOS_INSTALLER_REPORT_FD:-}" = "3" ] || return 0
    local report_url="${1:-}"
    [[ "$report_url" =~ ^https://paste\.uoi\.io/[A-Za-z0-9_-]{1,128}/?$ ]] || return 0
    # A missing/closed reader must not replace the installation's failure code.
    (printf '%s\n' "$report_url" >&3) 2>/dev/null || true
}

# The function exits the installer when trap detects ERR as signal.
# This is mainly used in setup.sh to handle errors during the functions
# execution.
function on_error() {
    log_error "[$fail_format]"
    local upload_optin="false"
    local automatic_report="false"
    if [ "${OVOS_INSTALLER_AUTO_REPORT:-}" = "1" ] && [ "${OVOS_INSTALLER_REPORT_FD:-}" = "3" ]; then
        automatic_report="true"
        upload_optin="true"
    elif ask_optin; then
        upload_optin="true"
    fi
    if [ "$automatic_report" != "true" ] && [ -n "${ANSIBLE_LOG_FILE:-}" ] && [ -f "$ANSIBLE_LOG_FILE" ]; then
        cat "$ANSIBLE_LOG_FILE" >>"$LOG_FILE"
    fi
    if [ "$upload_optin" = "true" ]; then
        if [ "$automatic_report" = "true" ]; then
            debug_url="$(upload_wizard_logs 2>/dev/null || true)"
        else
            debug_url="$(upload_logs || true)"
        fi
        report_upload_url "$debug_url"
    else
        debug_url=""
    fi
    printf '\n%s\n' "${STATUS_MARK} Unable to finalize the process, please check $LOG_FILE for more details."
    if [ -n "${debug_url:-}" ]; then
        printf '%s\n' "${STATUS_MARK} Please share this URL with us $debug_url"
        if [ "${OVOS_INSTALLER_LOG_TRUNCATED:-}" = "true" ]; then
            printf '%s\n' "${STATUS_MARK} Note: log upload truncated to the last ${OVOS_INSTALLER_LOG_TRUNCATED_BYTES} bytes."
        fi
    else
        if [ "$upload_optin" != "true" ]; then
            printf '%s\n' "${STATUS_MARK} Log upload skipped (no consent or non-interactive session). Please attach $LOG_FILE."
        else
            printf '%s\n' "${STATUS_MARK} Failed to upload logs automatically. Please attach $LOG_FILE."
            if command -v curl >/dev/null 2>&1; then
                printf '%s\n' "${STATUS_MARK} Manual upload: curl -F \"content=@${LOG_FILE}\" ${PASTE_URL}/api/"
            fi
        fi
    fi
    exit "${EXIT_FAILURE}"
}

# Delete installer log file if existing from previous run.
# This file will be deleted at each execution of the installer.
function delete_log() {
    OVOS_INSTALLER_CURRENT_LOG="false"
    if [ -f "$LOG_FILE" ]; then
        rm -f "$LOG_FILE" || return 1
    fi
    OVOS_INSTALLER_CURRENT_LOG="true"
}

# Detect information about the user running the installer.
# Installer must be executed with super privileges but either
# "root" or "sudo" can run this script, we need to know whom.
function detect_user() {
    if [ "${USER_ID:-$(id -u)}" -ne 0 ]; then
        log_error "[$fail_format] This script must be run as root (not recommended) or with sudo"
        exit "${EXIT_PERMISSION_DENIED}"
    fi

    if [ -n "${SUDO_USER:-}" ]; then
        export RUN_AS="${SUDO_USER}"
        export RUN_AS_UID="${SUDO_UID:-$(id -u "${SUDO_USER}")}"
    else
        if [ -t 0 ] || [ "${OVOS_INSTALLER_ASSUME_INTERACTIVE:-}" == "true" ]; then
            while true; do
                printf '%s\n' "Best practices don't recommend running the installer as root user!"
                read -rp "Do you really want to continue as you will be on your own? (yes/no) " yn
                case "${yn}" in
                [Yy]*)
                    break
                    ;;
                [Nn]*)
                    printf '\n%s\n' "Smart choice! Exiting the installer..."
                    exit 1
                    ;;
                *) printf '%s\n' "Please answer (y)es or (n)o." ;;
                esac
            done
        else
            printf '%s\n' "Non-interactive mode detected. Exiting as root user is not recommended."
            exit "${EXIT_PERMISSION_DENIED}"
        fi
        export RUN_AS="${USER}"
        export RUN_AS_UID="${EUID}"
    fi

    export RUN_AS_GROUP
    RUN_AS_GROUP="$(id -ng "$RUN_AS" 2>>"$LOG_FILE" || echo "$RUN_AS")"

    if command -v getent &>>"$LOG_FILE"; then
        RUN_AS_HOME="$(getent passwd "$RUN_AS" 2>>"$LOG_FILE" | awk -F: '{print $6}' | head -n 1 || true)"
    fi
    if [ -z "${RUN_AS_HOME:-}" ] && [ "$(uname -s 2>>"$LOG_FILE" || true)" == "Darwin" ] && command -v dscl &>>"$LOG_FILE"; then
        RUN_AS_HOME="$(dscl . -read "/Users/${RUN_AS}" NFSHomeDirectory 2>>"$LOG_FILE" | awk '/NFSHomeDirectory:/ {print $2}' | head -n 1 || true)"
    fi
    if [ -z "${RUN_AS_HOME:-}" ]; then
        # Fallback if getent is missing or doesn't know about the user.
        # Parse /etc/passwd directly rather than relying on eval/tilde expansion.
        RUN_AS_HOME="$(awk -F: -v u="$RUN_AS" '$1 == u { print $6; exit }' /etc/passwd 2>>"$LOG_FILE" || true)"
    fi
    if [ -z "${RUN_AS_HOME:-}" ]; then
        log_error "[$fail_format]"
        log_error "Unable to determine home directory for user '$RUN_AS'."
        printf '%s\n' "Unable to determine home directory for user '$RUN_AS'." >>"$LOG_FILE"
        exit "${EXIT_MISSING_DEPENDENCY}"
    fi

    export RUN_AS_HOME
    export VENV_PATH="${RUN_AS_HOME}/.venvs/${INSTALLER_VENV_NAME}"
}

# Detect which sound server is running (if running), PulseAudio or PipeWire.
# If PulseAudio is running, the function checks how the PulseAudio
# service is started, whether via PulseAudio itself or via pipewire-pulse.
#
# This function sets the following environment variables:
#   - PULSE_SERVER: Path to PulseAudio socket if detected
#   - PULSE_COOKIE: Path to PulseAudio cookie if detected
#   - SOUND_SERVER: Name of detected sound server or "N/A"
#
# Dependencies:
#   - RUN_AS_UID: Must be set by detect_user()
#   - RUN_AS_HOME: Must be set by detect_user()
#
# Returns:
#   Always succeeds, sets SOUND_SERVER to "N/A" if no server detected
function detect_sound() {
    printf '%s' "${STATUS_MARK} Detecting sound server... "
    local python_detection
    # Use the Python helper to reliably detect the server name
    if [ -f "utils/detect_sound.py" ] && command -v python3 &>>"$LOG_FILE"; then
        python_detection=$(python3 utils/detect_sound.py "${RUN_AS:-}")
    else
        python_detection="N/A"
    fi

    if [[ "$python_detection" == "PulseAudio" ]] || [[ "$python_detection" == "PipeWire" ]] || [[ "$python_detection" == "CoreAudio" ]]; then
        export SOUND_SERVER="$python_detection"

        # Set PULSE_SERVER variables for ansible/pactl usage on Pulse/ PipeWire stacks.
        if [[ "$python_detection" == "PulseAudio" ]] || [[ "$python_detection" == "PipeWire" ]]; then
            if [ -S "/run/user/${RUN_AS_UID}/pulse/native" ] && [ ! -S "$PULSE_SOCKET_WSL2" ]; then
                export PULSE_SERVER="/run/user/${RUN_AS_UID}/pulse/native"
                export PULSE_COOKIE="${RUN_AS_HOME}/.config/pulse/cookie"
            elif [ -S "$PULSE_SOCKET_WSL2" ]; then
                export PULSE_SERVER="$PULSE_SOCKET_WSL2"
            fi
        fi
    else
        export SOUND_SERVER="N/A"
    fi
    echo -e "[$done_format]"
}

# Check for specific CPU instruction set in order to leverage TensorFlow
# and/or ONNXruntime. On Linux this reads /proc/cpuinfo and on macOS this
# reads sysctl CPU feature flags. The exported variable is used within the
# Ansible playbook to disable certain wake words and VAD plugins requiring
# these features if AVX2/SIMD support is not detected.
function detect_cpu_instructions() {
    printf '%s' "${STATUS_MARK} Detecting AVX2/SIMD support... "
    local cpu_capabilities=""
    local machine_arch=""
    case "$(uname -s 2>>"$LOG_FILE" || true)" in
    Darwin)
        machine_arch="$(uname -m 2>>"$LOG_FILE" || true)"
        cpu_capabilities="$(sysctl -n machdep.cpu.features 2>>"$LOG_FILE" || true)"
        if [ "$machine_arch" = "x86_64" ] && sysctl -n machdep.cpu.leaf7_features &>>"$LOG_FILE"; then
            cpu_capabilities="${cpu_capabilities} $(sysctl -n machdep.cpu.leaf7_features 2>>"$LOG_FILE" || true)"
        fi
        if [ "$(sysctl -n hw.optional.neon 2>>"$LOG_FILE" || echo 0)" == "1" ]; then
            cpu_capabilities="${cpu_capabilities} neon"
        fi
        ;;
    *)
        if [ -r /proc/cpuinfo ]; then
            cpu_capabilities="$(< /proc/cpuinfo)"
        fi
        ;;
    esac

    if grep -q -i -E "avx2|simd|asimd|neon" <<<"$cpu_capabilities"; then
        export CPU_IS_CAPABLE="true"
    else
        export CPU_IS_CAPABLE="false"
    fi
    echo -e "[$done_format]"
}

# Look for existing or partial instance of Open Voice OS.
# First Docker and Podman will be checked for ovos-* and/or hivemind-*
# containers, if nothing was found then the function will check for
# the Python virtual environment.
function detect_existing_instance() {
    printf '%s' "${STATUS_MARK} Checking for existing instance... "
    export EXISTING_INSTANCE="false"
    unset INSTANCE_TYPE || true
    export CONTAINER_RUNTIME_PROBE_FAILED=""
    local current_system
    current_system="$(uname -s 2>>"$LOG_FILE" || true)"
    local skip_container_runtime_checks="false"

    # Containers are intentionally hidden on macOS in the TUI flow. Avoid
    # probing Docker/Podman there to prevent noisy daemon/socket errors from
    # unrelated local Docker Desktop state.
    if [ "$current_system" == "Darwin" ]; then
        skip_container_runtime_checks="true"
    fi

    # Containers: detect by compose project first, see
    # container_runtime_has_ovos_instance(). This list is only the fallback for
    # containers started outside compose, so it stays exact. A prefix match
    # here reports every unrelated ovos-* image as a deployed instance.
    local name_regex='^(ovos_cli|hivemind_cli|ovos_core|ovos_messagebus)$'

    if [ "$skip_container_runtime_checks" != "true" ]; then
        if container_runtime_has_ovos_instance docker "Docker" "$name_regex"; then
            echo -e "[$done_format]"
            return 0
        fi
    fi

    if [ "${EXISTING_INSTANCE}" != "true" ] && [ "$skip_container_runtime_checks" != "true" ]; then
        if container_runtime_has_ovos_instance podman "Podman" "$name_regex"; then
            echo -e "[$done_format]"
            return 0
        fi
    fi

    # Virtualenv: don't treat a bare directory as an OVOS install (avoids false
    # positives if the user happens to have an unrelated venv named "ovos").
    local venv_dir="${RUN_AS_HOME}/.venvs/ovos"
    if [ "${EXISTING_INSTANCE}" != "true" ] && [ -d "$venv_dir" ] && [ -f "$venv_dir/pyvenv.cfg" ] && [ -d "$venv_dir/bin" ]; then
        local -a markers=(
            ovos-core
            ovos-messagebus
            ovos_PHAL
            ovos-audio
            ovos-dinkum-listener
            hivemind-core
            hivemind-voice-sat
        )
        local marker
        for marker in "${markers[@]}"; do
            if [ -x "$venv_dir/bin/$marker" ]; then
                export EXISTING_INSTANCE="true"
                export INSTANCE_TYPE="virtualenv"
                printf '%s\n' "[info] Existing OVOS instance detected via virtualenv at $venv_dir" &>>"$LOG_FILE"
                break
            fi
        done
    fi
    echo -e "[$done_format]"

    # A runtime we could not query may still hold an instance. Staying silent
    # here is how an install ends up layered on top of an existing one.
    if [ -n "${CONTAINER_RUNTIME_PROBE_FAILED:-}" ]; then
        log_warn "${WARNING_MARK} Unable to query ${CONTAINER_RUNTIME_PROBE_FAILED} for existing Open Voice OS containers."
        log_warn "  An existing container instance cannot be detected while the daemon is unreachable, see ${LOG_FILE} for details."
    fi
}

# Check is a display server is running such as X or Wayland
# This function only works with systemd as it leveraged loginctl
# to retrieve the session type.
function detect_display() {
    printf '%s' "${STATUS_MARK} Detecting display server... "
    export DISPLAY_SERVER="N/A"

    if [ -f "utils/detect_display.py" ] && command -v python3 &>>"$LOG_FILE"; then
        DISPLAY_SERVER="$(python3 utils/detect_display.py "$RUN_AS")"
    else
        # Fallback if script missing (should not happen)
        DISPLAY_SERVER="N/A"
    fi
    export DISPLAY_SERVER
    echo -e "[$done_format]"
}

# Parse /sys/firmware/devicetree/base/model file if it exists and check
# for "raspberrypi" string.
function is_raspberrypi_soc() {
    printf '%s' "${STATUS_MARK} Checking for Raspberry Pi board... "
    RASPBERRYPI_MODEL="N/A"
    if [ -f "$DT_FILE" ]; then
        if grep -q -i raspberry "$DT_FILE"; then
            RASPBERRYPI_MODEL="$(tr -d '\0' <"$DT_FILE")"

            # Disable wlan0 power management to avoid potential network
            # connectivity issue during the installation process. This is
            # properly handled by Ansible during the playbook execution.
            if command -v iw &>>"$LOG_FILE"; then
                iw "$WLAN_INTERFACE" set power_save off
            fi
        fi
    fi
    export RASPBERRYPI_MODEL
    echo -e "[$done_format]"
}

# Backward-compatible alias kept for existing tests/callers using the typo.
function is_raspeberrypi_soc() {
    is_raspberrypi_soc "$@"
}

# Detect host hardware model.
#
# On macOS this reads hw.model (for example "Mac14,7"), while on other
# platforms it defaults to "N/A". The value is consumed by the TUI detection
# screen and passed to Ansible for telemetry fallback.
#
# Returns:
#   Always succeeds and exports HARDWARE_MODEL.
function detect_hardware_model() {
    printf '%s' "${STATUS_MARK} Detecting hardware model... "
    local kernel_name=""
    local model=""

    kernel_name="$(uname -s 2>>"$LOG_FILE" || true)"
    case "$kernel_name" in
    Darwin)
        if command -v sysctl &>>"$LOG_FILE"; then
            model="$(sysctl -n hw.model 2>>"$LOG_FILE" || true)"
        fi
        ;;
    *)
        model=""
        ;;
    esac

    if [ -n "${model:-}" ]; then
        HARDWARE_MODEL="$model"
    else
        HARDWARE_MODEL="N/A"
    fi
    export HARDWARE_MODEL
    echo -e "[$done_format]"
}

# Retrieve operating system information and default Python version. Linux
# distribution metadata is loaded from /etc/os-release, while macOS metadata
# is loaded via sw_vers. This is used to display information to the user
# about the platform where the installer is running on and where OVOS is
# going to be installed.
function get_os_information() {
    printf '%s' "${STATUS_MARK} Retrieving OS information... "
    local kernel_name=""
    ARCH="$(uname -m 2>>"$LOG_FILE" || true)"
    KERNEL="$(uname -r 2>>"$LOG_FILE" || true)"
    if command -v python3 &>>"$LOG_FILE"; then
        PYTHON="$(python3 -c 'import sys; print(".".join(map(str, sys.version_info[0:2])))' 2>>"$LOG_FILE" || true)"
    else
        PYTHON=""
    fi
    kernel_name="$(uname -s 2>>"$LOG_FILE" || true)"

    case "$kernel_name" in
    Darwin)
        DISTRO_NAME="macos"
        DISTRO_VERSION_ID="$(sw_vers -productVersion 2>>"$LOG_FILE" || true)"
        DISTRO_VERSION="macOS"
        if [ -n "$DISTRO_VERSION_ID" ]; then
            DISTRO_VERSION="${DISTRO_VERSION} ${DISTRO_VERSION_ID}"
        fi
        DISTRO_LABEL="${DISTRO_VERSION}"
        ;;
    *)
        if [ -f "$OS_RELEASE" ]; then
            # shellcheck source=/etc/os-release
            source "$OS_RELEASE"
            DISTRO_NAME="${ID:-unknown}"
            DISTRO_VERSION_ID="${VERSION_ID:-}"
            DISTRO_VERSION="${VERSION:-}"
        else
            DISTRO_NAME="${kernel_name:-unknown}"
            DISTRO_VERSION_ID=""
            DISTRO_VERSION=""
        fi
        if [ -n "$DISTRO_VERSION" ]; then
            DISTRO_LABEL="${DISTRO_NAME^} ${DISTRO_VERSION}"
        else
            DISTRO_LABEL="${DISTRO_NAME^}"
        fi
        ;;
    esac

    export DISTRO_NAME DISTRO_VERSION_ID DISTRO_VERSION DISTRO_LABEL ARCH KERNEL PYTHON

    # For debug purpose only
    echo ["$ARCH", "$KERNEL", "$PYTHON", "$DISTRO_NAME", "$DISTRO_VERSION_ID", "$DISTRO_LABEL"] >>"$LOG_FILE"
    echo -e "[$done_format]"
}

# The Python uv puts in the user's ~/.local for the OVOS virtualenv belongs to the
# install, and the uninstall removes it. An installer virtualenv built on it loses
# its own interpreter halfway through that uninstall. macOS is where it happens:
# sudo keeps the user's PATH there, ~/.local/bin included. sys.base_prefix sees
# through the links on the way.
function python_belongs_to_the_install() {
    local python_cmd="$1"
    local base_prefix=""
    [ -n "${RUN_AS_HOME:-}" ] || return 1
    base_prefix="$("$python_cmd" -c 'import sys; print(sys.base_prefix)' 2>>"$LOG_FILE")" || return 1
    case "${base_prefix}/" in
    "${RUN_AS_HOME}/.local/"*) return 0 ;;
    esac
    return 1
}

# Validate the requested Python version before creating the virtualenv.
function check_python_compatibility() {
    printf '%s' "${STATUS_MARK} Validating Python version... "
    local python_version=""
    local python_cmd="python3"
    local requested_python=""
    local requested_python_cmd=""

    if [ -n "${OVOS_VENV_PYTHON:-}" ]; then
        requested_python="${OVOS_VENV_PYTHON}"
        if [[ "${requested_python}" =~ ^[0-9]+\.[0-9]+$ ]]; then
            python_version="${requested_python}"
            requested_python_cmd="python${requested_python}"
            if command -v "${requested_python_cmd}" &>>"$LOG_FILE" &&
                ! python_belongs_to_the_install "${requested_python_cmd}"; then
                python_cmd="${requested_python_cmd}"
            fi
        elif [[ "${requested_python}" =~ ^python([0-9]+\.[0-9]+)$ ]]; then
            python_cmd="${requested_python}"
            if [ -x "${python_cmd}" ] || command -v "${python_cmd}" &>>"$LOG_FILE"; then
                python_version="$("${python_cmd}" -c 'import sys; print(".".join(map(str, sys.version_info[0:2])))' 2>>"$LOG_FILE")"
            else
                python_version="${requested_python#python}"
            fi
        elif [ -x "${requested_python}" ]; then
            python_cmd="${requested_python}"
            python_version="$("$python_cmd" -c 'import sys; print(".".join(map(str, sys.version_info[0:2])))' 2>>"$LOG_FILE")"
        elif command -v "${requested_python}" &>>"$LOG_FILE"; then
            python_cmd="${requested_python}"
            python_version="$("$python_cmd" -c 'import sys; print(".".join(map(str, sys.version_info[0:2])))' 2>>"$LOG_FILE")"
        fi
    else
        python_version="${PYTHON:-}"
        if [ -z "$python_version" ]; then
            python_version="$(python3 -c 'import sys; print(".".join(map(str, sys.version_info[0:2])))' 2>>"$LOG_FILE")"
        fi
    fi

    if [ -z "$python_version" ]; then
        echo -e "[$fail_format]"
        if [ -n "${OVOS_VENV_PYTHON:-}" ]; then
            echo "Unable to determine the Python version for ${requested_python}." | tee -a "$LOG_FILE"
        else
            echo "Unable to determine the default Python version." | tee -a "$LOG_FILE"
        fi
        exit "${EXIT_MISSING_DEPENDENCY}"
    fi

    export PYTHON="$python_version"
    export PYTHON_CMD="$python_cmd"
    echo -e "[$done_format]"
}

# Install packages for Debian-based distributions
function install_debian_packages() {
    local extra_packages=("$@")
    UPDATE=1 run_with_errexit_guard apt_ensure python3 python3-dev python3-pip python3-venv libffi-dev whiptail expect jq "${extra_packages[@]}" &>>"$LOG_FILE"
    return $?
}

# Install packages for Fedora-based distributions
function install_fedora_packages() {
    local extra_packages=("$@")
    run_with_errexit_guard dnf install -y python3 python3-devel python3-pip python3-virtualenv python3-libdnf5 libffi-devel newt expect jq "${extra_packages[@]}" &>>"$LOG_FILE"
    return $?
}

# Install packages for Red Hat-based distributions
function install_rhel_packages() {
    local extra_packages=("$@")
    run_with_errexit_guard dnf install -y python3 python3-devel python3-pip libffi-devel newt expect jq "${extra_packages[@]}" &>>"$LOG_FILE"
    return $?
}

# Install packages for openSUSE distributions
function install_opensuse_packages() {
    local extra_packages=("$@")
    run_with_errexit_guard zypper install --no-recommends -y python3 python3-devel python3-pip python3-rpm libffi-devel newt expect jq "${extra_packages[@]}" &>>"$LOG_FILE"
    return $?
}

# Install packages for Arch-based distributions
function install_arch_packages() {
    local extra_packages=("$@")
    run_with_errexit_guard pacman -Sy --noconfirm python python-pip python-virtualenv libffi libnewt expect jq "${extra_packages[@]}" &>>"$LOG_FILE"
    return $?
}

# Run a command as the installer target user.
#
# This helper is mainly used on macOS where Homebrew refuses root execution.
# If the current user already matches RUN_AS, the command is executed directly.
# Otherwise it is executed through sudo as RUN_AS.
#
# Args:
#   - Command and arguments to execute
#
# Dependencies:
#   - RUN_AS: Must be set by detect_user()
#
# Returns:
#   - Command exit status
function run_as_target_user() {
    if [ "$(id -un 2>>"$LOG_FILE" || true)" == "$RUN_AS" ]; then
        "$@"
        return $?
    fi
    if ! command -v sudo &>>"$LOG_FILE"; then
        echo "sudo command not found; unable to run command as ${RUN_AS}." &>>"$LOG_FILE"
        return 1
    fi
    sudo -H -u "$RUN_AS" "$@"
}

# Resolve the Homebrew binary path.
#
# This helper first checks PATH, then standard Homebrew prefixes used on
# Apple Silicon and Intel macOS hosts.
#
# Returns:
#   - 0 and prints brew binary path on success
#   - 1 if brew was not found
function resolve_brew_binary() {
    if command -v brew &>>"$LOG_FILE"; then
        command -v brew
        return 0
    fi
    if [ -x "/opt/homebrew/bin/brew" ]; then
        printf '%s\n' "/opt/homebrew/bin/brew"
        return 0
    fi
    if [ -x "/usr/local/bin/brew" ]; then
        printf '%s\n' "/usr/local/bin/brew"
        return 0
    fi
    return 1
}

# Ensure Xcode Command Line Tools are available on macOS.
#
# Some Python dependencies installed by the OVOS playbook compile native
# extensions and require clang/SDK headers provided by Command Line Tools.
#
# Returns:
#   - 0 when xcode-select reports a configured developer tools path
#   - 1 when Command Line Tools are missing
function ensure_macos_command_line_tools() {
    if ! command -v xcode-select &>>"$LOG_FILE"; then
        echo "xcode-select command not found; Xcode Command Line Tools are required on macOS." | tee -a "$LOG_FILE"
        return 1
    fi
    if ! xcode-select -p &>>"$LOG_FILE"; then
        echo "Xcode Command Line Tools are required on macOS. Run 'xcode-select --install' and rerun the installer." | tee -a "$LOG_FILE"
        return 1
    fi
    return 0
}

# Install required installer packages on macOS using Homebrew.
#
# This function checks formula presence first and only installs missing ones.
# Homebrew actions are always executed as RUN_AS via run_as_target_user().
#
# Dependencies:
#   - RUN_AS: Must be set by detect_user()
#   - LOG_FILE: Installer log path
#
# Returns:
#   - 0 when package requirements are satisfied
#   - 1 when Homebrew is missing, RUN_AS is root, or install fails
function install_macos_packages() {
    local brew_bin=""
    local brew_dir=""
    local install_rc=0
    local package
    local missing_packages=()
    local macos_packages=(python jq expect newt)

    if [ "${RUN_AS:-root}" == "root" ]; then
        echo "Homebrew package installation requires running the installer with sudo from a non-root account." &>>"$LOG_FILE"
        return 1
    fi

    if ! ensure_macos_command_line_tools; then
        return 1
    fi

    if ! brew_bin="$(resolve_brew_binary)"; then
        echo "Homebrew is required on macOS. Install it from https://brew.sh/ and rerun the installer." | tee -a "$LOG_FILE"
        return 1
    fi

    brew_dir="$(dirname "$brew_bin")"
    export PATH="${brew_dir}:$PATH"

    for package in "${macos_packages[@]}"; do
        if ! run_as_target_user env HOMEBREW_NO_AUTO_UPDATE=1 "$brew_bin" list --formula "$package" &>>"$LOG_FILE"; then
            missing_packages+=("$package")
        fi
    done

    if [ "${#missing_packages[@]}" -gt 0 ]; then
        run_as_target_user env HOMEBREW_NO_AUTO_UPDATE=1 "$brew_bin" install "${missing_packages[@]}" &>>"$LOG_FILE"
        install_rc=$?
        if [ "$install_rc" -ne 0 ]; then
            echo "Homebrew package installation failed for: ${missing_packages[*]}" | tee -a "$LOG_FILE"
            return "$install_rc"
        fi
    fi

    return 0
}

# Install packages required by the installer based on retrieved information
# from get_os_information() function. If the operating system is not supported then
# the installer will exit with a message.
#
# This function validates that required environment variables are set and
# delegates package installation to distro-specific functions.
#
# Dependencies:
#   - DISTRO_NAME: Must be set by get_os_information()
#   - RASPBERRYPI_MODEL: Optional, set by is_raspberrypi_soc()
#
# Returns:
#   0 on success, exits with EXIT_OS_NOT_SUPPORTED for unsupported distros
function required_packages() {
    # Input validation
    if [ -z "${DISTRO_NAME:-}" ]; then
        echo "Error: DISTRO_NAME is not set. Run get_os_information() first." >&2
        exit "${EXIT_MISSING_DEPENDENCY}"
    fi

    printf '%s' "${STATUS_MARK} Validating installer package requirements... "
    # Add extra packages if a Raspberry Pi board is detected
    local extra_packages=()
    if [ "${RASPBERRYPI_MODEL:-N/A}" != "N/A" ]; then
        extra_packages+=("i2c-tools")
        extra_packages+=("iw")
        # The avrdude bundle used for Mark 1 detection links against hidapi,
        # libftdi and, in the libgpiod3 flavour, libusb-0.1. None of them can be
        # counted on, and they are named differently on every family.
        case "${DISTRO_NAME}" in
        debian | ubuntu | raspbian | linuxmint | zorin | neon | pop | elementary)
            extra_packages+=("libhidapi-libusb0")
            extra_packages+=("libusb-0.1-4")
            extra_packages+=("libftdi1-2")
            ;;
        fedora | almalinux | rocky | centos)
            extra_packages+=("hidapi")
            extra_packages+=("libusb-compat-0.1")
            # only EPEL has libftdi on Enterprise Linux, and it is not enabled yet
            if [ "$DISTRO_NAME" == "fedora" ]; then
                extra_packages+=("libftdi")
            fi
            ;;
        opensuse-tumbleweed | opensuse-leap | opensuse-slowroll)
            extra_packages+=("libhidapi-libusb0")
            extra_packages+=("libusb-0_1-4")
            extra_packages+=("libftdi1-2")
            ;;
        arch | manjaro | endeavouros | cachyos)
            extra_packages+=("hidapi")
            extra_packages+=("libusb-compat")
            extra_packages+=("libftdi")
            ;;
        esac
    fi
    local install_status=0

    case "${DISTRO_NAME}" in
    macos)
        run_with_errexit_guard install_macos_packages
        install_status=$?
        ;;
    debian | ubuntu | raspbian | linuxmint | zorin | neon | pop | elementary)
        run_with_errexit_guard install_debian_packages "${extra_packages[@]}"
        install_status=$?
        ;;
    fedora)
        run_with_errexit_guard install_fedora_packages "${extra_packages[@]}"
        install_status=$?
        ;;
    almalinux | rocky | centos)
        run_with_errexit_guard install_rhel_packages "${extra_packages[@]}"
        install_status=$?
        ;;
    opensuse-tumbleweed | opensuse-leap | opensuse-slowroll)
        run_with_errexit_guard install_opensuse_packages "${extra_packages[@]}"
        install_status=$?
        ;;
    arch | manjaro | endeavouros | cachyos)
        run_with_errexit_guard install_arch_packages "${extra_packages[@]}"
        install_status=$?
        ;;
    *)
        echo -e "[$fail_format]"
        echo "Operating system not supported." | tee -a "${LOG_FILE}"
        exit "${EXIT_OS_NOT_SUPPORTED}"
        ;;
    esac

    if [ "$install_status" -ne 0 ]; then
        echo -e "[$fail_format]"
        echo "Package installation failed." | tee -a "${LOG_FILE}"
        exit "${EXIT_MISSING_DEPENDENCY}"
    fi

    echo -e "[$done_format]"
}

# Normalize Python version input to "major.minor".
function python_version_major_minor() {
    local version_input="$1"
    local normalized_version=""
    normalized_version="$(printf '%s\n' "$version_input" | sed -nE 's/[^0-9]*([0-9]+)\.([0-9]+).*/\1.\2/p' | head -n 1)"
    printf '%s\n' "$normalized_version"
}

# Validate whether an existing installer venv can be safely reused.
function installer_venv_is_reusable() {
    local venv_path="$1"
    local required_python="${2:-}"
    local required_python_major_minor=""
    local existing_python_major_minor=""

    [ -d "$venv_path" ] || return 1
    [ -f "$venv_path/pyvenv.cfg" ] || return 1
    [ -x "$venv_path/bin/python3" ] || return 1
    [ -f "$venv_path/bin/activate" ] || return 1

    if [ -n "$required_python" ]; then
        required_python_major_minor="$(python_version_major_minor "$required_python")"
        [ -n "$required_python_major_minor" ] || return 1
        existing_python_major_minor="$("$venv_path/bin/python3" -c 'import sys; print(f"{sys.version_info[0]}.{sys.version_info[1]}")' 2>>"$LOG_FILE" || true)"
        [ "$existing_python_major_minor" == "$required_python_major_minor" ] || return 1
    fi

    return 0
}

# Choose the uv the playbook runs, by path, and export it as OVOS_INSTALLER_UV_BIN.
#
# Found by name on the playbook's PATH it could be another one: a distribution's uv is
# never in the installer venv, and the next on that PATH is ~/.local/bin, the user's.
# The playbook runs uv as RUN_AS while setup.sh runs as root, so a uv only root can run
# (in /root/.local/bin, say) is no use to it either: then the installer venv gets its
# own, which RUN_AS can run, and the install goes on.
#
# Args:
#   - The minimum uv version
#
# Returns:
#   - 0 with OVOS_INSTALLER_UV_BIN set, 1 when RUN_AS cannot run any uv the installer has
function resolve_installer_uv() {
    local minimum_version="$1"
    local found=""
    found="$(command -v uv 2>>"$LOG_FILE" || true)"
    case "$found" in
        /*)
            if run_as_target_user "$found" --version &>>"$LOG_FILE"; then
                OVOS_INSTALLER_UV_BIN="$found"
                export OVOS_INSTALLER_UV_BIN
                return 0
            fi
            printf '%s\n' "[info] ${RUN_AS} cannot run ${found}; installing uv into the installer virtualenv" &>>"$LOG_FILE"
            ;;
        *)
            # A shell function or an exported one named uv: the playbook needs a file.
            printf '%s\n' "[info] uv is not a file the playbook can run (${found:-none}); installing uv into the installer virtualenv" &>>"$LOG_FILE"
            ;;
    esac
    run_with_errexit_guard pip3 install --no-cache-dir "uv>=${minimum_version}" &>>"$LOG_FILE" || return 1
    OVOS_INSTALLER_UV_BIN="${VENV_PATH}/bin/uv"
    export OVOS_INSTALLER_UV_BIN
    run_as_target_user "$OVOS_INSTALLER_UV_BIN" --version &>>"$LOG_FILE"
}

# Create the installer Python virtual environment and update pip and
# setuptools package.Permissions on the virtual environment are set
# to match the target user.
function create_python_venv() {
    printf '%s' "${STATUS_MARK} Creating installer Python virtualenv... "
    local reuse_cached_artifacts="${REUSE_CACHED_ARTIFACTS:-false}"
    local venv_reused="false"
    local venv_python_cmd="${PYTHON_CMD:-python3}"

    ensure_installer_tmpdir

    if [ -z "${PYTHON:-}" ] && command -v python3 &>>"$LOG_FILE"; then
        PYTHON="$(python3 -c 'import sys; print(".".join(map(str, sys.version_info[0:2])))' 2>>"$LOG_FILE" || true)"
        export PYTHON
    fi
    if [ -z "${PYTHON:-}" ]; then
        echo "Unable to determine Python version before creating virtualenv." | tee -a "$LOG_FILE"
        exit "${EXIT_MISSING_DEPENDENCY}"
    fi

    # Make sure Python version is higher than 3.8.
    if [ "$(ver "$PYTHON")" -lt "$(ver 3.9)" ]; then
        echo "python $PYTHON is not supported" &>>"$LOG_FILE"
        on_error
    fi

    # On aarch64, ignore piwheels via a temporary installer-only pip config
    # instead of mutating the host-wide /etc/pip.conf.
    if ! prepare_installer_pip_config; then
        echo -e "[$fail_format]"
        echo "Failed to prepare an installer-specific pip configuration override." | tee -a "$LOG_FILE"
        exit "${EXIT_MISSING_DEPENDENCY}"
    fi

    if [ -d "$VENV_PATH" ]; then
        if [ "$reuse_cached_artifacts" == "true" ] && installer_venv_is_reusable "$VENV_PATH" "$PYTHON"; then
            venv_reused="true"
            printf '%s\n' "[info] Reusing installer virtualenv at ${VENV_PATH}" &>>"$LOG_FILE"
        else
            # Make sure everything is clean before starting when cache reuse
            # is disabled or a stale/broken venv is detected.
            rm -rf "$VENV_PATH" &>>"$LOG_FILE"
            remove_installer_ansible_state
        fi
    fi

    if [ "$venv_reused" != "true" ]; then
        "$venv_python_cmd" -m venv "$VENV_PATH" &>>"$LOG_FILE"
    fi

    # shellcheck source=/dev/null
    source "$VENV_PATH/bin/activate"

    export PIP_COMMAND="uv pip"
    # uv 0.12.0 is the floor on purpose, not a tidy-up. The alpha channel installs
    # with --prerelease=if-necessary, and only from 0.12 does uv honour the
    # pre-release specifiers that reach it through a constraints file. On 0.11 the
    # same command cannot resolve the channel at all ("No solution found"). The
    # check is on the version and not just on uv being present, because a reused
    # installer virtualenv keeps whatever uv it was built with.
    local uv_minimum_version="${UV_MINIMUM_VERSION:-0.12.0}"
    local uv_present_version=""
    if command -v uv &>>"$LOG_FILE"; then
        uv_present_version="$(uv --version 2>>"$LOG_FILE" | awk '{print $2}')"
    fi
    if [ -z "$uv_present_version" ] ||
        [ "$(printf '%s\n%s\n' "$uv_minimum_version" "$uv_present_version" | sort -V | head -n1)" != "$uv_minimum_version" ]; then
        local uv_install_status=0
        if [ "$reuse_cached_artifacts" == "true" ]; then
            run_with_errexit_guard pip3 install "uv>=${uv_minimum_version}" &>>"$LOG_FILE"
            uv_install_status=$?
        else
            run_with_errexit_guard pip3 install --no-cache-dir "uv>=${uv_minimum_version}" &>>"$LOG_FILE"
            uv_install_status=$?
        fi
        if [ "$uv_install_status" -ne 0 ]; then
            echo -e "[$fail_format]"
            echo "Failed to install uv. Check your network connection and pip configuration, then retry." | tee -a "$LOG_FILE"
            exit "${EXIT_MISSING_DEPENDENCY}"
        fi
    fi
    if ! command -v uv &>>"$LOG_FILE"; then
        echo -e "[$fail_format]"
        echo "uv is required but was not found after installation. Check $LOG_FILE for details." | tee -a "$LOG_FILE"
        exit "${EXIT_MISSING_DEPENDENCY}"
    fi
    if ! resolve_installer_uv "$uv_minimum_version"; then
        echo -e "[$fail_format]"
        echo "${RUN_AS} cannot run the installer's uv in ${VENV_PATH}/bin. Check that ${VENV_PATH} is readable by ${RUN_AS}, then retry." | tee -a "$LOG_FILE"
        exit "${EXIT_MISSING_DEPENDENCY}"
    fi
    OVOS_INSTALLER_UV_VERSION="$("$OVOS_INSTALLER_UV_BIN" --version 2>>"$LOG_FILE" | awk '{print $2}')"
    export OVOS_INSTALLER_UV_VERSION

    if [ "$venv_reused" == "true" ] && [ "${OVOS_INSTALLER_REFRESH_BOOTSTRAP_TOOLS:-false}" != "true" ]; then
        printf '%s\n' "[info] Skipping pip/setuptools bootstrap upgrade for reused installer virtualenv" &>>"$LOG_FILE"
    else
        if [ "$reuse_cached_artifacts" == "true" ]; then
            $PIP_COMMAND install --upgrade pip setuptools &>>"$LOG_FILE"
        else
            $PIP_COMMAND install --no-cache-dir --upgrade pip setuptools &>>"$LOG_FILE"
        fi
    fi
    chown "$RUN_AS":"${RUN_AS_GROUP:-$RUN_AS}" "$VENV_PATH" "${RUN_AS_HOME}/.venvs" &>>"$LOG_FILE"
    unset -f ansible-galaxy pip3
    echo -e "[$done_format]"
}

# Prepare a temporary pip.conf override for the installer when the host-wide
# config routes aarch64 installs through piwheels. This keeps custom indexes
# intact while avoiding permanent edits to /etc/pip.conf.
function prepare_installer_pip_config() {
    local pip_conf_source="${OVOS_INSTALLER_SYSTEM_PIP_CONFIG_FILE:-/etc/pip.conf}"
    local pip_conf_tmp=""

    cleanup_installer_pip_config

    if [ "${ARCH:-}" != "aarch64" ]; then
        return 0
    fi

    if [ ! -f "$pip_conf_source" ]; then
        return 0
    fi

    if ! grep -Eiq '^[[:space:]]*(extra-index|extra-index-url|index-url)[[:space:]]*=.*piwheels\.org' "$pip_conf_source"; then
        return 0
    fi

    if ! pip_conf_tmp="$(mktemp "${TMPDIR:-/tmp}/ovos-installer-pip-config.XXXXXX" 2>>"$LOG_FILE")"; then
        return 1
    fi

    if ! awk '
        BEGIN { IGNORECASE = 1 }
        /^[[:space:]]*#/ { print; next }
        /^[[:space:]]*(extra-index|extra-index-url|index-url)[[:space:]]*=.*piwheels\.org/ { next }
        { print }
    ' "$pip_conf_source" >"$pip_conf_tmp"; then
        rm -f "$pip_conf_tmp"
        return 1
    fi

    export OVOS_INSTALLER_PIP_CONFIG_FILE="$pip_conf_tmp"
    export PIP_CONFIG_FILE="$pip_conf_tmp"
    printf '%s\n' "[info] Using installer-specific pip config without piwheels overrides: ${pip_conf_tmp}" >>"$LOG_FILE"
    return 0
}

# Ensure temp directory has enough space for large wheel extraction.
function ensure_installer_tmpdir() {
    local min_mb="${OVOS_INSTALLER_TMPDIR_MIN_MB:-256}"
    local current_tmp="${TMPDIR:-/tmp}"
    local avail_mb
    if ! avail_mb=$(df -Pm "$current_tmp" 2>>"$LOG_FILE" | awk 'NR==2 {print $4}'); then
        avail_mb=""
    fi
    if [ -z "$avail_mb" ]; then
        avail_mb=0
    fi
    if [ "$avail_mb" -lt "$min_mb" ]; then
        local fallback="${OVOS_INSTALLER_TMPDIR:-/var/tmp}"
        local fallback_avail
        if ! fallback_avail=$(df -Pm "$fallback" 2>>"$LOG_FILE" | awk 'NR==2 {print $4}'); then
            fallback_avail=""
        fi
        if [ -n "$fallback_avail" ] && [ "$fallback_avail" -ge "$min_mb" ]; then
            export TMPDIR="$fallback"
            export UV_TEMP_DIR="$fallback"
            echo "Using TMPDIR=$fallback; $current_tmp has ${avail_mb}MB free (min ${min_mb}MB)." &>>"$LOG_FILE"
        else
            echo "Warning: low temp space in $current_tmp (${avail_mb}MB). Fallback $fallback has ${fallback_avail:-0}MB." &>>"$LOG_FILE"
        fi
    fi
}

# Compute a portable checksum for a file.
function file_checksum() {
    local file_path="$1"
    if command -v sha256sum &>>"$LOG_FILE"; then
        sha256sum "$file_path" 2>>"$LOG_FILE" | awk '{print $1}'
        return 0
    fi
    if command -v shasum &>>"$LOG_FILE"; then
        shasum -a 256 "$file_path" 2>>"$LOG_FILE" | awk '{print $1}'
        return 0
    fi
    cksum "$file_path" 2>>"$LOG_FILE" | awk '{print $1 ":" $2}'
}

# Verify that each provided package requirement is already installed in a
# Python environment (format: "name==version").
function python_packages_match_versions() {
    local python_bin="$1"
    shift
    [ -x "$python_bin" ] || return 1

    "$python_bin" - "$@" <<'PY' 2>>"$LOG_FILE"
import sys
from importlib import metadata

for requirement in sys.argv[1:]:
    if "==" not in requirement:
        sys.exit(1)
    package_name, expected_version = requirement.split("==", 1)
    try:
        installed_version = metadata.version(package_name)
    except metadata.PackageNotFoundError:
        sys.exit(1)
    if installed_version != expected_version:
        sys.exit(1)
sys.exit(0)
PY
}

# Verify that each required ansible collection directory exists locally.
function required_collections_present() {
    local collections_root="$1"
    local requirements_file="$2"
    local collection=""
    local namespace=""
    local name=""
    local found_any="false"

    while IFS= read -r collection; do
        [ -n "$collection" ] || continue
        found_any="true"
        namespace="${collection%%.*}"
        name="${collection#*.}"
        if [ ! -d "${collections_root}/ansible_collections/${namespace}/${name}" ]; then
            return 1
        fi
    done < <(awk '/^[[:space:]]*-[[:space:]]+name:[[:space:]]/ {print $3}' "$requirements_file")

    [ "$found_any" == "true" ]
}

# The wake word, speech-to-text and voice of every profile but the HiveMind server
# need onnxruntime, which has no build for Python 3.15 yet:
# https://github.com/microsoft/onnxruntime/pull/33359
# Without this check the install fails much later, while the packages are resolved.
function require_python_with_onnxruntime() {
    [ "${METHOD:-}" == "virtualenv" ] || return 0
    [ "${PROFILE:-}" != "server" ] || return 0
    [ "$(ver "$PYTHON")" -ge "$(ver 3.15)" ] || return 0

    printf '%s\n' "Python ${PYTHON} cannot run the ${PROFILE} profile yet: onnxruntime, which it needs, has no build for it. Run the installer again with OVOS_VENV_PYTHON=3.11, the default, or choose the containers method." | tee -a "$LOG_FILE"
    exit "${EXIT_OS_NOT_SUPPORTED}"
}

function is_supported_wake_word() {
    local word
    for word in "${SUPPORTED_WAKE_WORDS[@]}"; do
        [ "$word" == "${1:-}" ] && return 0
    done
    return 1
}

# WAKE_WORD can come from the environment as well as from a screen or a scenario.
function normalize_wake_word() {
    WAKE_WORD="${WAKE_WORD:-hey_mycroft}"
    if ! is_supported_wake_word "$WAKE_WORD"; then
        printf '%s\n' "Unknown wake word '${WAKE_WORD}'. Using hey_mycroft; the choices are: ${SUPPORTED_WAKE_WORDS[*]}." | tee -a "$LOG_FILE"
        WAKE_WORD="hey_mycroft"
    fi
    export WAKE_WORD
}

# The newest ansible-core series that runs on a given Python (major.minor). The
# Pythons below 3.12 have no maintained series left and keep the last one that fits.
function ansible_core_version_for() {
    local python_version="$1"
    local core_version=""

    if [ "$(ver "$python_version")" -ge "$(ver 3.13)" ]; then
        # renovate: datasource=pypi depName=ansible-core
        core_version="2.22.1"
    elif [ "$(ver "$python_version")" -ge "$(ver 3.12)" ]; then
        # renovate: datasource=pypi depName=ansible-core
        core_version="2.21.7"
    elif [ "$(ver "$python_version")" -ge "$(ver 3.10)" ]; then
        # renovate: datasource=pypi depName=ansible-core
        core_version="2.17.14"
    else
        core_version="2.15.13"
    fi

    printf '%s\n' "$core_version"
}

# Install Ansible into the new Python virtual environment and install the
# collections required by the playbook. Collections are installed into a
# repository-local path to avoid sudo/HOME collection discovery mismatches.
# Only ansible-core is installed: the "ansible" package adds about 230 MB of
# collections, and the playbook uses those of ansible/requirements.yml.
function install_ansible() {
    printf '%s' "${STATUS_MARK} Installing Ansible requirements in Python virtualenv... "
    # renovate: datasource=pypi depName=docker
    local docker_version="7.2.0"
    # renovate: datasource=pypi depName=requests
    local requests_version="2.34.2"
    local installer_python=""
    local collections_path
    local requirements_file
    local collections_stamp
    local requirements_checksum=""
    local cached_checksum=""
    local collections_cache_valid="false"
    local ansible_packages_installed="false"
    local install_attempt=0
    local install_max_attempts="${OVOS_INSTALLER_ANSIBLE_INSTALL_RETRIES:-3}"
    local -a ansible_packages=()
    collections_path="${PWD}/.ansible/collections"
    requirements_file="${PWD}/ansible/requirements.yml"
    collections_stamp="${collections_path}/.requirements.checksum"
    mkdir -p "$collections_path" &>>"$LOG_FILE"
    # The releases that fit depend on the interpreter that runs Ansible, which is not
    # always the Python asked for the OVOS virtualenv (PYTHON).
    installer_python="$("$VENV_PATH/bin/python3" -c 'import sys; print("%d.%d" % sys.version_info[:2])' 2>>"$LOG_FILE" || true)"
    ANSIBLE_CORE_VERSION="$(ansible_core_version_for "${installer_python:-$PYTHON}")"
    [ "$(ver "${installer_python:-$PYTHON}")" -lt "$(ver 3.10)" ] && requests_version="2.32.5"
    ansible_packages=(
        "ansible-core==${ANSIBLE_CORE_VERSION}"
        "docker==${docker_version}"
        "requests==${requests_version}"
    )

    if [ "${REUSE_CACHED_ARTIFACTS:-false}" == "true" ] \
        && python_packages_match_versions "$VENV_PATH/bin/python3" "${ansible_packages[@]}"; then
        ansible_packages_installed="true"
        printf '%s\n' "[info] Reusing cached ansible python packages from ${VENV_PATH}" &>>"$LOG_FILE"
    fi

    if [ "$ansible_packages_installed" != "true" ]; then
        for ((install_attempt = 1; install_attempt <= install_max_attempts; install_attempt++)); do
            if [ "${REUSE_CACHED_ARTIFACTS:-false}" == "true" ]; then
                if $PIP_COMMAND install "${ansible_packages[@]}" &>>"$LOG_FILE"; then
                    ansible_packages_installed="true"
                    break
                fi
            else
                if $PIP_COMMAND install --no-cache-dir "${ansible_packages[@]}" &>>"$LOG_FILE"; then
                    ansible_packages_installed="true"
                    break
                fi
            fi

            if [ "$install_attempt" -lt "$install_max_attempts" ]; then
                printf '%s\n' "[warn] Failed to install Ansible Python packages (attempt ${install_attempt}/${install_max_attempts}), retrying in 3s..." &>>"$LOG_FILE"
                sleep 3
            fi
        done
    fi

    if [ "$ansible_packages_installed" != "true" ]; then
        echo -e "[$fail_format]"
        echo "Unable to install Ansible Python packages. Check $LOG_FILE for details." | tee -a "$LOG_FILE"
        exit "${EXIT_MISSING_DEPENDENCY}"
    fi

    if [ "${REUSE_CACHED_ARTIFACTS:-false}" == "true" ] && [ -f "$collections_stamp" ]; then
        requirements_checksum="$(file_checksum "$requirements_file" || true)"
        cached_checksum="$(cat "$collections_stamp" 2>>"$LOG_FILE" || true)"
        if [ -n "$requirements_checksum" ] && [ "$requirements_checksum" == "$cached_checksum" ] \
            && required_collections_present "$collections_path" "$requirements_file"; then
            collections_cache_valid="true"
            printf '%s\n' "[info] Reusing cached ansible collections from ${collections_path}" &>>"$LOG_FILE"
        fi
    fi

    if [ "$collections_cache_valid" != "true" ]; then
        for ((install_attempt = 1; install_attempt <= install_max_attempts; install_attempt++)); do
            if ansible-galaxy collection install -r "$requirements_file" --collections-path "$collections_path" &>>"$LOG_FILE"; then
                collections_cache_valid="true"
                break
            fi

            if [ "$install_attempt" -lt "$install_max_attempts" ]; then
                printf '%s\n' "[warn] Failed to install Ansible collections (attempt ${install_attempt}/${install_max_attempts}), retrying in 3s..." &>>"$LOG_FILE"
                sleep 3
            fi
        done
    fi

    if [ "$collections_cache_valid" != "true" ]; then
        echo -e "[$fail_format]"
        echo "Unable to install Ansible collections. Check $LOG_FILE for details." | tee -a "$LOG_FILE"
        exit "${EXIT_MISSING_DEPENDENCY}"
    fi

    requirements_checksum="${requirements_checksum:-$(file_checksum "$requirements_file" || true)}"
    if [ -n "$requirements_checksum" ]; then
        printf '%s\n' "$requirements_checksum" >"$collections_stamp"
    fi
    echo -e "[$done_format]"
}

# Downloads the yq tool from GitHub to parse YAML scenario file.
# The binary will be downloaded based on the found operating system and CPU
# architecture.
# Fetch a file, retrying a few times before giving up. These downloads come
# from release CDNs partway through an install that has already done real
# work, so a single transient failure must not be the end of it.
function download_with_retry() {
    local url="$1"
    local destination="$2"
    local max_attempts="${DOWNLOAD_MAX_ATTEMPTS:-3}"
    local budget="${DOWNLOAD_TIMEOUT:-300}"
    local attempt=1
    local deadline
    local remaining
    local backoff

    # One deadline for the whole call, not per attempt: retrying a stalled
    # download must not multiply the time the installer sits there.
    deadline=$(($(date +%s) + budget))

    while [ "$attempt" -le "$max_attempts" ]; do
        remaining=$((deadline - $(date +%s)))
        if [ "$remaining" -le 0 ]; then
            printf '%s\n' "[warn] download budget of ${budget}s exhausted: ${url}" &>>"$LOG_FILE"
            return 1
        fi

        if curl -sSfL --connect-timeout 15 --max-time "$remaining" "$url" -o "$destination" 2>>"$LOG_FILE"; then
            return 0
        fi

        rm -f "$destination"
        printf '%s\n' "[warn] download failed (attempt ${attempt}/${max_attempts}): ${url}" &>>"$LOG_FILE"
        attempt=$((attempt + 1))

        if [ "$attempt" -le "$max_attempts" ]; then
            backoff=$((attempt * 2))
            remaining=$((deadline - $(date +%s)))
            if [ "$backoff" -gt "$remaining" ]; then
                backoff="$remaining"
            fi
            if [ "$backoff" -gt 0 ]; then
                sleep "$backoff"
            fi
        fi
    done

    return 1
}

function download_yq() {
    if [ -f "$YQ_BINARY_PATH" ]; then
        rm "$YQ_BINARY_PATH"
    fi
    # Retrieve kernel information and map it to a more generic CPU architecture
    local arch
    local kernel
    arch="${ARCH:-}"
    if [ -z "$arch" ]; then
        arch="$(uname -m 2>>"$LOG_FILE")"
    fi
    case "$arch" in
    aarch64)
        arch="arm64"
        ;;
    x86_64)
        arch="amd64"
        ;;
    armv6l | armv7l | armv8l)
        arch="arm"
        ;;
    i386 | i686)
        arch="386"
        ;;
    esac
    kernel="$(uname -s 2>>"$LOG_FILE")"

    if ! download_with_retry "$YQ_URL/yq_${kernel,,}_$arch" "$YQ_BINARY_PATH"; then
        echo -e "[$fail_format]"
        log_error "${STATUS_MARK} Unable to download yq from $YQ_URL after ${DOWNLOAD_MAX_ATTEMPTS:-3} attempts."
        log_error "${STATUS_MARK} Check the network connection to GitHub releases, then run the installer again."
        return 1
    fi
    chmod 0755 "$YQ_BINARY_PATH" &>>"$LOG_FILE"
}

# Search for a scenario.yaml file. This file will be used for non-interactive
# installation like when running within a CI or when industrial deployments
# are required.
function detect_scenario() {
    printf '%s' "${STATUS_MARK} Looking for automated scenario... "
    SCENARIO_PATH="$RUN_AS_HOME/.config/ovos-installer/$SCENARIO_NAME"
    export SCENARIO_FOUND="false"
    if [ -f "$SCENARIO_PATH" ]; then
        # Make sure scenario has a valid YAML syntax
        download_yq
        "$YQ_BINARY_PATH" "$SCENARIO_PATH" &>>"$LOG_FILE"

        SCENARIO_NOT_SUPPORTED="false"
        # shellcheck source=utils/scenario.sh
        source utils/scenario.sh

        # Check scenario status
        if [ "$SCENARIO_NOT_SUPPORTED" == "true" ]; then
            echo "scenario not supported${SCENARIO_ERROR:+: $SCENARIO_ERROR}" &>>"$LOG_FILE"
            log_error ""
            if [ -n "${SCENARIO_ERROR:-}" ]; then
                log_error "${STATUS_MARK} Unsupported value in ${SCENARIO_NAME:-the scenario file}: $SCENARIO_ERROR"
            else
                log_error "${STATUS_MARK} ${SCENARIO_NAME:-The scenario file} was refused; see $LOG_FILE"
            fi
            log_error "${STATUS_MARK} Edit $SCENARIO_PATH and run the installer again."
            on_error
        fi

        export SCENARIO_FOUND="true"

        if [ -f "$YQ_BINARY_PATH" ]; then
            rm "$YQ_BINARY_PATH"
        fi
    fi
    echo -e "[$done_format]"
}

# This function checks if element exists within a Bash array.
# The function takes two arguments:
#  1. The Bash array
#  2. The element to find
# Credit: https://raymii.org/s/snippets/Bash_Bits_Check_If_Item_Is_In_Array.html
function in_array() {
    local haystack="${1}[@]"
    local needle="${2}"
    local element
    for element in "${!haystack}"; do
        if [ "${element}" == "${needle}" ]; then
            return 0
        fi
    done
    # Call on_error() function if option is not supported. The reason goes to the
    # console as well as the log: a scenario that names one wrong key otherwise
    # ends as a bare [fail] with nothing on screen to act on.
    local detail="Unsupported option in ${SCENARIO_NAME:-the scenario file}: $needle"
    local supported="Supported here: ${!haystack}"
    echo "$detail" &>>"$LOG_FILE"
    echo "$supported" &>>"$LOG_FILE"
    log_error ""
    log_error "${STATUS_MARK} $detail"
    log_error "${STATUS_MARK} $supported"
    on_error
}

# This function validates basic requirements for Windows WSL2 such as systemd
# handles the boot process, etc...
function wsl2_requirements() {
    if [[ "$KERNEL" == *"microsoft"* ]]; then
        printf '%s' "${STATUS_MARK} Validating WSL2 requirements... "
        if ! grep -q "systemd=true" "$WSL_FILE" &>>"$LOG_FILE"; then
            echo "systemd=true must be added to $WSL_FILE" &>>"$LOG_FILE"
            return 1
        fi
        echo -e "[$done_format]"
    fi
}

# Homebrew builds its packages for Apple Silicon on macOS 15 and later. Intel Macs and
# macOS 14 are its Tier 3: it has stopped building new packages for Intel, rarely
# builds them for macOS 14, and does not install a formula that has none unless told
# to build it from source, which this installer does not do. An install there stopped
# at the first such formula, halfway through. This stops a new install before it
# changes anything, and says why. An existing install only gets the warning, because
# its uninstall has to keep working. OVOS_INSTALLER_ALLOW_UNSUPPORTED_MACOS=true goes
# ahead anyway, for a Mac that already has the formulae it needs.
function macos_requirements() {
    [ "${DISTRO_NAME:-}" == "macos" ] || return 0
    printf '%s' "${STATUS_MARK} Validating macOS requirements... "
    local major="${DISTRO_VERSION_ID%%.*}"
    local reason=""
    if [ "${ARCH:-}" != "arm64" ]; then
        if [ "$(sysctl -n sysctl.proc_translated 2>>"$LOG_FILE" || true)" == "1" ]; then
            reason="this terminal runs under Rosetta, so it uses Homebrew for Intel Macs. Open the terminal without Rosetta and run the installer again"
        else
            reason="Homebrew has stopped building packages for Intel Macs"
        fi
    elif [[ "$major" =~ ^[0-9]+$ ]] && [ "$major" -lt 15 ]; then
        reason="Homebrew rarely builds packages for macOS ${DISTRO_VERSION_ID} any more"
    fi

    if [ -z "$reason" ]; then
        echo -e "[$done_format]"
        return 0
    fi
    if [ "${EXISTING_INSTANCE:-false}" == "true" ] ||
        [ "${OVOS_INSTALLER_ALLOW_UNSUPPORTED_MACOS:-false}" == "true" ]; then
        echo -e "[$done_format]"
        echo "Open Voice OS needs macOS 15 or later on Apple Silicon, and ${reason}. Going on anyway: a package Homebrew has none for will stop it." | tee -a "$LOG_FILE"
        return 0
    fi
    echo -e "[$fail_format]"
    echo "Open Voice OS needs macOS 15 or later on Apple Silicon: ${reason}. Homebrew will not install a formula it has no package for unless told to build it from source, so the install would stop partway. To try anyway, run the installer again with OVOS_INSTALLER_ALLOW_UNSUPPORTED_MACOS=true." | tee -a "$LOG_FILE"
    exit "${EXIT_OS_NOT_SUPPORTED}"
}

# This is a helper to strip the point from semantic versioning such as 3.9 or
# 6.5.3. Mostly useful when comparing Python or kernel version.
function ver() {
    # shellcheck disable=SC2046
    printf "%03d" $(echo "$1" | tr '.' ' ')
}

# Check if a specific hexadecimal address exists on the I2C bus.
# Takes an argument like "2f" which is converted to "0x2f".
# By default only the primary I2C bus is probed; additional buses must be
# explicitly requested through OVOS_I2C_SCAN_BUSES.
function i2c_get() {
    local address="$1"
    local bus=""
    local -a i2c_buses=()
    local override_buses="${OVOS_I2C_SCAN_BUSES:-}"

    if ! command -v i2cdetect &>>"$LOG_FILE"; then
        return 1
    fi

    if [ -n "$override_buses" ]; then
        # Allow deterministic bus selection for tests and advanced overrides.
        # Accept either comma- or space-separated values.
        read -r -a i2c_buses <<<"${override_buses//,/ }"
    else
        i2c_buses+=("${I2C_BUS:-1}")
    fi

    for bus in "${i2c_buses[@]}"; do
        if i2cdetect -y -a "$bus" "0x$address" "0x$address" 2>>"$LOG_FILE" | grep -Eiq "$address|UU"; then
            printf '%s\n' "[info] I2C device 0x${address} detected on bus ${bus}" &>>"$LOG_FILE"
            return 0
        fi
    done

    return 1
}

# Scan the I2C bus to find any devices supported by the installer.
# This function will only run if a Raspberry Pi board is detected.
function i2c_scan() {
    local device
    local address

    if [ "$RASPBERRYPI_MODEL" != "N/A" ]; then
        printf '%s' "${STATUS_MARK} Scan I2C bus for hardware auto-detection..."

        # Load I2C requirements if not already, nothing persistent here as
        # it will be handled later by the Ansible playbook.
        if ! dtparam -l | grep -q i2c_arm=on; then
            dtparam -v i2c_arm=on &>>"$LOG_FILE"
        fi
        if ! lsmod | grep -q i2c_dev; then
            modprobe -v i2c-dev &>>"$LOG_FILE"
        fi

        for device in "${!SUPPORTED_DEVICES[@]}"; do
            address="${SUPPORTED_DEVICES[$device]}"
            if i2c_get "$address"; then
                if [ "$device" == "atmega328p" ]; then
                    detect_mark1_device
                elif [ "$device" == "tas5806" ]; then
                    detect_devkit_device
                else
                    DETECTED_DEVICES+=("$device")
                fi
            fi
        done

        echo -e "[$done_format]"
    fi

    # Interactive TUI installs confirm ambiguous Mark II/DevKit candidates
    # before applying hardware-specific restrictions. Scenario installs do not
    # have that prompt, so they must use an explicit override to opt in.
    if [ "${SCENARIO_FOUND:-false}" != "false" ]; then
        local hardware_choice="${HARDWARE_CONFIRMATION:-}"

        if [ -z "$hardware_choice" ]; then
            hardware_choice="$(read_persisted_hardware_confirmation_choice)"
        fi

        if [ -n "$hardware_choice" ]; then
            apply_hardware_confirmation_choice "$hardware_choice"
        else
            clear_mark2_family_detected_devices
        fi
        enforce_mark2_devkit_trixie_requirement
        enforce_mark2_alpha_channel
        enforce_mark2_devkit_gui_support
        enforce_mark2_devkit_display_server
    fi
}

# Returns success when a device key is present in DETECTED_DEVICES.
# Safe with set -u when DETECTED_DEVICES has not been initialized yet.
function has_detected_device() {
    local needle="$1"
    local device

    for device in "${DETECTED_DEVICES[@]:-}"; do
        if [ "$device" == "$needle" ]; then
            return 0
        fi
    done

    return 1
}

# Remove Mark II/DevKit family I2C fingerprints from the current detection set.
function clear_mark2_family_detected_devices() {
    local device=""
    local -a filtered_devices=()

    for device in "${DETECTED_DEVICES[@]:-}"; do
        case "$device" in
        tas5806 | attiny1614) ;;
        *)
            filtered_devices+=("$device")
            ;;
        esac
    done

    DETECTED_DEVICES=("${filtered_devices[@]}")
}

# Add a detected device only when it is not already present.
function add_detected_device_once() {
    local needle="$1"

    if ! has_detected_device "$needle"; then
        DETECTED_DEVICES+=("$needle")
    fi
}

# Returns success when the detected board is a Raspberry Pi 4.
function is_raspberry_pi_4() {
    [[ "${RASPBERRYPI_MODEL:-}" =~ (^|[[:space:]])Raspberry[[:space:]]Pi[[:space:]]4([^0-9]|$) ]]
}

# Returns success for Mark II/DevKit family hardware.
# These devices are only supported on Raspberry Pi 4 and require tas5806.
function is_mark2_or_devkit_detected() {
    is_raspberry_pi_4 && has_detected_device "tas5806"
}

# Returns success for Mark II-only hardware on Raspberry Pi 4
# (tas5806 present, attiny1614 absent).
function is_mark2_detected() {
    is_mark2_or_devkit_detected && ! has_detected_device "attiny1614"
}

# Normalize an explicit hardware override into a supported effective choice.
# Unsupported Mark II/DevKit values on non-Pi-4 boards fall back to generic.
function normalize_hardware_confirmation_choice() {
    local choice="$1"

    case "$choice" in
    generic | "")
        printf '%s\n' "generic"
        ;;
    mark2)
        if ! is_raspberry_pi_4; then
            printf '%s\n' "[warn] Ignoring mark2 override on unsupported board: ${RASPBERRYPI_MODEL:-unknown}" >>"$LOG_FILE"
            printf '%s\n' "generic"
            return 0
        fi
        printf '%s\n' "mark2"
        ;;
    devkit)
        if ! is_raspberry_pi_4; then
            printf '%s\n' "[warn] Ignoring devkit override on unsupported board: ${RASPBERRYPI_MODEL:-unknown}" >>"$LOG_FILE"
            printf '%s\n' "generic"
            return 0
        fi
        printf '%s\n' "devkit"
        ;;
    *)
        printf '%s\n' "[warn] Ignoring unsupported hardware confirmation choice: ${choice}" >>"$LOG_FILE"
        printf '%s\n' ""
        ;;
    esac
}

# Return a valid persisted hardware confirmation choice from installer.json.
function read_persisted_hardware_confirmation_choice() {
    local state_file=""
    local persisted_choice=""
    local run_as_home="${RUN_AS_HOME:-}"

    if ! command -v jq &>>"$LOG_FILE"; then
        return 0
    fi

    if [ -n "${INSTALLER_STATE_FILE:-}" ]; then
        state_file="${INSTALLER_STATE_FILE}"
    elif [ -n "$run_as_home" ]; then
        state_file="${run_as_home}/.local/state/ovos/installer.json"
    else
        return 0
    fi

    if [ ! -f "$state_file" ]; then
        return 0
    fi

    persisted_choice="$(jq -r '.hardware_confirmation // ""' "$state_file" 2>>"$LOG_FILE" || true)"
    case "$persisted_choice" in
    generic | mark2 | devkit)
        printf '%s\n' "$persisted_choice"
        ;;
    *)
        printf '%s\n' ""
        ;;
    esac
}

# Apply an explicit hardware override to the current detection result.
function apply_hardware_confirmation_choice() {
    local choice=""

    choice="$(normalize_hardware_confirmation_choice "$1")"
    case "$choice" in
    generic | "")
        clear_mark2_family_detected_devices
        ;;
    mark2)
        clear_mark2_family_detected_devices
        add_detected_device_once "tas5806"
        ;;
    devkit)
        clear_mark2_family_detected_devices
        add_detected_device_once "tas5806"
        add_detected_device_once "attiny1614"
        ;;
    esac
}

# Returns success when the host is Debian Trixie.
function is_debian_trixie() {
    [ "${DISTRO_NAME:-unknown}" == "debian" ] && {
        [[ "${DISTRO_VERSION_ID:-}" == 13* ]] || [[ "${DISTRO_VERSION:-}" =~ [Tt]rixie ]]
    }
}

# Enforce alpha channel when Mark II/DevKit hardware is detected.
function enforce_mark2_alpha_channel() {
    if ! is_mark2_or_devkit_detected; then
        return 0
    fi

    if [ "${CHANNEL:-}" != "alpha" ]; then
        export CHANNEL="alpha"
        printf '%s\n' "Mark II/DevKit requires alpha channel. Forcing CHANNEL=alpha." >>"$LOG_FILE"
    fi
}

# Normalize GUI support constraints for Mark II/DevKit.
# GUI remains user-selectable on supported profiles, but is always disabled for
# unsupported profiles.
function enforce_mark2_devkit_gui_support() {
    if ! is_mark2_or_devkit_detected; then
        return 0
    fi

    if ! is_debian_trixie; then
        if [ "${FEATURE_GUI:-false}" != "false" ]; then
            echo "Mark II/DevKit GUI is only supported on Debian Trixie. Forcing FEATURE_GUI=false." | tee -a "$LOG_FILE"
        fi
        export FEATURE_GUI="false"
        return 0
    fi

    if [ "${PROFILE:-ovos}" == "server" ] || [ "${PROFILE:-ovos}" == "satellite" ]; then
        if [ "${FEATURE_GUI:-false}" != "false" ]; then
            echo "Mark II/DevKit GUI is disabled for ${PROFILE} profile. Forcing FEATURE_GUI=false." | tee -a "$LOG_FILE"
        fi
        export FEATURE_GUI="false"
    fi
}

# Normalize the requested GUI feature against the current host and install mode
# so stale state or env/scenario overrides do not trip the later Ansible assert.
function normalize_feature_gui_support() {
    if [ "${FEATURE_GUI:-false}" != "true" ]; then
        export FEATURE_GUI="false"
        return 0
    fi

    if [ "${METHOD:-virtualenv}" != "virtualenv" ] || \
        [ "${PROFILE:-ovos}" == "server" ] || \
        [ "${PROFILE:-ovos}" == "satellite" ] || \
        ! is_debian_trixie || \
        ! is_mark2_or_devkit_detected; then
        echo "GUI support is only available on Debian Trixie Mark II/DevKit virtualenv installs. Forcing FEATURE_GUI=false." | tee -a "$LOG_FILE"
        export FEATURE_GUI="false"
    fi
}

# Normalize display server for Mark II/DevKit headless setups.
# When no compositor is detected, report eglfs before running the playbook.
function enforce_mark2_devkit_display_server() {
    if ! is_mark2_or_devkit_detected; then
        return 0
    fi

    if [ "${DISPLAY_SERVER:-N/A}" == "N/A" ]; then
        export DISPLAY_SERVER="eglfs"
        printf '%s\n' "Mark II/DevKit headless display detected. Setting DISPLAY_SERVER=eglfs." >>"$LOG_FILE"
    fi
}

# Enforce Debian Trixie (13) when Mark II/DevKit hardware is detected.
# Hardware detection requires Raspberry Pi 4 plus the tas5806 codec presence.
function enforce_mark2_devkit_trixie_requirement() {
    if ! is_mark2_or_devkit_detected; then
        return 0
    fi

    if ! is_debian_trixie; then
        echo -e "[$fail_format]"
        echo "Mark II/DevKit requires Debian Trixie (13). Detected ${DISTRO_NAME:-unknown} ${DISTRO_VERSION_ID:-unknown} (${DISTRO_VERSION:-unknown})." | tee -a "$LOG_FILE"
        exit "${EXIT_OS_NOT_SUPPORTED}"
    fi
}

# Detect which libgpiod ABI the host exposes so Mark 1 probing can pick
# the matching avrdude bundle.
function detect_libgpiod_abi() {
    local -a libgpiod3_paths=(
        "/usr/lib/aarch64-linux-gnu/libgpiod.so.3"
        "/lib/aarch64-linux-gnu/libgpiod.so.3"
    )
    local -a libgpiod2_paths=(
        "/usr/lib/aarch64-linux-gnu/libgpiod.so.2"
        "/lib/aarch64-linux-gnu/libgpiod.so.2"
    )
    local candidate=""

    if command -v ldconfig &>>"$LOG_FILE"; then
        if ldconfig -p 2>>"$LOG_FILE" | grep -q 'libgpiod\.so\.3'; then
            printf '%s\n' "3"
            return 0
        elif ldconfig -p 2>>"$LOG_FILE" | grep -q 'libgpiod\.so\.2'; then
            printf '%s\n' "2"
            return 0
        fi
    fi

    for candidate in "${libgpiod3_paths[@]}"; do
        if [ -e "$candidate" ]; then
            printf '%s\n' "3"
            return 0
        fi
    done

    for candidate in "${libgpiod2_paths[@]}"; do
        if [ -e "$candidate" ]; then
            printf '%s\n' "2"
            return 0
        fi
    done

    return 1
}

# Build the avrdude binary and config URLs for the libgpiod bundle that
# matches the current host ABI.
function resolve_avrdude_artifact_urls() {
    local bundle=""

    case "$(detect_libgpiod_abi || true)" in
    3)
        bundle="libgpiod3"
        export AVRDUDE_BINARY_SHA256="$AVRDUDE_SHA256_LIBGPIOD3"
        export AVRDUDE_CONFIG_SHA256="$AVRDUDE_CONFIG_SHA256_LIBGPIOD3"
        ;;
    2)
        bundle="libgpiod2"
        export AVRDUDE_BINARY_SHA256="$AVRDUDE_SHA256_LIBGPIOD2"
        export AVRDUDE_CONFIG_SHA256="$AVRDUDE_CONFIG_SHA256_LIBGPIOD2"
        ;;
    *)
        printf '%s\n' "[warn] Unable to determine libgpiod ABI for Mark 1 detection." >>"$LOG_FILE"
        return 1
        ;;
    esac

    export AVRDUDE_BINARY_URL="${AVRDUDE_ARTIFACT_BASE_URL}/avrdude-${AVRDUDE_ARTIFACT_VERSION}/avrdude-${AVRDUDE_ARTIFACT_ARCH}-${bundle}"
    export AVRDUDE_CONFIG_URL="${AVRDUDE_ARTIFACT_BASE_URL}/avrdude-${AVRDUDE_ARTIFACT_VERSION}/avrdude-${AVRDUDE_ARTIFACT_ARCH}-${bundle}.conf"
    printf '%s\n' "[info] Selected avrdude ${bundle} artifact for Mark 1 detection." >>"$LOG_FILE"
    return 0
}

# Report the shared libraries the downloaded avrdude needs but cannot find.
# Without this a missing package makes avrdude fail to start, and Mark 1
# detection reports no hardware at all rather than saying why.
function avrdude_shared_libraries_present() {
    local missing=""
    local library=""
    local -a packages=()

    if ! command -v ldd &>>"$LOG_FILE"; then
        return 0
    fi

    missing="$(ldd "$AVRDUDE_BINARY_PATH" 2>>"$LOG_FILE" | awk '/not found/ { print $1 }' | sort -u)"

    if [ -z "$missing" ]; then
        return 0
    fi

    for library in $missing; do
        case "$library" in
        libusb-0.1.so.*) packages+=("libusb-0.1-4") ;;
        libhidapi-libusb.so.*) packages+=("libhidapi-libusb0") ;;
        libftdi1.so.*) packages+=("libftdi1-2") ;;
        libgpiod.so.*) packages+=("libgpiod3") ;;
        libreadline.so.*) packages+=("libreadline8") ;;
        libelf.so.*) packages+=("libelf1") ;;
        esac
    done

    log_warn "${WARNING_MARK} Mark 1 detection needs avrdude, and it cannot start."
    log_warn "  Missing shared libraries: $(printf '%s' "$missing" | tr '\n' ' ')"
    if [ "${#packages[@]}" -gt 0 ]; then
        log_warn "  Install ${packages[*]} and run the installer again."
    fi
    printf '%s\n' "[warn] avrdude is missing shared libraries: ${missing}" >>"$LOG_FILE"

    return 1
}

# Succeeds when the file has the expected SHA-256. A file that does not is removed,
# so that nothing later runs or reads it.
function verify_download_checksum() {
    local file="$1"
    local expected="$2"

    if printf '%s  %s\n' "$expected" "$file" | sha256sum -c - &>>"$LOG_FILE"; then
        return 0
    fi

    rm -f "$file"
    log_warn "${WARNING_MARK} ${file##*/} does not match its pinned checksum and was removed."
    printf '%s\n' "[warn] Checksum mismatch, removed: ${file}" >>"$LOG_FILE"
    return 1
}

# Downloads avrdude binary with libgpiod support from the avrdude release of
# ovos-installer and checks it against the pinned checksum. Once downloaded, a custom avrduderc will
# be created with the Mark 1 required pinout. This binary will only be
# downloaded when I2C 1a address (UU reserved address) and Raspberry Pi
# board are detected.
function setup_avrdude() {
    local avrdude_binary_url=""
    local avrdude_config_url=""

    if ! resolve_avrdude_artifact_urls; then
        printf '%s\n' "[warn] Failed to resolve avrdude artifact bundle for Mark 1 detection." >>"$LOG_FILE"
        return 1
    fi

    avrdude_binary_url="${AVRDUDE_BINARY_URL}"
    avrdude_config_url="${AVRDUDE_CONFIG_URL}"

    if [ -f "$AVRDUDE_BINARY_PATH" ]; then
        rm "$AVRDUDE_BINARY_PATH"
    fi

    if ! download_with_retry "$avrdude_binary_url" "$AVRDUDE_BINARY_PATH"; then
        printf '%s\n' "[warn] Failed to download avrdude binary for Mark 1 detection." >>"$LOG_FILE"
        return 1
    fi

    if ! verify_download_checksum "$AVRDUDE_BINARY_PATH" "$AVRDUDE_BINARY_SHA256"; then
        return 1
    fi

    if ! chmod 0755 "$AVRDUDE_BINARY_PATH" &>>"$LOG_FILE"; then
        printf '%s\n' "[warn] Failed to mark avrdude binary executable for Mark 1 detection." >>"$LOG_FILE"
        return 1
    fi

    if ! avrdude_shared_libraries_present; then
        return 1
    fi

    if ! cat <<EOF >"$RUN_AS_HOME/.avrduderc"
# Mark 1 pinout
programmer
  id               = "linuxgpio_rpi";
  desc             = "Raspberry Pi 3B libgpiod bitbang (BCM: RST=22,SCK=27,SDO=24,SDI=17)";
  type             = "linuxgpio";
  connection_type  = linuxgpio;
  prog_modes       = PM_ISP;

  reset = 22;   # BCM numbers
  sck   = 27;
  sdo   = 24;   # MOSI
  sdi   = 17;   # MISO
;
EOF
    then
        printf '%s\n' "[warn] Failed to create avrduderc for Mark 1 detection." >>"$LOG_FILE"
        return 1
    fi

    if ! chown "$RUN_AS:${RUN_AS_GROUP:-$RUN_AS}" "$RUN_AS_HOME/.avrduderc" &>>"$LOG_FILE"; then
        printf '%s\n' "[warn] Failed to set ownership on avrduderc for Mark 1 detection." >>"$LOG_FILE"
        return 1
    fi

    if ! download_with_retry "$avrdude_config_url" "$AVRDUDE_CONFIG_PATH"; then
        printf '%s\n' "[warn] Failed to download avrdude configuration for Mark 1 detection." >>"$LOG_FILE"
        return 1
    fi

    if ! verify_download_checksum "$AVRDUDE_CONFIG_PATH" "$AVRDUDE_CONFIG_SHA256"; then
        return 1
    fi
}

# This function retrieves the atmega328p signature when present. If the
# signature matches a specific value then it means that a Mark 1 device
# is detected.
# This function is only triggered when a I2C reserved device is detected.
function detect_mark1_device() {
    local atmega328p=""

    if ! setup_avrdude; then
        printf '%s\n' "[warn] Skipping Mark 1 AVR probe because avrdude could not be prepared." >>"$LOG_FILE"
        return 0
    fi

    if ! atmega328p="$("$AVRDUDE_BINARY_PATH" -C +"$RUN_AS_HOME"/.avrduderc -p atmega328p -c linuxgpio -U signature:r:-:i -F 2>>"$LOG_FILE" | head -1)"; then
        printf '%s\n' "[warn] Skipping Mark 1 AVR probe because avrdude is unusable on this host." >>"$LOG_FILE"
        return 0
    fi

    if [ "$atmega328p" == "$ATMEGA328P_SIGNATURE" ]; then
        DETECTED_DEVICES+=("atmega328p")
    fi

    return 0
}

# This function checks if attiny1614 I2C device is present on supported
# Raspberry Pi 4 Mark II/DevKit family hardware. It is only triggered when
# a tas5806 I2C device is detected.
function detect_devkit_device() {
    if ! is_raspberry_pi_4; then
        printf '%s\n' "[info] Ignoring tas5806/attiny1614 detection on unsupported board: ${RASPBERRYPI_MODEL:-unknown}" >>"$LOG_FILE"
        return 0
    fi

    if i2c_get "${SUPPORTED_DEVICES["attiny1614"]}"; then
        add_detected_device_once "attiny1614"
    fi
    # If attiny1614 is not detected then this is a Mark II device and not
    # a DevKit device so we force back the DETECTED_DEVICES variable
    # to tas5806.
    add_detected_device_once "tas5806"
}

# Checks to see if apt-based packages are installed and installs them if needed.
# The main reason to use this over normal apt install is that it avoids sudo if
# we already have all requested packages.
# Args:
#     *ARGS : one or more requested packages
# Environment:
#     UPDATE : if this is populated also runs and apt update
# Example:
#     apt_ensure git curl htop
function apt_update_cache_is_fresh() {
    local update_valid_seconds="${OVOS_INSTALLER_APT_UPDATE_VALID_SECONDS:-21600}"
    local update_stamp="${OVOS_INSTALLER_APT_UPDATE_STAMP:-/var/tmp/ovos-installer-apt-update.stamp}"
    local now_epoch=""
    local stamp_epoch=""

    if [ "$update_valid_seconds" -le 0 ] || [ ! -f "$update_stamp" ]; then
        return 1
    fi

    now_epoch="$(date +%s 2>>"$LOG_FILE" || echo 0)"
    if command -v stat &>>"$LOG_FILE"; then
        stamp_epoch="$(stat -c %Y "$update_stamp" 2>>"$LOG_FILE" || stat -f %m "$update_stamp" 2>>"$LOG_FILE" || echo 0)"
    else
        stamp_epoch=0
    fi

    [[ "$now_epoch" =~ ^[0-9]+$ ]] || return 1
    [[ "$stamp_epoch" =~ ^[0-9]+$ ]] || return 1

    [ $((now_epoch - stamp_epoch)) -lt "$update_valid_seconds" ]
}

function apt_ensure() {
    # Note the $@ is not actually an array, but we can convert it to one
    # https://linuxize.com/post/bash-functions/#passing-arguments-to-bash-functions
    local args=("$@")
    local miss_pkgs=()
    local hit_pkgs=()
    local sudo_cmd=()
    local pkg_name
    local apt_update_stamp="${OVOS_INSTALLER_APT_UPDATE_STAMP:-/var/tmp/ovos-installer-apt-update.stamp}"
    if [ "$(whoami)" != "root" ]; then
        # Only use the sudo command if we need it (i.e. we are not root)
        sudo_cmd=("sudo")
    fi
    for pkg_name in "${args[@]}"; do
        # Check if the package is already installed or not
        if dpkg-query -W -f='${Status}' "$pkg_name" 2>/dev/null | grep -q "install ok installed"; then
            echo "Already have PKG_NAME='$pkg_name'"
            hit_pkgs+=("$pkg_name")
        else
            echo "Do not have PKG_NAME='$pkg_name'"
            miss_pkgs+=("$pkg_name")
        fi
    done
    # Install the packages if any are missing
    if [ "${#miss_pkgs[@]}" -gt 0 ]; then
        if [ -n "${UPDATE:-}" ]; then
            if apt_update_cache_is_fresh; then
                echo "Skipping apt update; package cache is still fresh"
            else
                if [ "${#sudo_cmd[@]}" -gt 0 ]; then
                    "${sudo_cmd[@]}" apt update -y
                    "${sudo_cmd[@]}" touch "$apt_update_stamp"
                else
                    apt update -y
                    touch "$apt_update_stamp"
                fi
            fi
        fi
        if [ "${#sudo_cmd[@]}" -gt 0 ]; then
            DEBIAN_FRONTEND=noninteractive "${sudo_cmd[@]}" apt install --no-install-recommends -y "${miss_pkgs[@]}"
        else
            DEBIAN_FRONTEND=noninteractive apt install --no-install-recommends -y "${miss_pkgs[@]}"
        fi
    else
        echo "No missing packages"
    fi
}

# root's ~/.ansible is Ansible's working directory when the installer runs under a
# sudo that gives root its own HOME, and an admin's collections and settings live
# there too: setup.sh reads collections from it. So it goes only when this run
# created it, noted before anything could.
function note_root_ansible_state() {
    if [ -e "${ROOT_ANSIBLE_DIR:-/root/.ansible}" ]; then
        export ROOT_ANSIBLE_EXISTED="true"
    else
        export ROOT_ANSIBLE_EXISTED="false"
    fi
}

function remove_installer_ansible_state() {
    if [ "${ROOT_ANSIBLE_EXISTED:-true}" == "false" ]; then
        rm -rf "${ROOT_ANSIBLE_DIR:-/root/.ansible}"
    fi
}

# After an uninstall: the installer's state directory, and what it created to hold
# its virtualenvs and that state. ~/.venvs goes only once nothing is left in it,
# because a user's own virtualenvs live there too. The directories on the way to
# the state directory go only when this run created them (state_directory): an
# uninstall run on a machine with nothing installed creates them again, and the
# playbook's footprint record, which takes care of them otherwise, is gone by then.
function remove_installer_state() {
    local venv_root="${RUN_AS_HOME}/.venvs"
    if [ "$(dirname "$VENV_PATH")" = "$venv_root" ]; then
        rmdir "$venv_root" &>>"$LOG_FILE" || true
    fi

    local state_directory="${RUN_AS_HOME}/.local/state/ovos"
    rm -rf "$state_directory"
    local created_from="${STATE_DIRECTORY_CREATED_FROM:-}"
    local dir
    dir="$(dirname "$state_directory")"
    if [ -n "$created_from" ]; then
        while [[ "${dir}/" == "${created_from}/"* ]]; do
            rmdir "$dir" &>>"$LOG_FILE" || break
            dir="$(dirname "$dir")"
        done
    fi
}

# This function ensures the existence and proper configuration of a
# local state directory for the OVOS environment. It sets up a
# specific directory structure and prepares an installer state file for use.
function state_directory() {
    OVOS_LOCAL_STATE_DIRECTORY="$RUN_AS_HOME/.local/state/ovos"
    export INSTALLER_STATE_FILE="$OVOS_LOCAL_STATE_DIRECTORY/installer.json"
    # The highest directory this run creates, if any. The playbook's first footprint
    # record comes after this and would otherwise take them for the user's own.
    export STATE_DIRECTORY_CREATED_FROM=""
    if [ ! -d "$OVOS_LOCAL_STATE_DIRECTORY" ]; then
        # Hand the user everything mkdir -p creates, from the highest directory that
        # was missing: on a home without ~/.local, chowning only ~/.local/state left
        # ~/.local to root, and the user could no longer remove anything from it.
        local created_from="$OVOS_LOCAL_STATE_DIRECTORY"
        while [ ! -d "$(dirname "$created_from")" ]; do
            created_from="$(dirname "$created_from")"
        done
        mkdir -p "$OVOS_LOCAL_STATE_DIRECTORY" &>>"$LOG_FILE"
        chown -R "$RUN_AS":"${RUN_AS_GROUP:-$RUN_AS}" "$created_from" &>>"$LOG_FILE"
        STATE_DIRECTORY_CREATED_FROM="$created_from"
    fi
    if [ -f "$INSTALLER_STATE_FILE" ]; then
        [ -s "$INSTALLER_STATE_FILE" ] || rm "$INSTALLER_STATE_FILE" &>>"$LOG_FILE"
    fi

    # Persist the latest detected I2C devices to make re-runs resilient even
    # when live probing is transiently unavailable.
    if command -v jq &>>"$LOG_FILE"; then
        local state_tmp=""
        local i2c_devices_json="[]"
        local detected_device=""
        local -a detected_devices_to_store=()

        for detected_device in atmega328p attiny1614 tas5806; do
            if has_detected_device "$detected_device"; then
                detected_devices_to_store+=("$detected_device")
            fi
        done

        if [ "${#detected_devices_to_store[@]}" -gt 0 ]; then
            i2c_devices_json="$(jq -c -n '$ARGS.positional' --args "${detected_devices_to_store[@]}" 2>>"$LOG_FILE" || echo "[]")"
        fi

        if state_tmp="$(mktemp "${TMPDIR:-/tmp}/ovos-installer-state.XXXXXX" 2>>"$LOG_FILE")"; then
            if [ -f "$INSTALLER_STATE_FILE" ] && \
                jq --argjson i2c_devices "$i2c_devices_json" \
                    'if type=="object" then . else {} end | .i2c_devices = $i2c_devices' \
                    "$INSTALLER_STATE_FILE" >"$state_tmp" 2>>"$LOG_FILE"; then
                mv -f "$state_tmp" "$INSTALLER_STATE_FILE"
            elif jq -n --argjson i2c_devices "$i2c_devices_json" \
                '{i2c_devices: $i2c_devices}' >"$state_tmp" 2>>"$LOG_FILE"; then
                mv -f "$state_tmp" "$INSTALLER_STATE_FILE"
            else
                rm -f "$state_tmp"
            fi
        fi
    fi
}

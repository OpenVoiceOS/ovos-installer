#!/usr/bin/env bats

function setup() {
    load "$HOME/shell-testing/test_helper/bats-support/load"
    load "$HOME/shell-testing/test_helper/bats-assert/load"

    load whiptail_menu.bash
    load ../../utils/constants.sh

    # TUI defaults used by the scripts
    export LOCALE="en-us"
    # shellcheck source=tui/locales/en-us/misc.sh
    source tui/locales/en-us/misc.sh

    LOG_FILE="$(mktemp)"
    INSTALLER_STATE_FILE="$(mktemp)"
    rm -f "$INSTALLER_STATE_FILE"
    WHIPTAIL_SPY_FILE="$(mktemp)"
    WHIPTAIL_DIALOG_FILE="$(mktemp)"
    WHIPTAIL_INPUT_QUEUE_FILE="$(mktemp)"
    RUN_AS_HOME="$(mktemp -d)"

    export EXISTING_INSTANCE="false"
    export ARCH="x86_64"
    export RASPBERRYPI_MODEL="N/A"
    export DISTRO_NAME="ubuntu"
    DETECTED_DEVICES=()

    # Whiptail spy values (written from subshells via $WHIPTAIL_SPY_FILE)
    WHIPTAIL_FORCE_SELECTION=""
    WHIPTAIL_PREFERRED_TAGS=""
    WHIPTAIL_FORCE_YESNO_STATUS="0"
    printf '%s\n' "list_height=0" "option_count=0" "tags=" >"$WHIPTAIL_SPY_FILE"
    : >"$WHIPTAIL_DIALOG_FILE"
    : >"$WHIPTAIL_INPUT_QUEUE_FILE"

    # Minimal whiptail stub that validates list arguments and returns a selection.
    whiptail() {
        local args=("$@")
        whiptail_menu_to_radiolist args
        local j k
        local dialog_type=""
        local dialog_title=""

        for ((j = 0; j < ${#args[@]}; j++)); do
            case "${args[$j]}" in
                --inputbox|--passwordbox|--yesno|--msgbox|--checklist|--radiolist)
                    dialog_type="${args[$j]}"
                    ;;
                --title)
                    dialog_title="${args[$((j + 1))]}"
                    ;;
            esac
        done

        case "$dialog_type" in
            --inputbox)
                local default_value="${args[$(( ${#args[@]} - 1 ))]}"
                local response="$default_value"
                if whiptail_queue_has_response; then
                    response="$(whiptail_dequeue_response)"
                fi
                case "$response" in
                    __DEFAULT__)
                        response="$default_value"
                        ;;
                    __EMPTY__)
                        response=""
                        ;;
                esac
                printf '%s\t%s\t%s\t%s\t%s\n' "inputbox" "$dialog_title" "$default_value" "$response" "0" >>"$WHIPTAIL_DIALOG_FILE"
                printf '%s\n' "$response" >&2
                return 0
                ;;
            --passwordbox)
                local response=""
                if whiptail_queue_has_response; then
                    response="$(whiptail_dequeue_response)"
                fi
                case "$response" in
                    __EMPTY__)
                        response=""
                        ;;
                esac
                printf '%s\t%s\t%s\t%s\t%s\n' "passwordbox" "$dialog_title" "" "<redacted>" "0" >>"$WHIPTAIL_DIALOG_FILE"
                printf '%s\n' "$response" >&2
                return 0
                ;;
            --yesno)
                local dialog_body="${args[$(( ${#args[@]} - 3 ))]}"
                dialog_body="${dialog_body//$'\n'/\\n}"
                printf '%s\t%s\t%s\t%s\t%s\n' "yesno" "$dialog_title" "" "$dialog_body" "$WHIPTAIL_FORCE_YESNO_STATUS" >>"$WHIPTAIL_DIALOG_FILE"
                return "$WHIPTAIL_FORCE_YESNO_STATUS"
                ;;
            --msgbox)
                local dialog_body="${args[$(( ${#args[@]} - 3 ))]}"
                dialog_body="${dialog_body//$'\n'/\\n}"
                printf '%s\t%s\t%s\t%s\t%s\n' "msgbox" "$dialog_title" "" "$dialog_body" "0" >>"$WHIPTAIL_DIALOG_FILE"
                return 0
                ;;
        esac

        # Find the "height width list-height" triple that precedes (tag item status)*.
        for ((j = 0; j + 5 < ${#args[@]}; j++)); do
            if [[ "${args[$j]}" =~ ^[0-9]+$ && "${args[$((j + 1))]}" =~ ^[0-9]+$ && "${args[$((j + 2))]}" =~ ^[0-9]+$ ]]; then
                local options_start=$((j + 3))
                local remaining=$(( ${#args[@]} - options_start ))

                if (( remaining >= 3 && remaining % 3 == 0 )); then
                    # Validate status fields and collect tags.
                    local -a parsed_tags=()
                    local -a parsed_statuses=()
                    for ((k = options_start; k < ${#args[@]}; k += 3)); do
                        local tag="${args[$k]}"
                        local status="${args[$((k + 2))]}"

                        # Tag must be non-empty to avoid blank lists.
                        if [ -z "$tag" ]; then
                            echo "whiptail: empty tag detected" >&2
                            return 2
                        fi

                        case "$status" in
                            on|off|ON|OFF) ;;
                            *)
                                echo "whiptail: invalid status '$status'" >&2
                                return 2
                                ;;
                        esac

                        parsed_tags+=("$tag")
                        parsed_statuses+=("${status^^}")
                    done

                    local parsed_list_height="${args[$((j + 2))]}"
                    local parsed_option_count="$(( remaining / 3 ))"

                    if [ "$parsed_list_height" -lt 1 ]; then
                        echo "whiptail: list-height must be >= 1" >&2
                        return 2
                    fi

                    # Persist parsed args to a file because whiptail is called in a subshell.
                    {
                        printf 'list_height=%s\n' "$parsed_list_height"
                        printf 'option_count=%s\n' "$parsed_option_count"
                        printf 'tags=%s\n' "${parsed_tags[*]}"
                        printf 'statuses=%s\n' "${parsed_statuses[*]}"
                    } >"$WHIPTAIL_SPY_FILE"

                    # A walk through several screens cannot use one forced
                    # selection, and hard-coding a sequence would break every
                    # time a screen is added. Name the tags a walk wants and
                    # take the first one a given screen actually offers.
                    local selection=""
                    if [ -n "${WHIPTAIL_FORCE_SELECTION:-}" ]; then
                        selection="$WHIPTAIL_FORCE_SELECTION"
                    elif [ -n "${WHIPTAIL_PREFERRED_TAGS:-}" ]; then
                        local preferred
                        for preferred in $WHIPTAIL_PREFERRED_TAGS; do
                            for tag in "${parsed_tags[@]}"; do
                                if [ "$tag" == "$preferred" ]; then
                                    selection="$tag"
                                    break 2
                                fi
                            done
                        done
                    fi
                    if [ -z "$selection" ]; then
                        selection="${parsed_tags[0]}"
                    fi
                    printf '%s\t%s\t%s\t%s\t%s\n' "${dialog_type#--}" "$dialog_title" "" "$selection" "0" >>"$WHIPTAIL_DIALOG_FILE"
                    printf '%s\n' "$selection" >&2
                    return 0
                fi
            fi
        done

        # Non-list dialogs: succeed with no output.
        return 0
    }
    export -f whiptail whiptail_queue_has_response whiptail_dequeue_response

    # Scratch locale directory for tests that need a locale of their own. Such a
    # test calls scratch_checkout first: the other test files read tui/locales.
    SCRATCH_LOCALE_DIR="tui/locales/zz-test"

    # setup.sh leaves nounset on for the whole TUI, so the screens have to be
    # exercised the way the installer actually runs them. Without this the
    # tests only ever see variables the test itself has set, which is how the
    # INSTANCE_TYPE crash in #567 reached users.
    set -u
}

# Work in a copy of the screens, so that a locale added here is seen by this test only.
function scratch_checkout() {
    cp -R tui utils "$BATS_TEST_TMPDIR/"
    cd "$BATS_TEST_TMPDIR" || return 1
}

function spy_value() {
    local key="$1"
    awk -F= -v k="$key" '$1==k {print $2; exit}' "$WHIPTAIL_SPY_FILE"
}

function whiptail_queue_has_response() {
    [ -s "$WHIPTAIL_INPUT_QUEUE_FILE" ]
}

function whiptail_dequeue_response() {
    local response
    local queue_tmp

    response="$(sed -n '1p' "$WHIPTAIL_INPUT_QUEUE_FILE")"
    queue_tmp="$(mktemp)"
    sed '1d' "$WHIPTAIL_INPUT_QUEUE_FILE" >"$queue_tmp"
    mv -f "$queue_tmp" "$WHIPTAIL_INPUT_QUEUE_FILE"
    printf '%s' "$response"
}

function queue_whiptail_response() {
    printf '%s\n' "$1" >>"$WHIPTAIL_INPUT_QUEUE_FILE"
}

function dialog_value() {
    local dialog_kind="$1"
    local dialog_title="$2"
    local field="$3"
    local column=0

    case "$field" in
        default)
            column=3
            ;;
        response)
            column=4
            ;;
        status)
            column=5
            ;;
        *)
            echo "unsupported dialog field: $field" >&2
            return 1
            ;;
    esac

    awk -F '\t' -v kind="$dialog_kind" -v title="$dialog_title" -v col="$column" '
        $1 == kind && $2 == title {value = $col}
        END {
            gsub(/\\n/, "\n", value)
            print value
        }
    ' "$WHIPTAIL_DIALOG_FILE"
}

@test "channels: shows all options when navigating back in a new install" {
    printf '%s\n' '{"channel":"testing"}' >"$INSTALLER_STATE_FILE"
    EXISTING_INSTANCE="false"
    WHIPTAIL_FORCE_SELECTION="testing"

    # shellcheck source=tui/channels.sh
    source tui/channels.sh

    assert_equal "$(spy_value option_count)" "2"
    assert_equal "$(spy_value list_height)" "4"
}

@test "channels: locks selection for an existing install" {
    printf '%s\n' '{"channel":"testing"}' >"$INSTALLER_STATE_FILE"
    EXISTING_INSTANCE="true"
    WHIPTAIL_FORCE_SELECTION="testing"

    # shellcheck source=tui/channels.sh
    source tui/channels.sh

    assert_equal "$(spy_value option_count)" "1"
    assert_equal "$(spy_value list_height)" "4"
}

@test "channels: hides non-alpha channels on Mark 2/DevKit hardware" {
    EXISTING_INSTANCE="false"
    RASPBERRYPI_MODEL="Raspberry Pi 4"
    DETECTED_DEVICES=("tas5806")
    WHIPTAIL_FORCE_SELECTION="alpha"

    # shellcheck source=tui/channels.sh
    source tui/channels.sh

    assert_equal "$(spy_value option_count)" "1"
    assert_equal "$(spy_value list_height)" "4"
    assert_equal "$(spy_value tags)" "alpha"
}

@test "telemetry: declining prompt keeps installer flow alive and disables telemetry" {
    WHIPTAIL_FORCE_SELECTION="no"

    # shellcheck source=tui/telemetry.sh
    source tui/telemetry.sh

    assert_equal "$SHARE_TELEMETRY" "false"
}

@test "usage telemetry: declining prompt keeps installer flow alive and disables usage telemetry" {
    WHIPTAIL_FORCE_SELECTION="no"

    # shellcheck source=tui/usage_telemetry.sh
    source tui/usage_telemetry.sh

    assert_equal "$SHARE_USAGE_TELEMETRY" "false"
}

@test "usage telemetry: falls back to English when the selected locale is incomplete" {
    LOCALE="missing-locale"

    # shellcheck source=tui/usage_telemetry.sh
    source tui/usage_telemetry.sh

    assert_equal "$TITLE" "Open Voice OS Installation - Usage Metrics"
    run grep -F -q $'radiolist\tOpen Voice OS Installation - Usage Metrics' "$WHIPTAIL_DIALOG_FILE"
    assert_success
}

@test "usage telemetry: loads the Portuguese translation" {
    LOCALE="pt-pt"

    # shellcheck source=tui/usage_telemetry.sh
    source tui/usage_telemetry.sh

    assert_equal "$TITLE" "Instalação do Open Voice OS - Métricas de utilização"
    run grep -F -q $'radiolist\tInstalação do Open Voice OS - Métricas de utilização' "$WHIPTAIL_DIALOG_FILE"
    assert_success
}

@test "channels: keeps testing channel on Raspberry Pi 5 tas5806 false positives" {
    EXISTING_INSTANCE="false"
    RASPBERRYPI_MODEL="Raspberry Pi 5"
    DETECTED_DEVICES=("tas5806")
    WHIPTAIL_FORCE_SELECTION="testing"

    # shellcheck source=tui/channels.sh
    source tui/channels.sh

    assert_equal "$(spy_value option_count)" "2"
    assert_equal "$(spy_value tags)" "testing alpha"
}

@test "detection: Raspberry Pi 400 tas5806 does not present as Mark II" {
    RASPBERRYPI_MODEL="Raspberry Pi 400 Rev 1.0"
    DETECTED_DEVICES=("tas5806")
    DISTRO_VERSION="Debian GNU/Linux 13 (trixie)"
    KERNEL="6.12.0"
    PYTHON="Python 3.11"
    CPU_IS_CAPABLE="true"
    VENV_PATH="/home/test/.venvs/ovos-installer"
    SOUND_SERVER="PipeWire"
    DISPLAY_SERVER="N/A"

    # shellcheck source=tui/detection.sh
    source tui/detection.sh

    assert_equal "$HARDWARE_DETECTED" "N/A"
}

@test "hardware confirmation: declining ambiguous Pi 4 mark2 candidate keeps generic flow" {
    RASPBERRYPI_MODEL="Raspberry Pi 4"
    DETECTED_DEVICES=("tas5806")
    WHIPTAIL_FORCE_YESNO_STATUS="1"

    # shellcheck source=tui/hardware_confirmation.sh
    source tui/hardware_confirmation.sh

    run jq -r '.hardware_confirmation' "$INSTALLER_STATE_FILE"
    assert_success
    assert_output "generic"

    run jq -e '.i2c_devices == []' "$INSTALLER_STATE_FILE"
    assert_success

    run grep -F -q $'yesno\tOpen Voice OS Installation - Hardware Check' "$WHIPTAIL_DIALOG_FILE"
    assert_success

    run dialog_value "yesno" "Open Voice OS Installation - Hardware Check" response
    assert_success
    assert_output --partial $'A Raspberry Pi 4 with a TAS5806 audio device was detected.\n\nThis can be a Mycroft Mark II'

    RASPBERRYPI_MODEL="Raspberry Pi 4"
    EXISTING_INSTANCE="false"
    INSTANCE_TYPE=""
    WHIPTAIL_FORCE_SELECTION="containers"

    # shellcheck source=tui/methods.sh
    source tui/methods.sh

    assert_equal "$(spy_value option_count)" "2"
    assert_equal "$(spy_value tags)" "containers virtualenv"

    # shellcheck source=tui/detection.sh
    source tui/detection.sh
    assert_equal "$HARDWARE_DETECTED" "N/A"
}

@test "hardware state: HARDWARE_MODEL fallback restores mark2 family flags" {
    RASPBERRYPI_MODEL="N/A"
    DETECTED_DEVICES=()
    HARDWARE_MODEL="Mycroft DevKit"

    # shellcheck source=tui/hardware_state.sh
    source tui/hardware_state.sh

    assert_equal "$TUI_HARDWARE_DETECTED" "Mycroft DevKit"
    assert_equal "$TUI_MARK2_OR_DEVKIT_DETECTED" "true"
    assert_equal "$TUI_DEVKIT_DETECTED" "true"

    DISTRO_NAME="debian"
    DISTRO_VERSION_ID="13"
    DISTRO_VERSION="Debian GNU/Linux 13 (trixie)"
    PROFILE="ovos"
    WHIPTAIL_FORCE_SELECTION="alpha"

    # shellcheck source=tui/channels.sh
    source tui/channels.sh
    assert_equal "$(spy_value option_count)" "1"
    assert_equal "$(spy_value tags)" "alpha"

    EXISTING_INSTANCE="false"
    INSTANCE_TYPE=""
    WHIPTAIL_FORCE_SELECTION="virtualenv"

    # shellcheck source=tui/methods.sh
    source tui/methods.sh
    assert_equal "$(spy_value option_count)" "1"
    assert_equal "$(spy_value tags)" "virtualenv"
}

@test "hardware confirmation: confirming devkit persists family detection before summary screens" {
    RASPBERRYPI_MODEL="Raspberry Pi 4"
    DISTRO_NAME="debian"
    DISTRO_VERSION_ID="13"
    DISTRO_VERSION="Debian GNU/Linux 13 (trixie)"
    DETECTED_DEVICES=("attiny1614" "tas5806")
    WHIPTAIL_FORCE_YESNO_STATUS="0"

    # shellcheck source=tui/hardware_confirmation.sh
    source tui/hardware_confirmation.sh

    run jq -r '.hardware_confirmation' "$INSTALLER_STATE_FILE"
    assert_success
    assert_output "devkit"

    run jq -e '(.i2c_devices | sort) == ["attiny1614","tas5806"]' "$INSTALLER_STATE_FILE"
    assert_success

    assert_equal "$CHANNEL" "alpha"
    assert_equal "$DISPLAY_SERVER" "eglfs"

    # shellcheck source=tui/detection.sh
    source tui/detection.sh
    assert_equal "$HARDWARE_DETECTED" "Mycroft DevKit"
}

@test "hardware confirmation: persisted generic choice skips re-prompt and strips stale mark2 state" {
    printf '%s\n' '{"hardware_confirmation":"generic","i2c_devices":["tas5806"]}' >"$INSTALLER_STATE_FILE"
    RASPBERRYPI_MODEL="Raspberry Pi 4"
    DETECTED_DEVICES=("tas5806")

    # shellcheck source=tui/hardware_confirmation.sh
    source tui/hardware_confirmation.sh

    run grep -F -q $'yesno\tOpen Voice OS Installation - Hardware Check' "$WHIPTAIL_DIALOG_FILE"
    assert_failure

    run jq -e '.i2c_devices == []' "$INSTALLER_STATE_FILE"
    assert_success

    RASPBERRYPI_MODEL="Raspberry Pi 4"
    WHIPTAIL_FORCE_SELECTION="testing"

    # shellcheck source=tui/channels.sh
    source tui/channels.sh

    assert_equal "$(spy_value option_count)" "2"
    assert_equal "$(spy_value tags)" "testing alpha"
}

@test "hardware confirmation: explicit generic override skips prompt and keeps generic flow" {
    RASPBERRYPI_MODEL="Raspberry Pi 4"
    DETECTED_DEVICES=("tas5806")
    HARDWARE_CONFIRMATION="generic"

    # shellcheck source=tui/hardware_confirmation.sh
    source tui/hardware_confirmation.sh

    run grep -F -q $'yesno\tOpen Voice OS Installation - Hardware Check' "$WHIPTAIL_DIALOG_FILE"
    assert_failure

    run jq -r '.hardware_confirmation' "$INSTALLER_STATE_FILE"
    assert_success
    assert_output "generic"

    run jq -e '.i2c_devices == []' "$INSTALLER_STATE_FILE"
    assert_success

    unset HARDWARE_CONFIRMATION
}

@test "hardware confirmation: invalid persisted mark2 choice on Raspberry Pi 5 is normalized back to generic" {
    printf '%s\n' '{"hardware_confirmation":"mark2","i2c_devices":["tas5806"]}' >"$INSTALLER_STATE_FILE"
    RASPBERRYPI_MODEL="Raspberry Pi 5"
    DETECTED_DEVICES=("tas5806")

    # shellcheck source=tui/hardware_confirmation.sh
    source tui/hardware_confirmation.sh

    run grep -F -q $'yesno\tOpen Voice OS Installation - Hardware Check' "$WHIPTAIL_DIALOG_FILE"
    assert_failure

    run jq -r '.hardware_confirmation' "$INSTALLER_STATE_FILE"
    assert_success
    assert_output "generic"

    run jq -e '.i2c_devices == []' "$INSTALLER_STATE_FILE"
    assert_success
}

@test "hardware confirmation: persisted mark2 choice restores mark2 restrictions when live probe misses" {
    printf '%s\n' '{"hardware_confirmation":"mark2","i2c_devices":[]}' >"$INSTALLER_STATE_FILE"
    RASPBERRYPI_MODEL="Raspberry Pi 4"
    DISTRO_NAME="debian"
    DISTRO_VERSION_ID="13"
    DISTRO_VERSION="Debian GNU/Linux 13 (trixie)"
    DETECTED_DEVICES=()

    # shellcheck source=tui/hardware_confirmation.sh
    source tui/hardware_confirmation.sh

    assert_equal "$CHANNEL" "alpha"
    assert_equal "$DISPLAY_SERVER" "eglfs"

    RASPBERRYPI_MODEL="Raspberry Pi 4"
    EXISTING_INSTANCE="false"
    INSTANCE_TYPE=""
    WHIPTAIL_FORCE_SELECTION="virtualenv"

    # shellcheck source=tui/methods.sh
    source tui/methods.sh

    assert_equal "$(spy_value option_count)" "1"
    assert_equal "$(spy_value tags)" "virtualenv"

    # shellcheck source=tui/detection.sh
    source tui/detection.sh
    assert_equal "$HARDWARE_DETECTED" "Mycroft Mark II"
}

@test "profiles: shows all options when navigating back in a new install" {
    printf '%s\n' '{"profile":"ovos"}' >"$INSTALLER_STATE_FILE"
    EXISTING_INSTANCE="false"
    WHIPTAIL_FORCE_SELECTION="ovos"

    # shellcheck source=tui/profiles.sh
    source tui/profiles.sh

    assert_equal "$(spy_value option_count)" "4"
    assert_equal "$(spy_value list_height)" "4"
}

@test "profiles: locks selection for an existing install" {
    printf '%s\n' '{"profile":"ovos"}' >"$INSTALLER_STATE_FILE"
    EXISTING_INSTANCE="true"
    WHIPTAIL_FORCE_SELECTION="ovos"

    # shellcheck source=tui/profiles.sh
    source tui/profiles.sh

    assert_equal "$(spy_value option_count)" "1"
    assert_equal "$(spy_value list_height)" "4"
}

@test "methods: never renders an empty radiolist (guards invalid INSTANCE_TYPE)" {
    EXISTING_INSTANCE="true"
    INSTANCE_TYPE="not-a-method"
    WHIPTAIL_FORCE_SELECTION="virtualenv"

    # shellcheck source=tui/methods.sh
    source tui/methods.sh

    # On x86_64 with no other restrictions, both methods are available.
    assert_equal "$(spy_value option_count)" "2"
    assert_equal "$(spy_value list_height)" "4"
}

@test "methods: hides containers on macOS" {
    DISTRO_NAME="macos"
    EXISTING_INSTANCE="false"
    INSTANCE_TYPE=""
    WHIPTAIL_FORCE_SELECTION="virtualenv"

    # shellcheck source=tui/methods.sh
    source tui/methods.sh

    assert_equal "$(spy_value option_count)" "1"
    assert_equal "$(spy_value list_height)" "4"
    assert_equal "$(spy_value tags)" "virtualenv"
}

@test "methods: keeps containers hidden on macOS for existing container installs" {
    DISTRO_NAME="macos"
    EXISTING_INSTANCE="true"
    INSTANCE_TYPE="containers"
    WHIPTAIL_FORCE_SELECTION="virtualenv"

    # shellcheck source=tui/methods.sh
    source tui/methods.sh

    assert_equal "$(spy_value option_count)" "1"
    assert_equal "$(spy_value list_height)" "4"
    assert_equal "$(spy_value tags)" "virtualenv"
}

@test "methods: hides containers on Mark 2 hardware" {
    EXISTING_INSTANCE="false"
    INSTANCE_TYPE=""
    RASPBERRYPI_MODEL="Raspberry Pi 4"
    DETECTED_DEVICES=("tas5806")
    WHIPTAIL_FORCE_SELECTION="virtualenv"

    # shellcheck source=tui/methods.sh
    source tui/methods.sh

    assert_equal "$(spy_value option_count)" "1"
    assert_equal "$(spy_value list_height)" "4"
    assert_equal "$(spy_value tags)" "virtualenv"
}

@test "methods: keeps containers on Raspberry Pi 5 tas5806 false positives" {
    EXISTING_INSTANCE="false"
    INSTANCE_TYPE=""
    RASPBERRYPI_MODEL="Raspberry Pi 5"
    DETECTED_DEVICES=("tas5806")
    WHIPTAIL_FORCE_SELECTION="virtualenv"

    # shellcheck source=tui/methods.sh
    source tui/methods.sh

    assert_equal "$(spy_value option_count)" "2"
    assert_equal "$(spy_value tags)" "containers virtualenv"
}

@test "methods: keeps containers hidden on Mark 2 for existing container installs" {
    EXISTING_INSTANCE="true"
    INSTANCE_TYPE="containers"
    RASPBERRYPI_MODEL="Raspberry Pi 4"
    DETECTED_DEVICES=("tas5806")
    WHIPTAIL_FORCE_SELECTION="virtualenv"

    # shellcheck source=tui/methods.sh
    source tui/methods.sh

    assert_equal "$(spy_value option_count)" "1"
    assert_equal "$(spy_value list_height)" "4"
    assert_equal "$(spy_value tags)" "virtualenv"
}

@test "methods: applies Mark 2 restriction to DevKit detection" {
    EXISTING_INSTANCE="false"
    INSTANCE_TYPE=""
    RASPBERRYPI_MODEL="Raspberry Pi 4"
    DETECTED_DEVICES=("attiny1614" "tas5806")
    WHIPTAIL_FORCE_SELECTION="virtualenv"

    # shellcheck source=tui/methods.sh
    source tui/methods.sh

    assert_equal "$(spy_value option_count)" "1"
    assert_equal "$(spy_value list_height)" "4"
    assert_equal "$(spy_value tags)" "virtualenv"
}

@test "features: checklist always has non-zero list-height and options" {
    printf '%s\n' '{"profile":"ovos","channel":"testing","features":["skills"]}' >"$INSTALLER_STATE_FILE"
    PROFILE="ovos"
    WHIPTAIL_FORCE_SELECTION="skills"

    # shellcheck source=tui/features.sh
    source tui/features.sh

    assert_equal "$(spy_value option_count)" "4"
    assert_equal "$(spy_value list_height)" "4"
}

@test "features: shows GUI on Debian Trixie Mark 2 hardware and enables it when selected" {
    PROFILE="ovos"
    DISTRO_NAME="debian"
    DISTRO_VERSION_ID="13"
    DISTRO_VERSION="Debian GNU/Linux 13 (trixie)"
    RASPBERRYPI_MODEL="Raspberry Pi 4"
    DETECTED_DEVICES=("tas5806")
    WHIPTAIL_FORCE_SELECTION=$'skills\ngui'

    # shellcheck source=tui/features.sh
    source tui/features.sh

    assert_equal "$(spy_value option_count)" "5"
    tags="$(spy_value tags)"
    if [[ "$tags" != *gui* ]]; then
        echo "expected gui in tag list: $tags" >&2
        return 1
    fi
    assert_equal "$FEATURE_GUI" "true"
}

@test "features: keeps GUI hidden on Raspberry Pi 5 tas5806 false positives" {
    PROFILE="ovos"
    DISTRO_NAME="debian"
    DISTRO_VERSION_ID="13"
    DISTRO_VERSION="Debian GNU/Linux 13 (trixie)"
    RASPBERRYPI_MODEL="Raspberry Pi 5"
    DETECTED_DEVICES=("tas5806")
    WHIPTAIL_FORCE_SELECTION="skills"

    # shellcheck source=tui/features.sh
    source tui/features.sh

    tags="$(spy_value tags)"
    if [[ "$tags" == *gui* ]]; then
        echo "did not expect gui in tag list: $tags" >&2
        return 1
    fi
    assert_equal "$FEATURE_GUI" "false"
}

@test "features: honors persisted GUI disabled state on Debian Trixie Mark 2 hardware" {
    printf '%s\n' '{"profile":"ovos","channel":"testing","features":["skills"],"feature_gui_selected":false}' >"$INSTALLER_STATE_FILE"
    PROFILE="ovos"
    DISTRO_NAME="debian"
    DISTRO_VERSION_ID="13"
    DISTRO_VERSION="Debian GNU/Linux 13 (trixie)"
    RASPBERRYPI_MODEL="Raspberry Pi 4"
    DETECTED_DEVICES=("tas5806")
    WHIPTAIL_FORCE_SELECTION="skills"

    # shellcheck source=tui/features.sh
    source tui/features.sh

    assert_equal "$FEATURE_GUI" "false"
}

@test "features: legacy state defaults GUI to ON on Debian Trixie Mark 2 hardware" {
    printf '%s\n' '{"profile":"ovos","channel":"testing","features":["skills"]}' >"$INSTALLER_STATE_FILE"
    PROFILE="ovos"
    DISTRO_NAME="debian"
    DISTRO_VERSION_ID="13"
    DISTRO_VERSION="Debian GNU/Linux 13 (trixie)"
    RASPBERRYPI_MODEL="Raspberry Pi 4"
    DETECTED_DEVICES=("tas5806")
    WHIPTAIL_FORCE_SELECTION=$'skills\ngui'

    # shellcheck source=tui/features.sh
    source tui/features.sh

    assert_equal "$(spy_value statuses)" "ON OFF ON OFF OFF"
    assert_equal "$FEATURE_GUI" "true"
}

@test "features: invalid persisted GUI type falls back to Mark 2 default ON" {
    printf '%s\n' '{"profile":"ovos","channel":"testing","features":["skills"],"feature_gui_selected":"false"}' >"$INSTALLER_STATE_FILE"
    PROFILE="ovos"
    DISTRO_NAME="debian"
    DISTRO_VERSION_ID="13"
    DISTRO_VERSION="Debian GNU/Linux 13 (trixie)"
    RASPBERRYPI_MODEL="Raspberry Pi 4"
    DETECTED_DEVICES=("tas5806")
    WHIPTAIL_FORCE_SELECTION=$'skills\ngui'

    # shellcheck source=tui/features.sh
    source tui/features.sh

    assert_equal "$(spy_value statuses)" "ON OFF ON OFF OFF"
    assert_equal "$FEATURE_GUI" "true"
}

@test "features: shows Home Assistant option for containers installs" {
    printf '%s\n' '{"profile":"ovos","channel":"testing","features":["skills"]}' >"$INSTALLER_STATE_FILE"
    PROFILE="ovos"
    METHOD="containers"
    WHIPTAIL_FORCE_SELECTION="skills"

    # shellcheck source=tui/features.sh
    source tui/features.sh

    assert_equal "$(spy_value option_count)" "4"
    assert_equal "$(spy_value list_height)" "4"

    tags="$(spy_value tags)"
    if [[ "$tags" != *homeassistant* ]]; then
        echo "expected homeassistant in tag list: $tags" >&2
        return 1
    fi
    if [[ "$tags" != *llm* ]]; then
        echo "expected llm in tag list: $tags" >&2
        return 1
    fi
}

@test "features: selecting llm enables feature with preseeded configuration" {
    printf '%s\n' '{"profile":"ovos","channel":"testing","features":["skills"]}' >"$INSTALLER_STATE_FILE"
    PROFILE="ovos"
    METHOD="virtualenv"
    LLM_API_URL="https://llama.smartgic.io/v1"
    LLM_API_KEY="sk-test"
    LLM_MODEL="gpt-4o-mini"
    LLM_PERSONA="helpful, creative, clever, and very friendly."
    WHIPTAIL_FORCE_SELECTION=$'skills\nllm'

    # shellcheck source=tui/features.sh
    source tui/features.sh

    assert_equal "$FEATURE_LLM" "true"
}

@test "features: truncates long descriptions to fit checklist width" {
    PROFILE="ovos"
    METHOD="virtualenv"
    DISTRO_NAME="debian"
    DISTRO_VERSION_ID="13"
    DISTRO_VERSION="Debian GNU/Linux 13 (trixie)"
    RASPBERRYPI_MODEL="Raspberry Pi 4"
    DETECTED_DEVICES=("tas5806")
    TUI_WINDOW_WIDTH="80"
    WHIPTAIL_FORCE_SELECTION="skills"

    # shellcheck source=tui/features.sh
    source tui/features.sh

    local fitted_llm
    local long_description
    local max_length
    long_description="Enable AI fallback for OVOS Persona with a deliberately overlong description that should never fit on a checklist row without truncation"
    fitted_llm="$(tui_features_fit_checklist_text "llm" "$long_description")"
    max_length=$(( TUI_WINDOW_WIDTH - 3 - 22 ))

    if [ "${#fitted_llm}" -gt "$max_length" ]; then
        echo "expected fitted checklist item <= ${max_length} chars, got ${#fitted_llm}: ${fitted_llm}" >&2
        return 1
    fi

    if [ "${#fitted_llm}" -ge "${#long_description}" ]; then
        echo "expected fitted checklist item to be truncated: ${fitted_llm}" >&2
        return 1
    fi

    [[ "$fitted_llm" == *"..." ]]
}

@test "features: truncates UTF-8 descriptions without splitting characters" {
    TUI_WINDOW_WIDTH="38"

    # shellcheck source=tui/features.sh
    source tui/features.sh

    local fitted_utf8
    fitted_utf8="$(tui_features_fit_checklist_text "llm" "ÄÖÜéàç persona conversación guiada muy larga")"

    assert_equal "$fitted_utf8" "ÄÖÜéàç persona conver..."
}

@test "llm: guided setup persists reply tuning values" {
    METHOD="virtualenv"
    queue_whiptail_response "https://llama.smartgic.io/v1"
    queue_whiptail_response "sk-test"
    queue_whiptail_response "qwen3-nothink:latest"
    queue_whiptail_response "Respond in plain spoken English for a voice assistant. Keep replies concise."
    queue_whiptail_response "300"
    queue_whiptail_response "0.2"
    queue_whiptail_response "0.1"

    # shellcheck source=tui/llm.sh
    source tui/llm.sh

    assert_equal "$FEATURE_LLM" "true"
    assert_equal "$LLM_API_URL" "https://llama.smartgic.io/v1"
    assert_equal "$LLM_MODEL" "qwen3-nothink:latest"
    assert_equal "$LLM_MAX_TOKENS" "300"
    assert_equal "$LLM_TEMPERATURE" "0.2"
    assert_equal "$LLM_TOP_P" "0.1"

    run jq -r '"\(.llm.api_url)|\(.llm.model)|\(.llm.max_tokens|tostring)|\(.llm.temperature|tostring)|\(.llm.top_p|tostring)"' "$INSTALLER_STATE_FILE"
    assert_success
    assert_output "https://llama.smartgic.io/v1|qwen3-nothink:latest|300|0.2|0.1"

    run jq -r '"\(.llm.max_tokens|type)|\(.llm.temperature|type)|\(.llm.top_p|type)"' "$INSTALLER_STATE_FILE"
    assert_success
    assert_output "number|number|number"
}

@test "llm: invalid url shows the URL-specific validation message" {
    METHOD="virtualenv"
    queue_whiptail_response "invalid://url"
    queue_whiptail_response "https://llama.smartgic.io/v1"
    queue_whiptail_response "sk-test"
    queue_whiptail_response "qwen3-nothink:latest"
    queue_whiptail_response "Respond in plain spoken English for a voice assistant. Keep replies concise."
    queue_whiptail_response "300"
    queue_whiptail_response "0.2"
    queue_whiptail_response "0.1"

    # shellcheck source=tui/llm.sh
    source tui/llm.sh

    local invalid_message
    invalid_message="$(dialog_value msgbox "$LLM_TITLE_INVALID" response)"

    assert_equal "$FEATURE_LLM" "true"
    [[ "$invalid_message" == *"Invalid URL."* ]]
    [[ "$invalid_message" == *"Please provide a valid OpenAI-compatible API URL."* ]]
}

@test "llm: restores persisted defaults for reply tuning prompts" {
    printf '%s\n' '{"llm":{"api_url":"https://llama.smartgic.io/v1","model":"qwen3-nothink:latest","persona":"Respond briefly and clearly.","max_tokens":"450","temperature":"0.4","top_p":"0.7"}}' >"$INSTALLER_STATE_FILE"
    METHOD="virtualenv"
    queue_whiptail_response "__DEFAULT__"
    queue_whiptail_response "sk-from-state"
    queue_whiptail_response "__DEFAULT__"
    queue_whiptail_response "__DEFAULT__"
    queue_whiptail_response "__DEFAULT__"
    queue_whiptail_response "__DEFAULT__"
    queue_whiptail_response "__DEFAULT__"

    # shellcheck source=tui/llm.sh
    source tui/llm.sh

    assert_equal "$FEATURE_LLM" "true"
    assert_equal "$LLM_API_URL" "https://llama.smartgic.io/v1"
    assert_equal "$LLM_MODEL" "qwen3-nothink:latest"
    assert_equal "$LLM_PERSONA" "Respond briefly and clearly."
    assert_equal "$LLM_MAX_TOKENS" "450"
    assert_equal "$LLM_TEMPERATURE" "0.4"
    assert_equal "$LLM_TOP_P" "0.7"
    assert_equal "$(dialog_value inputbox "$LLM_TITLE_URL" default)" "https://llama.smartgic.io/v1"
    assert_equal "$(dialog_value inputbox "$LLM_TITLE_MODEL" default)" "qwen3-nothink:latest"
    assert_equal "$(dialog_value inputbox "$LLM_TITLE_PERSONA" default)" "Respond briefly and clearly."
    assert_equal "$(dialog_value inputbox "$LLM_TITLE_MAX_TOKENS" default)" "450"
    assert_equal "$(dialog_value inputbox "$LLM_TITLE_TEMPERATURE" default)" "0.4"
    assert_equal "$(dialog_value inputbox "$LLM_TITLE_TOP_P" default)" "0.7"
}

@test "llm: localized default persona overrides english bootstrap fallback" {
    # shellcheck source=utils/llm_defaults.sh
    source utils/llm_defaults.sh
    local english_default_persona="$LLM_DEFAULT_PERSONA"

    LOCALE="it-it"
    METHOD="virtualenv"
    LLM_API_URL="https://llama.smartgic.io/v1"
    LLM_API_KEY=""
    LLM_MODEL="qwen3-nothink:latest"
    LLM_PERSONA="$english_default_persona"
    queue_whiptail_response "__DEFAULT__"
    queue_whiptail_response "sk-preseeded"
    queue_whiptail_response "__DEFAULT__"
    queue_whiptail_response "__DEFAULT__"
    queue_whiptail_response "__DEFAULT__"
    queue_whiptail_response "__DEFAULT__"
    queue_whiptail_response "__DEFAULT__"

    # shellcheck source=tui/llm.sh
    source tui/llm.sh

    assert_equal "$FEATURE_LLM" "true"
    assert_equal "$LLM_TITLE_PERSONA" "Installazione di Open Voice OS - Stile dell'assistente LLM"
    assert_equal "$LLM_PERSONA" "$LLM_DEFAULT_PERSONA"
    [[ "$LLM_PERSONA" != "$english_default_persona" ]]
    assert_equal "$(dialog_value inputbox "$LLM_TITLE_PERSONA" default)" "$LLM_DEFAULT_PERSONA"
}

@test "llm: keeping an existing persona profile also restores tuning values" {
    mkdir -p "$RUN_AS_HOME/.config/ovos_persona"
    cat <<'EOF' >"$RUN_AS_HOME/.config/ovos_persona/ovos-installer-llm.json"
{
  "name": "OVOS Installer LLM",
  "ovos-solver-openai-plugin": {
    "api_url": "https://llama.smartgic.io/v1",
    "key": "sk-existing",
    "model": "qwen3-nothink:latest",
    "system_prompt": "Respond in plain spoken English.",
    "max_tokens": 320,
    "temperature": 0.2,
    "top_p": 0.1
  },
  "solvers": [
    "ovos-solver-openai-plugin"
  ]
}
EOF
    METHOD="virtualenv"
    WHIPTAIL_FORCE_YESNO_STATUS="0"

    # shellcheck source=tui/llm.sh
    source tui/llm.sh

    assert_equal "$FEATURE_LLM" "true"
    assert_equal "$LLM_API_URL" "https://llama.smartgic.io/v1"
    assert_equal "$LLM_MODEL" "qwen3-nothink:latest"
    assert_equal "$LLM_PERSONA" "Respond in plain spoken English."
    assert_equal "$LLM_MAX_TOKENS" "320"
    assert_equal "$LLM_TEMPERATURE" "0.2"
    assert_equal "$LLM_TOP_P" "0.1"
    assert_equal "$(dialog_value yesno "$LLM_TITLE_EXISTING" status)" "0"

    run jq -r '"\(.llm.api_url)|\(.llm.model)|\(.llm.max_tokens|tostring)|\(.llm.temperature|tostring)|\(.llm.top_p|tostring)"' "$INSTALLER_STATE_FILE"
    assert_success
    assert_output "https://llama.smartgic.io/v1|qwen3-nothink:latest|320|0.2|0.1"

    run jq -r '"\(.llm.max_tokens|type)|\(.llm.temperature|type)|\(.llm.top_p|type)"' "$INSTALLER_STATE_FILE"
    assert_success
    assert_output "number|number|number"
}

@test "llm: esc on existing persona configuration goes back cleanly" {
    mkdir -p "$RUN_AS_HOME/.config/ovos_persona"
    cat <<'EOF' >"$RUN_AS_HOME/.config/ovos_persona/ovos-installer-llm.json"
{
  "name": "OVOS Installer LLM",
  "ovos-solver-openai-plugin": {
    "api_url": "https://llama.smartgic.io/v1",
    "key": "sk-existing",
    "model": "qwen3-nothink:latest",
    "system_prompt": "Respond in plain spoken English.",
    "max_tokens": 320,
    "temperature": 0.2,
    "top_p": 0.1
  },
  "solvers": [
    "ovos-solver-openai-plugin"
  ]
}
EOF
    METHOD="virtualenv"
    WHIPTAIL_FORCE_YESNO_STATUS="255"

    # shellcheck source=tui/llm.sh
    source tui/llm.sh

    assert_equal "$FEATURE_LLM" "false"
    assert_equal "$LLM_BACK" "true"
    assert_equal "$(dialog_value yesno "$LLM_TITLE_EXISTING" status)" "255"
}

@test "features: backing out of the guided LLM setup redraws the checklist" {
    # The guided setups are entered from the checklist, so backing out of one
    # has to land back on the checklist rather than on the screen before it.
    mkdir -p "$RUN_AS_HOME/.config/ovos_persona"
    cat <<'EOF' >"$RUN_AS_HOME/.config/ovos_persona/ovos-installer-llm.json"
{
  "name": "OVOS Installer LLM",
  "ovos-solver-openai-plugin": {
    "api_url": "https://llama.smartgic.io/v1",
    "key": "sk-existing",
    "model": "qwen3-nothink:latest",
    "system_prompt": "Respond in plain spoken English.",
    "max_tokens": 320,
    "temperature": 0.2,
    "top_p": 0.1
  },
  "solvers": [
    "ovos-solver-openai-plugin"
  ]
}
EOF
    METHOD="virtualenv"
    PROFILE="ovos"
    WHIPTAIL_FORCE_SELECTION="llm"
    WHIPTAIL_FORCE_YESNO_STATUS="255"

    # shellcheck source=tui/features.sh
    source tui/features.sh

    assert_equal "$TUI_NAV" "repeat"
    assert_equal "$FEATURE_LLM" "false"
    # The checklist selection is not persisted on the way out.
    [ ! -f "$INSTALLER_STATE_FILE" ]
}

@test "llm: invalid preseeded tuning values fall back to validated prompt defaults" {
    METHOD="virtualenv"
    LLM_API_URL="https://llama.smartgic.io/v1"
    LLM_API_KEY="sk-preseeded"
    LLM_MODEL="qwen3-nothink:latest"
    LLM_PERSONA="Respond briefly and clearly."
    LLM_MAX_TOKENS="not-a-number"
    LLM_TEMPERATURE="3"
    LLM_TOP_P="2"
    queue_whiptail_response "__DEFAULT__"
    queue_whiptail_response "sk-preseeded"
    queue_whiptail_response "__DEFAULT__"
    queue_whiptail_response "__DEFAULT__"
    queue_whiptail_response "__DEFAULT__"
    queue_whiptail_response "__DEFAULT__"
    queue_whiptail_response "__DEFAULT__"

    # shellcheck source=tui/llm.sh
    source tui/llm.sh

    assert_equal "$FEATURE_LLM" "true"
    assert_equal "$LLM_MAX_TOKENS" "300"
    assert_equal "$LLM_TEMPERATURE" "0.2"
    assert_equal "$LLM_TOP_P" "0.1"
    assert_equal "$(dialog_value inputbox "$LLM_TITLE_URL" default)" "https://llama.smartgic.io/v1"
    assert_equal "$(dialog_value inputbox "$LLM_TITLE_MAX_TOKENS" default)" "300"
    assert_equal "$(dialog_value inputbox "$LLM_TITLE_TEMPERATURE" default)" "0.2"
    assert_equal "$(dialog_value inputbox "$LLM_TITLE_TOP_P" default)" "0.1"
}

@test "llm: invalid existing tuning values skip fast keep-existing flow" {
    mkdir -p "$RUN_AS_HOME/.config/ovos_persona"
    cat <<'EOF' >"$RUN_AS_HOME/.config/ovos_persona/ovos-installer-llm.json"
{
  "name": "OVOS Installer LLM",
  "ovos-solver-openai-plugin": {
    "api_url": "https://llama.smartgic.io/v1",
    "key": "sk-existing",
    "model": "qwen3-nothink:latest",
    "system_prompt": "Respond in plain spoken English.",
    "max_tokens": "bad",
    "temperature": 3,
    "top_p": 2
  },
  "solvers": [
    "ovos-solver-openai-plugin"
  ]
}
EOF
    METHOD="virtualenv"
    WHIPTAIL_FORCE_YESNO_STATUS="0"
    queue_whiptail_response "__DEFAULT__"
    queue_whiptail_response "sk-existing"
    queue_whiptail_response "__DEFAULT__"
    queue_whiptail_response "__DEFAULT__"
    queue_whiptail_response "__DEFAULT__"
    queue_whiptail_response "__DEFAULT__"
    queue_whiptail_response "__DEFAULT__"

    # shellcheck source=tui/llm.sh
    source tui/llm.sh

    assert_equal "$FEATURE_LLM" "true"
    assert_equal "$LLM_MAX_TOKENS" "300"
    assert_equal "$LLM_TEMPERATURE" "0.2"
    assert_equal "$LLM_TOP_P" "0.1"
    assert_equal "$(dialog_value yesno "$LLM_TITLE_EXISTING" status)" ""
    assert_equal "$(dialog_value inputbox "$LLM_TITLE_MAX_TOKENS" default)" "300"
    assert_equal "$(dialog_value inputbox "$LLM_TITLE_TEMPERATURE" default)" "0.2"
    assert_equal "$(dialog_value inputbox "$LLM_TITLE_TOP_P" default)" "0.1"
}

@test "llm: invalid persisted tuning defaults are sanitized before prompts" {
    printf '%s\n' '{"llm":{"api_url":"https://llama.smartgic.io/v1","model":"qwen3-nothink:latest","persona":"Respond briefly and clearly.","max_tokens":"bad","temperature":"3","top_p":"2"}}' >"$INSTALLER_STATE_FILE"
    METHOD="virtualenv"
    queue_whiptail_response "__DEFAULT__"
    queue_whiptail_response "sk-from-state"
    queue_whiptail_response "__DEFAULT__"
    queue_whiptail_response "__DEFAULT__"
    queue_whiptail_response "__DEFAULT__"
    queue_whiptail_response "__DEFAULT__"
    queue_whiptail_response "__DEFAULT__"

    # shellcheck source=tui/llm.sh
    source tui/llm.sh

    assert_equal "$FEATURE_LLM" "true"
    assert_equal "$LLM_MAX_TOKENS" "300"
    assert_equal "$LLM_TEMPERATURE" "0.2"
    assert_equal "$LLM_TOP_P" "0.1"
    assert_equal "$(dialog_value inputbox "$LLM_TITLE_MAX_TOKENS" default)" "300"
    assert_equal "$(dialog_value inputbox "$LLM_TITLE_TEMPERATURE" default)" "0.2"
    assert_equal "$(dialog_value inputbox "$LLM_TITLE_TOP_P" default)" "0.1"
    assert_equal "$(dialog_value msgbox "$LLM_TITLE_INVALID" response)" ""
}

@test "tuning: radiolist is well-formed (list-height >= 1, options present)" {
    WHIPTAIL_FORCE_SELECTION="no"

    # shellcheck source=tui/locales/en-us/tuning.sh
    source tui/locales/en-us/tuning.sh
    # shellcheck source=tui/tuning.sh
    source tui/tuning.sh

    assert_equal "$(spy_value option_count)" "2"
    assert_equal "$(spy_value list_height)" "4"
}

@test "tuning: persists confirmed tuning and overclock choices to installer state" {
    WHIPTAIL_FORCE_SELECTION="yes"

    # shellcheck source=tui/locales/en-us/tuning.sh
    source tui/locales/en-us/tuning.sh
    # shellcheck source=tui/tuning.sh
    source tui/tuning.sh

    run jq -r '.tuning + ":" + .tuning_overclock' "$INSTALLER_STATE_FILE"
    assert_success
    assert_output "yes:yes"
}

@test "tuning: restores persisted tuning choice as the default radiolist selection" {
    printf '%s\n' '{"tuning":"no","tuning_overclock":"no"}' >"$INSTALLER_STATE_FILE"
    WHIPTAIL_FORCE_SELECTION="no"

    # shellcheck source=tui/locales/en-us/tuning.sh
    source tui/locales/en-us/tuning.sh
    # shellcheck source=tui/tuning.sh
    source tui/tuning.sh

    assert_equal "$(spy_value statuses)" "OFF ON"
    assert_equal "$TUNING" "no"
}

@test "tuning: restores persisted overclock choice as the default radiolist selection" {
    printf '%s\n' '{"tuning":"yes","tuning_overclock":"yes"}' >"$INSTALLER_STATE_FILE"
    WHIPTAIL_FORCE_SELECTION="yes"

    # shellcheck source=tui/locales/en-us/tuning.sh
    source tui/locales/en-us/tuning.sh
    # shellcheck source=tui/tuning.sh
    source tui/tuning.sh

    assert_equal "$(spy_value tags)" "yes no"
    assert_equal "$(spy_value statuses)" "ON OFF"
    assert_equal "$TUNING_OVERCLOCK" "yes"
}

@test "tuning: rerender after backing out of overclock uses current tuning selection" {
    local tuning_log
    local whiptail_counter
    tuning_log="$(mktemp)"
    whiptail_counter="$(mktemp)"
    printf '%s\n' "0" >"$whiptail_counter"

    whiptail() {
        local args=("$@")
        whiptail_menu_to_radiolist args
        local j k
        local dialog_type=""
        local dialog_title=""
        local whiptail_invocation

        whiptail_invocation="$(cat "$whiptail_counter")"

        for ((j = 0; j < ${#args[@]}; j++)); do
            case "${args[$j]}" in
                --radiolist)
                    dialog_type="${args[$j]}"
                    ;;
                --title)
                    dialog_title="${args[$((j + 1))]}"
                    ;;
            esac
        done

        if [ "$dialog_type" != "--radiolist" ]; then
            return 0
        fi

        for ((j = 0; j + 5 < ${#args[@]}; j++)); do
            if [[ "${args[$j]}" =~ ^[0-9]+$ && "${args[$((j + 1))]}" =~ ^[0-9]+$ && "${args[$((j + 2))]}" =~ ^[0-9]+$ ]]; then
                local options_start=$((j + 3))
                local remaining=$(( ${#args[@]} - options_start ))
                if (( remaining >= 3 && remaining % 3 == 0 )); then
                    local -a parsed_statuses=()
                    for ((k = options_start; k < ${#args[@]}; k += 3)); do
                        parsed_statuses+=("${args[$((k + 2))]^^}")
                    done
                    printf '%s\t%s\t%s\n' "$whiptail_invocation" "$dialog_title" "${parsed_statuses[*]}" >>"$tuning_log"
                    break
                fi
            fi
        done

        case "$whiptail_invocation" in
            0)
                printf '%s\n' "$((whiptail_invocation + 1))" >"$whiptail_counter"
                printf '%s\n' "yes" >&2
                return 0
                ;;
            1)
                printf '%s\n' "$((whiptail_invocation + 1))" >"$whiptail_counter"
                return 1
                ;;
            2)
                printf '%s\n' "$((whiptail_invocation + 1))" >"$whiptail_counter"
                printf '%s\n' "yes" >&2
                return 0
                ;;
            3)
                printf '%s\n' "$((whiptail_invocation + 1))" >"$whiptail_counter"
                printf '%s\n' "no" >&2
                return 0
                ;;
        esac

        return 1
    }

    # shellcheck source=tui/locales/en-us/tuning.sh
    source tui/locales/en-us/tuning.sh
    # shellcheck source=tui/tuning.sh
    source tui/tuning.sh

    run awk -F '\t' -v title="$TITLE" '$1 == "2" && $2 == title { print $3 }' "$tuning_log"
    assert_success
    assert_output "ON OFF"

    rm -f "$tuning_log"
    rm -f "$whiptail_counter"
}

@test "homeassistant: esc on existing configuration goes back cleanly" {
    mkdir -p "$RUN_AS_HOME/.config/mycroft/skills/skill-homeassistant.oscillatelabsllc"
    cat <<'EOF' >"$RUN_AS_HOME/.config/mycroft/skills/skill-homeassistant.oscillatelabsllc/settings.json"
{
  "host": "http://homeassistant.local:8123",
  "api_key": "ha-existing"
}
EOF
    WHIPTAIL_FORCE_YESNO_STATUS="255"

    # shellcheck source=tui/homeassistant.sh
    source tui/homeassistant.sh

    assert_equal "$FEATURE_HOMEASSISTANT" "false"
    assert_equal "$HOMEASSISTANT_BACK" "true"
    assert_equal "$(dialog_value yesno "$TITLE_EXISTING" status)" "255"
}

@test "finish: shows user-scope service hint for non-tuned virtualenv installs" {
    METHOD="virtualenv"
    RASPBERRYPI_MODEL="N/A"
    TUNING="no"
    FEATURE_GUI="true"
    LOCALE="en-us"

    # shellcheck source=tui/finish.sh
    source tui/finish.sh

    finish_body="$(dialog_value msgbox "Open Voice OS Installation - Finish" response)"
    [[ "$finish_body" == *"OVOS services were installed in user systemd scope."* ]]
    [[ "$finish_body" == *"systemctl --user status ovos.service ovos-gui.service"* ]]
}

@test "finish: shows system-scope service hint for tuned Raspberry Pi installs" {
    METHOD="virtualenv"
    RASPBERRYPI_MODEL="Raspberry Pi 4"
    TUNING="yes"
    FEATURE_GUI="true"
    LOCALE="en-us"

    # shellcheck source=tui/finish.sh
    source tui/finish.sh

    finish_body="$(dialog_value msgbox "Open Voice OS Installation - Finish" response)"
    [[ "$finish_body" == *"OVOS services were installed in system systemd scope."* ]]
    [[ "$finish_body" == *"sudo systemctl status ovos.service ovos-gui.service"* ]]
}

@test "summary: renders the state labels the locale provides" {
    # kab-dz translated these labels, so a locale that defines them has to win
    # over the English defaults in tui/summary.sh.
    scratch_checkout
    mkdir -p "$SCRATCH_LOCALE_DIR"
    cat >"$SCRATCH_LOCALE_DIR/summary.sh" <<'LOCALE'
#!/usr/bin/env bash
CONTENT="
    - Skills:   $FEATURE_SKILLS_SUMMARY_STATE
    - HA:       $HOMEASSISTANT_SUMMARY_STATE
    - LLM:      $LLM_SUMMARY_STATE
"
TITLE="Localized summary"

SUMMARY_STATE_ENABLED="ON"
SUMMARY_STATE_DISABLED="OFF"
SUMMARY_STATE_UNSUPPORTED_PROFILE="not for this profile"
SUMMARY_STATE_MISSING_URL="no url"
SUMMARY_STATE_MISSING_CONFIGURATION="no config"

export CONTENT TITLE SUMMARY_STATE_ENABLED SUMMARY_STATE_DISABLED SUMMARY_STATE_UNSUPPORTED_PROFILE SUMMARY_STATE_MISSING_URL SUMMARY_STATE_MISSING_CONFIGURATION
LOCALE

    LOCALE="zz-test"
    PROFILE="ovos"
    FEATURE_SKILLS="true"
    FEATURE_HOMEASSISTANT="true"
    HOMEASSISTANT_URL=""
    FEATURE_LLM="false"
    WHIPTAIL_FORCE_YESNO_STATUS="0"

    # shellcheck source=tui/summary.sh
    source tui/summary.sh

    [[ "$CONTENT" == *"- Skills:   ON"* ]]
    [[ "$CONTENT" == *"- HA:       no url"* ]]
    [[ "$CONTENT" == *"- LLM:      OFF"* ]]
}

@test "summary: normalizes mixed boolean-like states" {
    METHOD="virtualenv"
    CHANNEL="alpha"
    PROFILE="ovos"
    FEATURE_SKILLS="true"
    FEATURE_EXTRA_SKILLS="false"
    FEATURE_HOMEASSISTANT="true"
    HOMEASSISTANT_URL="http://homeassistant.local:8123"
    FEATURE_LLM="true"
    LLM_API_URL="https://llama.smartgic.io/v1"
    LLM_API_KEY="secret"
    LLM_MODEL="qwen3-nothink:latest"
    LLM_PERSONA="Keep replies short."
    TUNING="yes"
    LOCALE="en-us"
    WHIPTAIL_FORCE_YESNO_STATUS="0"

    # shellcheck source=tui/summary.sh
    source tui/summary.sh

    [[ "$CONTENT" == *"- Skills:   enabled"* ]]
    [[ "$CONTENT" == *"- Extra:    disabled"* ]]
    [[ "$CONTENT" == *"- HA:       enabled"* ]]
    [[ "$CONTENT" == *"- LLM:      enabled"* ]]
    [[ "$CONTENT" == *"- Tuning:   enabled"* ]]
}

function teardown() {
    rm -rf "$LOG_FILE" "$INSTALLER_STATE_FILE" "$WHIPTAIL_SPY_FILE" "$WHIPTAIL_DIALOG_FILE" "$WHIPTAIL_INPUT_QUEUE_FILE" "$RUN_AS_HOME"
    rm -rf "${SCRATCH_LOCALE_DIR:-tui/locales/zz-test}"
}

@test "methods: survives nounset on a fresh install" {
    # A fresh install is the common case and it was the broken one: #567.
    # detect_existing_instance() unsets INSTANCE_TYPE when it finds nothing, and
    # the installer runs under "set -u", so the screen has to cope with the name
    # being absent rather than merely empty.
    EXISTING_INSTANCE="false"
    unset INSTANCE_TYPE
    WHIPTAIL_FORCE_SELECTION="virtualenv"

    set -u
    # shellcheck source=tui/methods.sh
    source tui/methods.sh
    set +u

    assert_equal "$METHOD" "virtualenv"
    assert_equal "$(spy_value option_count)" "2"
    [[ "$CONTENT" == *"you have two primary methods"* ]]
}

@test "methods: explains why an existing container instance pins the method" {
    EXISTING_INSTANCE="true"
    INSTANCE_TYPE="containers"
    WHIPTAIL_FORCE_SELECTION="containers"

    # shellcheck source=tui/methods.sh
    source tui/methods.sh

    assert_equal "$(spy_value option_count)" "1"
    assert_equal "$(spy_value tags)" "containers"
    [[ "$CONTENT" == *"An existing installation of Open Voice OS was detected"* ]]
    [[ "$CONTENT" == *"Detected method: containers"* ]]
    [[ "$CONTENT" == *"uninstall the existing instance first"* ]]
}

@test "methods: explains why an existing virtualenv instance pins the method" {
    EXISTING_INSTANCE="true"
    INSTANCE_TYPE="virtualenv"
    WHIPTAIL_FORCE_SELECTION="virtualenv"

    # shellcheck source=tui/methods.sh
    source tui/methods.sh

    assert_equal "$(spy_value tags)" "virtualenv"
    [[ "$CONTENT" == *"Detected method: virtualenv"* ]]
}

@test "methods: keeps the regular description when both methods are offered" {
    EXISTING_INSTANCE="false"
    INSTANCE_TYPE=""
    WHIPTAIL_FORCE_SELECTION="virtualenv"

    # shellcheck source=tui/methods.sh
    source tui/methods.sh

    assert_equal "$(spy_value option_count)" "2"
    [[ "$CONTENT" == *"you have two primary methods"* ]]
    [[ "$CONTENT" != *"An existing installation of Open Voice OS was detected"* ]]
}

@test "methods: keeps the regular description when hardware pins the method" {
    EXISTING_INSTANCE="false"
    INSTANCE_TYPE=""
    DISTRO_NAME="macos"
    WHIPTAIL_FORCE_SELECTION="virtualenv"

    # shellcheck source=tui/methods.sh
    source tui/methods.sh

    assert_equal "$(spy_value tags)" "virtualenv"
    [[ "$CONTENT" != *"An existing installation of Open Voice OS was detected"* ]]
}

@test "methods: falls back to English when the locale has no locked description" {
    # A locale that has not been translated yet exports no LOCKED_CONTENT.
    scratch_checkout
    mkdir -p "$SCRATCH_LOCALE_DIR"
    cat >"$SCRATCH_LOCALE_DIR/methods.sh" <<'LOCALE'
#!/usr/bin/env bash
CONTENT="
Untranslated placeholder
"
TITLE="Untranslated"

export CONTENT TITLE
LOCALE

    LOCALE="zz-test"
    EXISTING_INSTANCE="true"
    INSTANCE_TYPE="containers"
    WHIPTAIL_FORCE_SELECTION="containers"

    # shellcheck source=tui/methods.sh
    source tui/methods.sh

    assert_equal "$(spy_value tags)" "containers"
    # The locale still wins for the strings it does translate.
    assert_equal "$TITLE" "Untranslated"
    [[ "$CONTENT" == *"An existing installation of Open Voice OS was detected"* ]]
    [[ "$CONTENT" == *"Detected method: containers"* ]]
}

@test "tui: a fresh install walks every screen under nounset" {
    # The screens were only ever exercised one at a time, with the variables
    # the test itself had set. That is why #567 shipped: nothing ran the flow
    # the way setup.sh does, under nounset, with INSTANCE_TYPE absent because
    # detect_existing_instance() found nothing.
    #
    # This drives tui/main.sh end to end with only what the detect_* stages
    # actually export on a plain machine with no instance installed.
    LOCALE="en-us"
    EXISTING_INSTANCE="false"
    unset INSTANCE_TYPE

    ARCH="x86_64"
    DISTRO_NAME="ubuntu"
    DISTRO_VERSION="Ubuntu 24.04"
    DISTRO_VERSION_ID="24"
    DISTRO_LABEL="Ubuntu 24.04"
    KERNEL="6.8.0"
    PYTHON="Python 3.12.3"
    CPU_IS_CAPABLE="true"
    SOUND_SERVER="PipeWire"
    DISPLAY_SERVER="wayland"
    VENV_PATH="$RUN_AS_HOME/.venvs/ovos"
    RASPBERRYPI_MODEL="N/A"
    HARDWARE_MODEL="N/A"
    DETECTED_DEVICES=()

    # Let every dialog take its own first option, so the walk does not depend
    # on choices this test would have to keep in step with the screens.
    WHIPTAIL_FORCE_SELECTION=""
    WHIPTAIL_FORCE_YESNO_STATUS="0"

    set -u
    # shellcheck source=tui/main.sh
    source tui/main.sh
    set +u

    # Reaching the end means every screen sourced its locale and rendered.
    assert_equal "$METHOD" "containers"
    [ -n "$CHANNEL" ]
    [ -n "$PROFILE" ]
}

function fresh_install_environment() {
    LOCALE="en-us"
    EXISTING_INSTANCE="false"
    unset INSTANCE_TYPE

    ARCH="x86_64"
    DISTRO_NAME="ubuntu"
    DISTRO_VERSION="Ubuntu 24.04"
    DISTRO_VERSION_ID="24"
    DISTRO_LABEL="Ubuntu 24.04"
    KERNEL="6.8.0"
    PYTHON="Python 3.12.3"
    CPU_IS_CAPABLE="true"
    SOUND_SERVER="PipeWire"
    DISPLAY_SERVER="wayland"
    VENV_PATH="$RUN_AS_HOME/.venvs/ovos"
    RASPBERRYPI_MODEL="N/A"
    HARDWARE_MODEL="N/A"
    DETECTED_DEVICES=()

    WHIPTAIL_FORCE_SELECTION=""
    WHIPTAIL_FORCE_YESNO_STATUS="0"
}

@test "tui: the Raspberry Pi walk reaches the tuning screen under nounset" {
    fresh_install_environment
    # A board switches on tuning.sh, which the generic walk never sources.
    RASPBERRYPI_MODEL="Raspberry Pi 5"
    ARCH="aarch64"
    WHIPTAIL_PREFERRED_TAGS="virtualenv testing ovos"

    set -u
    # shellcheck source=tui/main.sh
    source tui/main.sh
    set +u

    assert_equal "$METHOD" "virtualenv"
    [ -n "$TUNING" ]
}

@test "tui: the satellite walk reaches the hivemind prompts under nounset" {
    fresh_install_environment
    # satellite skips features.sh and runs tui/satellite/main.sh instead.
    WHIPTAIL_PREFERRED_TAGS="virtualenv testing satellite"
    queue_whiptail_response "192.168.1.10"
    queue_whiptail_response "5678"
    queue_whiptail_response "hivemind-key"
    queue_whiptail_response "hivemind-password"

    set -u
    # shellcheck source=tui/main.sh
    source tui/main.sh
    set +u

    assert_equal "$PROFILE" "satellite"
    assert_equal "$HIVEMIND_HOST" "192.168.1.10"
    assert_equal "$HIVEMIND_PORT" "5678"
    assert_equal "$SATELLITE_KEY" "hivemind-key"
    assert_equal "$SATELLITE_PASSWORD" "hivemind-password"
}

@test "tui: the existing-instance uninstall prompt survives nounset" {
    # setup.sh sends an existing install here instead of tui/main.sh, and this
    # is the one screen a reinstall always sees.
    fresh_install_environment
    EXISTING_INSTANCE="true"
    INSTANCE_TYPE="containers"
    # shellcheck source=tui/locales/en-us/misc.sh
    source tui/locales/en-us/misc.sh

    WHIPTAIL_FORCE_SELECTION="yes"

    set -u
    # shellcheck source=tui/uninstall.sh
    source tui/uninstall.sh
    set +u

    assert_equal "$CONFIRM_UNINSTALL" "true"
    # "No" is preselected: uninstalling is not the answer to give by accident.
    assert_equal "$(spy_value tags)" "no yes"
    assert_equal "$(spy_value statuses)" "ON OFF"
}

@test "uninstall: the --uninstall flag preselects uninstalling" {
    fresh_install_environment
    EXISTING_INSTANCE="true"
    INSTANCE_TYPE="virtualenv"
    CONFIRM_UNINSTALL_CLI="true"
    WHIPTAIL_FORCE_SELECTION="yes"

    # shellcheck source=tui/uninstall.sh
    source tui/uninstall.sh

    assert_equal "$(spy_value tags)" "no yes"
    assert_equal "$(spy_value statuses)" "OFF ON"
}

@test "uninstall: declining leaves the answer as no" {
    fresh_install_environment
    EXISTING_INSTANCE="true"
    INSTANCE_TYPE="containers"
    WHIPTAIL_FORCE_SELECTION="no"

    # shellcheck source=tui/uninstall.sh
    source tui/uninstall.sh

    assert_equal "$CONFIRM_UNINSTALL" "false"
}

@test "uninstall: declining after --uninstall uninstalls nothing" {
    fresh_install_environment
    EXISTING_INSTANCE="true"
    INSTANCE_TYPE="virtualenv"
    CONFIRM_UNINSTALL_CLI="true"
    WHIPTAIL_FORCE_SELECTION="no"

    # shellcheck source=tui/uninstall.sh
    source tui/uninstall.sh

    # setup.sh uninstalls when either of the two is true.
    assert_equal "$CONFIRM_UNINSTALL" "false"
    assert_equal "$CONFIRM_UNINSTALL_CLI" "false"
}

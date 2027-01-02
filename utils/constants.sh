#!/usr/bin/env bash
set -euo pipefail

export ANSIBLE_LOG_FILE=/var/log/ovos-ansible.log
export ATMEGA328P_SIGNATURE=":030000001E950F3B"
export AVRDUDE_ARTIFACT_ARCH="aarch64"
export AVRDUDE_ARTIFACT_BASE_URL="https://github.com/OpenVoiceOS/ovos-installer/releases/download"
export AVRDUDE_ARTIFACT_VERSION="v8.1"
# SHA-256 of the files in the avrdude-v8.1 release. Change them with the version.
export AVRDUDE_SHA256_LIBGPIOD2="2297a0c2d8fcb8d25d40b858a2e5d119542ce374bc704f9efb1d386b3546e221"
export AVRDUDE_CONFIG_SHA256_LIBGPIOD2="9e68f685f391c1fa925767729cf9241d29e2f53a6e2ae2d5a5bc68aedf092c19"
export AVRDUDE_SHA256_LIBGPIOD3="5082ec5fb1cfd6ea2b7e02e46dc7a62f1cb6d117045083fdbf1e520cd599d543"
export AVRDUDE_CONFIG_SHA256_LIBGPIOD3="c0a5eab26841d7868a23a37b57ffc617fb0bf76c933f0387f2a4c39034df2372"
export AVRDUDE_BINARY_PATH=/usr/local/bin/avrdude
export AVRDUDE_CONFIG_PATH=/usr/local/etc/avrdude.conf
declare -a DETECTED_DEVICES
export DETECTED_DEVICES
export DT_FILE=/sys/firmware/devicetree/base/model
export EXIT_ALREADY_RUNNING=6
export EXIT_FAILURE=1
export EXIT_INVALID_ARGUMENT=4
export EXIT_MISSING_DEPENDENCY=5
export EXIT_OS_NOT_SUPPORTED=3
export EXIT_PERMISSION_DENIED=2
export EXIT_SUCCESS=0
export I2C_BUS="1"
export INSTALLER_VENV_NAME="ovos-installer"
export LOCAL_SPEECH_MIN_MEMORY_MB=7680
export LOG_FILE=/var/log/ovos-installer.log
export MARK1_DRIVER_PATH=/sys/bus/serial/drivers/mark1-faceplate
export NEWT_COLORS="
    root=white,black
    border=black,lightgray
    window=lightgray,lightgray
    shadow=black,gray
    title=red,lightgray
    button=black,cyan
    actbutton=white,cyan
    compactbutton=black,lightgray
    checkbox=black,lightgray
    actcheckbox=lightgray,cyan
    entry=black,lightgray
    disentry=gray,lightgray
    label=black,lightgray
    listbox=black,lightgray
    actlistbox=black,cyan
    sellistbox=lightgray,black
    actsellistbox=lightgray,black
    textbox=black,lightgray
    acttextbox=black,cyan
    emptyscale=,gray
    fullscale=,cyan
    helpline=white,black
    roottext=lightgray,black
"
export OS_RELEASE=/etc/os-release
if [ -d /run/lock ] && [ -w /run/lock ]; then
    export OVOS_INSTALLER_LOCK_FILE=/run/lock/ovos-installer.lock
else
    export OVOS_INSTALLER_LOCK_FILE="${HOME:-/root}/.cache/ovos-installer/ovos-installer.lock"
fi
export PASTE_URL="https://paste.uoi.io"
export PULSE_SOCKET_WSL2=/mnt/wslg/PulseServer
# Raspberry Pi 5, Pi 500 and Compute Module 5, as the device tree names them.
export RASPBERRY_PI_5_FAMILY_REGEX='(^|[[:space:]])Raspberry[[:space:]]Pi[[:space:]](5|500|Compute[[:space:]]Module[[:space:]]5)([^0-9]|$)'
export REBOOT_FILE_PATH=/tmp/ovos.reboot
declare -ra SCENARIO_ALLOWED_FEATURES=(skills extra_skills gui homeassistant llm)
export SCENARIO_ALLOWED_FEATURES
declare -ra SCENARIO_ALLOWED_HIVEMIND_OPTIONS=(host port key password)
export SCENARIO_ALLOWED_HIVEMIND_OPTIONS
declare -ra SCENARIO_ALLOWED_LLM_OPTIONS=(api_url key model persona max_tokens temperature top_p)
export SCENARIO_ALLOWED_LLM_OPTIONS
declare -ra SCENARIO_ALLOWED_OPTIONS=(features channel hardware share_telemetry share_usage_telemetry profile method uninstall raspberry_pi_tuning hivemind llm speech_engine wake_word)
export SCENARIO_ALLOWED_OPTIONS
# Published precise-onnx models that answered to their own phrase when measured
# with synthetic voices; the first one is the default of OVOS.
declare -ra SUPPORTED_WAKE_WORDS=(hey_mycroft hey_scout hey_kit sheila)
export SUPPORTED_WAKE_WORDS
export SCENARIO_NAME="scenario.yaml"
export SCENARIO_PATH=""
declare -rA SUPPORTED_DEVICES=(
    ["atmega328p"]="1a" #https://www.microchip.com/en-us/product/atmega328p
    ["attiny1614"]="04" #https://www.microchip.com/en-us/product/attiny1614
    ["tas5806"]="2f"    #https://www.ti.com/product/TAS5806MD
)
export SUPPORTED_DEVICES
# Plain-text status marks. set_status_marks (utils/common.sh) swaps in the symbols
# where the terminal draws them; a file sourced without common.sh still has these.
export STARTUP_DRINKS=""
export STATUS_MARK=">"
export TUI_WINDOW_HEIGHT="35"
export TUI_WINDOW_WIDTH="90"
export USE_UV="true"
export USER_ID="$EUID"
export WARNING_MARK="WARNING:"
export WLAN_INTERFACE="wlan0"
export WSL_FILE=/etc/wsl.conf
export YQ_BINARY_PATH=/tmp/yq
export YQ_URL="https://github.com/mikefarah/yq/releases/download/v4.40.3"

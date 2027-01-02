#!/usr/bin/env bash
# Install what the installer installs on a Raspberry Pi, then fetch the avrdude
# that detects a Mark 1 and check it starts: a wrong package name or a missing
# library fails here instead of on somebody's board.
#
# Runs as root in a throwaway Debian arm64 container. It uses no hardware.
set -euo pipefail

export LOG_FILE="${RUNNER_TEMP:-/tmp}/pi-packages.log"
export DISTRO_NAME="debian"
export RASPBERRYPI_MODEL="Raspberry Pi 3 Model B Rev 1.2"
RUN_AS="$(id -un)"
export RUN_AS
export RUN_AS_HOME="$HOME"

# shellcheck source=utils/constants.sh
source utils/constants.sh
# shellcheck source=utils/common.sh
source utils/common.sh

trap 'status=$?; [ "$status" -eq 0 ] || tail -n 80 "$LOG_FILE"; exit "$status"' EXIT

required_packages
setup_avrdude

# Reading its configuration and listing the chip the faceplate carries shows the
# binary runs. avrdude prints the list on stderr.
parts="$("$AVRDUDE_BINARY_PATH" -C "$AVRDUDE_CONFIG_PATH" -p '?' 2>&1 || true)"
if ! grep -qi 'atmega328p' <<<"$parts"; then
    printf 'avrdude did not list the ATmega328P:\n%s\n' "$parts" >&2
    exit 1
fi
echo "avrdude starts and knows the ATmega328P."

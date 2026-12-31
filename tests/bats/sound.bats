#!/usr/bin/env bats

function setup() {
    load "$HOME/shell-testing/test_helper/bats-support/load"
    load "$HOME/shell-testing/test_helper/bats-assert/load"
    load ../../utils/constants.sh
    load ../../utils/common.sh
    LOG_FILE="$BATS_TEST_TMPDIR/ovos-installer.log"
    RUN_AS_UID="1000"
    RUN_AS_HOME="/home/testuser"
    RUN_AS="testuser"
}

@test "function_detect_sound_pulseaudio" {
    function python3() {
        if [[ "$1" == *"detect_sound.py"* ]]; then
             echo "PulseAudio"
        fi
    }
    export -f python3

    # Mock existence of the helper script
    touch "utils/detect_sound.py"

    detect_sound
    assert_equal "$SOUND_SERVER" "PulseAudio"
    unset python3
}

@test "function_detect_sound_pipewire" {
    function python3() {
        if [[ "$1" == *"detect_sound.py"* ]]; then
             echo "PipeWire"
        fi
    }
    export -f python3

    # Needs the python script check to pass
    touch "utils/detect_sound.py"

    detect_sound
    assert_equal "$SOUND_SERVER" "PipeWire"
    unset python3
}

@test "function_detect_sound_no_audio" {
    function python3() {
        echo "N/A"
    }
    export -f python3
    touch "utils/detect_sound.py"

    detect_sound
    assert_equal "$SOUND_SERVER" "N/A"
    unset python3
}

@test "function_detect_sound_coreaudio" {
    function python3() {
        if [[ "$1" == *"detect_sound.py"* ]]; then
             echo "CoreAudio"
        fi
    }
    export -f python3

    touch "utils/detect_sound.py"

    detect_sound
    assert_equal "$SOUND_SERVER" "CoreAudio"
    unset python3
}

@test "function_detect_sound_scopes_helper_to_run_as_user" {
    local python_args_file
    python_args_file="$(mktemp /tmp/ovos-detect-sound-args.XXXXXX)"

    function python3() {
        printf '%s\n' "$*" >"$python_args_file"
        echo "PipeWire"
    }
    export -f python3

    touch "utils/detect_sound.py"

    detect_sound
    assert_equal "$SOUND_SERVER" "PipeWire"

    run grep -q "utils/detect_sound.py testuser" "$python_args_file"
    assert_success

    rm -f "$python_args_file"
    unset python3
}

function teardown() {
    rm -f "$LOG_FILE"
}

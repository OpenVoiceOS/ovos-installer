#!/usr/bin/env bash
# shellcheck source=tui/navigation.sh
source tui/navigation.sh
# shellcheck source=tui/locales/en-us/wake_word.sh
source "tui/locales/$LOCALE/wake_word.sh"

# A word given in the environment wins over the one saved from an earlier run.
active_wake_word="hey_mycroft"
saved_wake_word=""
if [ -f "$INSTALLER_STATE_FILE" ]; then
  saved_wake_word="$(jq -r '.wake_word // ""' "$INSTALLER_STATE_FILE" 2>>"$LOG_FILE")"
fi
for candidate in "$saved_wake_word" "${WAKE_WORD:-}"; do
  case "$candidate" in
    hey_mycroft|hey_scout|hey_kit|sheila)
      active_wake_word="$candidate"
      ;;
  esac
done

whiptail_args=(
  --title "$TITLE"
  --radiolist "$CONTENT"
  --cancel-button "$BACK_BUTTON"
  --ok-button "$OK_BUTTON"
  "$TUI_WINDOW_HEIGHT" "$TUI_WINDOW_WIDTH" 4
)

# The phrase to say is the model name in words, and is not translated.
for wake_word in hey_mycroft hey_scout hey_kit sheila; do
  whiptail_args+=("$wake_word" "$(wake_word_phrase "$wake_word")")
  if [ "$wake_word" == "$active_wake_word" ]; then
    whiptail_args+=("ON")
  else
    whiptail_args+=("OFF")
  fi
done

if ! tui_nav_capture WAKE_WORD "${whiptail_args[@]}"; then
  WAKE_WORD="$active_wake_word"
  export WAKE_WORD
  return 0
fi
export WAKE_WORD

# Persist selection (used for defaults when navigating back or re-running).
state_tmp="$(mktemp)"
if [ -f "$INSTALLER_STATE_FILE" ] && \
  jq --arg wake_word "$WAKE_WORD" \
    'if type=="object" then . else {} end | .wake_word = $wake_word' \
    "$INSTALLER_STATE_FILE" >"$state_tmp" 2>>"$LOG_FILE"; then
  mv -f "$state_tmp" "$INSTALLER_STATE_FILE"
else
  jq -n --arg wake_word "$WAKE_WORD" '{wake_word: $wake_word}' >"$state_tmp" 2>>"$LOG_FILE" && \
    mv -f "$state_tmp" "$INSTALLER_STATE_FILE"
fi

# Keep state writable by the target user when running under sudo/root.
if [ -n "${RUN_AS:-}" ] && [ -f "$INSTALLER_STATE_FILE" ]; then
  chown "$RUN_AS":"$(id -ng "$RUN_AS" 2>>"$LOG_FILE")" "$INSTALLER_STATE_FILE" &>>"$LOG_FILE" || true
fi

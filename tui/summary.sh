#!/usr/bin/env bash
# shellcheck source=tui/navigation.sh
source tui/navigation.sh

function summary_toggle_state() {
  local value="${1:-}"

  case "${value,,}" in
    true|yes|enabled|on)
      printf '%s\n' "${SUMMARY_STATE_ENABLED:-enabled}"
      ;;
    false|no|disabled|off|"")
      printf '%s\n' "${SUMMARY_STATE_DISABLED:-disabled}"
      ;;
    *)
      printf '%s\n' "$value"
      ;;
  esac
}

# A feature can be selected and still not be applied, either because the profile
# does not support it or because its configuration is incomplete. Say which.
function summary_feature_state() {
  local selected="${1:-false}"
  local configured="${2:-false}"
  local incomplete_state="$3"

  if [ "$selected" != "true" ]; then
    printf '%s\n' "${SUMMARY_STATE_DISABLED:-disabled}"
    return
  fi

  if [ "${PROFILE:-}" == "server" ] || [ "${PROFILE:-}" == "satellite" ]; then
    printf '%s\n' "${SUMMARY_STATE_UNSUPPORTED_PROFILE:-selected (not supported for this profile)}"
    return
  fi

  if [ "$configured" == "true" ]; then
    printf '%s\n' "${SUMMARY_STATE_ENABLED:-enabled}"
    return
  fi

  printf '%s\n' "$incomplete_state"
}

# What the playbook will do with speech, which is not always what was picked:
# normalize_speech_engine keeps a run that cannot use local speech on public.
function summary_speech_state() {
  if [ "${PROFILE:-}" == "server" ]; then
    printf '%s\n' "${SUMMARY_SPEECH_UNUSED:-not used by this profile}"
  elif local_speech_available; then
    if [ "${SPEECH_ENGINE:-}" == "local" ]; then
      printf '%s\n' "${SUMMARY_SPEECH_LOCAL:-on this machine with public fallback}"
    else
      printf '%s\n' "${SUMMARY_SPEECH_PUBLIC:-public servers}"
    fi
  elif [ "${LOCAL_SPEECH_CAPABLE:-false}" != "true" ]; then
    printf '%s\n' "${SUMMARY_SPEECH_PUBLIC_HARDWARE:-public servers}"
  else
    printf '%s\n' "${SUMMARY_SPEECH_PUBLIC_SETUP:-public servers}"
  fi
}

# Recomputed on every pass: the user can go back, change a choice, and come
# straight back to this screen.
function summary_refresh_states() {
  FEATURE_SKILLS_SUMMARY_STATE="$(summary_toggle_state "${FEATURE_SKILLS:-false}")"
  FEATURE_EXTRA_SKILLS_SUMMARY_STATE="$(summary_toggle_state "${FEATURE_EXTRA_SKILLS:-false}")"
  TUNING_SUMMARY_STATE="$(summary_toggle_state "${TUNING:-no}")"
  SPEECH_SUMMARY_STATE="$(summary_speech_state)"

  if [ "${PROFILE:-}" == "server" ]; then
    WAKE_WORD_SUMMARY_STATE="${SUMMARY_SPEECH_UNUSED:-not used by this profile}"
  else
    WAKE_WORD_SUMMARY_STATE="$(wake_word_phrase "${WAKE_WORD:-hey_mycroft}")"
  fi

  local homeassistant_configured="false"
  if [ -n "${HOMEASSISTANT_URL:-}" ]; then
    homeassistant_configured="true"
  fi

  HOMEASSISTANT_SUMMARY_STATE="$(summary_feature_state \
    "${FEATURE_HOMEASSISTANT:-false}" \
    "$homeassistant_configured" \
    "${SUMMARY_STATE_MISSING_URL:-selected (missing URL; will be skipped)}")"

  local llm_configured="false"
  if [ -n "${LLM_API_URL:-}" ] && [ -n "${LLM_API_KEY:-}" ] &&
    [ -n "${LLM_MODEL:-}" ] && [ -n "${LLM_PERSONA:-}" ]; then
    llm_configured="true"
  fi

  LLM_SUMMARY_STATE="$(summary_feature_state \
    "${FEATURE_LLM:-false}" \
    "$llm_configured" \
    "${SUMMARY_STATE_MISSING_CONFIGURATION:-selected (missing configuration; will be skipped)}")"
}

# The summary CONTENT interpolates these, and the locale has to be loaded before
# the states can be computed, because the state labels are translated too.
# Declare them first so that first load has something to interpolate.
export FEATURE_SKILLS_SUMMARY_STATE=""
export FEATURE_EXTRA_SKILLS_SUMMARY_STATE=""
export TUNING_SUMMARY_STATE=""
export SPEECH_SUMMARY_STATE=""
export WAKE_WORD_SUMMARY_STATE=""
export HOMEASSISTANT_SUMMARY_STATE=""
export LLM_SUMMARY_STATE=""

# shellcheck source=tui/locales/en-us/summary.sh
source "tui/locales/$LOCALE/summary.sh"

summary_refresh_states

# shellcheck source=tui/locales/en-us/summary.sh
source "tui/locales/$LOCALE/summary.sh"

# "Back" returns to whichever screen actually came before this one; tui/main.sh
# knows which that is for this run.
tui_nav_dialog --yesno --no-button "$BACK_BUTTON" --yes-button "$OK_BUTTON" \
  --title "$TITLE" "$CONTENT" "$TUI_WINDOW_HEIGHT" "$TUI_WINDOW_WIDTH" || true

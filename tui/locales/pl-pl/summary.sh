#!/usr/bin/env bash
CONTENT="
Już prawie skończyłeś, oto podsumowanie wyborów dokonanych podczas instalacji Open Voice OS:

- Metoda:                 ${METHOD:-}
- Wersja:                 ${CHANNEL:-}
- Profil:                 ${PROFILE:-}
- Umiejętności:           ${FEATURE_SKILLS_SUMMARY_STATE:-}
- Dodatkowe umiejętności: ${FEATURE_EXTRA_SKILLS_SUMMARY_STATE:-}
- Home Assistant:         ${HOMEASSISTANT_SUMMARY_STATE:-}
- LLM:                    ${LLM_SUMMARY_STATE:-}
- Mowa:                   ${SPEECH_SUMMARY_STATE:-}
- Słowo wybudzające:      ${WAKE_WORD_SUMMARY_STATE:-}
- Tuning:                 ${TUNING_SUMMARY_STATE:-}

Wybory dokonane podczas instalacji Open Voice OS zostały starannie rozważone, aby dostosować nasz system do Twoich unikalnych potrzeb i preferencji.

Czy to podsumowanie wydaje Ci się poprawne? Jeśli nie, wybierz ${BACK_BUTTON:-}, aby wrócić i wprowadzić zmiany.
"
TITLE="Instalacja Open Voice OS – Podsumowanie"

SUMMARY_STATE_ENABLED="enabled"
SUMMARY_STATE_DISABLED="disabled"
SUMMARY_STATE_UNSUPPORTED_PROFILE="selected (not supported for this profile)"
SUMMARY_STATE_MISSING_URL="selected (missing URL; will be skipped)"
SUMMARY_STATE_MISSING_CONFIGURATION="selected (missing configuration; will be skipped)"
SUMMARY_SPEECH_LOCAL="na tym komputerze z serwerami publicznymi w rezerwie"
SUMMARY_SPEECH_PUBLIC="serwery publiczne"
SUMMARY_SPEECH_PUBLIC_HARDWARE="serwery publiczne (lokalnie: Pi 5 z 8 GB lub lepszy)"
SUMMARY_SPEECH_PUBLIC_SETUP="serwery publiczne (tryb lokalny tu niedostępny)"
SUMMARY_SPEECH_UNUSED="nieużywana w tym profilu"

export CONTENT TITLE SUMMARY_STATE_ENABLED SUMMARY_STATE_DISABLED SUMMARY_STATE_UNSUPPORTED_PROFILE SUMMARY_STATE_MISSING_URL SUMMARY_STATE_MISSING_CONFIGURATION SUMMARY_SPEECH_LOCAL SUMMARY_SPEECH_PUBLIC SUMMARY_SPEECH_PUBLIC_HARDWARE SUMMARY_SPEECH_PUBLIC_SETUP SUMMARY_SPEECH_UNUSED

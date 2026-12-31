#!/usr/bin/env bash
CONTENT="
Ia amaitu duzu, hona hemen Open Voice OS instalatzeko egin dituzun aukeren laburpena:

    - Metodoa:                ${METHOD:-}
    - Bertsioa:               ${CHANNEL:-}
    - Profila:                ${PROFILE:-}
    - Trebetasunak:           ${FEATURE_SKILLS_SUMMARY_STATE:-}
    - Trebetasun gehigarriak: ${FEATURE_EXTRA_SKILLS_SUMMARY_STATE:-}
    - Home Assistant:         ${HOMEASSISTANT_SUMMARY_STATE:-}
    - LLM:                    ${LLM_SUMMARY_STATE:-}
    - Ahotsa:                 ${SPEECH_SUMMARY_STATE:-}
    - Esnatze-hitza:          ${WAKE_WORD_SUMMARY_STATE:-}
    - Afinazioa:              ${TUNING_SUMMARY_STATE:-}

Open Voice OS instalazio-prozesuan egindako aukerak arretaz aztertu dira gure sistema zure behar eta lehentasun berezietara egokitzeko.

Laburpen hau zuzena iruditzen zaizu? Hala ez bada, hautatu ${BACK_BUTTON:-} atzera egiteko eta aldaketak egiteko.
"
TITLE="Ireki Voice OS instalazioa - Laburpena"

SUMMARY_STATE_ENABLED="enabled"
SUMMARY_STATE_DISABLED="disabled"
SUMMARY_STATE_UNSUPPORTED_PROFILE="selected (not supported for this profile)"
SUMMARY_STATE_MISSING_URL="selected (missing URL; will be skipped)"
SUMMARY_STATE_MISSING_CONFIGURATION="selected (missing configuration; will be skipped)"
SUMMARY_SPEECH_LOCAL="makina honetan, zerbitzari publikoak ordezko gisa"
SUMMARY_SPEECH_PUBLIC="zerbitzari publikoak"
SUMMARY_SPEECH_PUBLIC_HARDWARE="zerbitzari publikoak (lokala: 8 GB-ko Pi 5 edo hobea)"
SUMMARY_SPEECH_PUBLIC_SETUP="zerbitzari publikoak (lokala ez dago hemen)"
SUMMARY_SPEECH_UNUSED="profil honek ez du erabiltzen"

export CONTENT TITLE SUMMARY_STATE_ENABLED SUMMARY_STATE_DISABLED SUMMARY_STATE_UNSUPPORTED_PROFILE SUMMARY_STATE_MISSING_URL SUMMARY_STATE_MISSING_CONFIGURATION SUMMARY_SPEECH_LOCAL SUMMARY_SPEECH_PUBLIC SUMMARY_SPEECH_PUBLIC_HARDWARE SUMMARY_SPEECH_PUBLIC_SETUP SUMMARY_SPEECH_UNUSED

#!/usr/bin/env bash
CONTENT="
¡Ya casi has terminado! Aquí tienes un resumen de las opciones que has elegido para instalar Open Voice OS:

- Método:         ${METHOD:-}
- Versión:        ${CHANNEL:-}
- Perfil:         ${PROFILE:-}
- Habilidades:    ${FEATURE_SKILLS_SUMMARY_STATE:-}
- Extras:         ${FEATURE_EXTRA_SKILLS_SUMMARY_STATE:-}
- Home Assistant: ${HOMEASSISTANT_SUMMARY_STATE:-}
- LLM:            ${LLM_SUMMARY_STATE:-}
- Voz:            ${SPEECH_SUMMARY_STATE:-}
- Activación:     ${WAKE_WORD_SUMMARY_STATE:-}
- Ajustes:        ${TUNING_SUMMARY_STATE:-}

Las decisiones que has tomado durante el proceso de instalación de Open Voice OS han sido cuidadosamente consideradas para adaptar el sistema a tus necesidades y preferencias.

¿Este resumen es correcto? Si no, selecciona ${BACK_BUTTON:-} para volver atrás y hacer cambios.
"
TITLE="Instalación de Open Voice OS - Resumen"

SUMMARY_STATE_ENABLED="enabled"
SUMMARY_STATE_DISABLED="disabled"
SUMMARY_STATE_UNSUPPORTED_PROFILE="selected (not supported for this profile)"
SUMMARY_STATE_MISSING_URL="selected (missing URL; will be skipped)"
SUMMARY_STATE_MISSING_CONFIGURATION="selected (missing configuration; will be skipped)"
SUMMARY_SPEECH_LOCAL="en este equipo con servidores públicos de respaldo"
SUMMARY_SPEECH_PUBLIC="servidores públicos"
SUMMARY_SPEECH_PUBLIC_HARDWARE="servidores públicos (local: Pi 5 con 8 GB o más)"
SUMMARY_SPEECH_PUBLIC_SETUP="servidores públicos (local no disponible aquí)"
SUMMARY_SPEECH_UNUSED="este perfil no la usa"

export CONTENT TITLE SUMMARY_STATE_ENABLED SUMMARY_STATE_DISABLED SUMMARY_STATE_UNSUPPORTED_PROFILE SUMMARY_STATE_MISSING_URL SUMMARY_STATE_MISSING_CONFIGURATION SUMMARY_SPEECH_LOCAL SUMMARY_SPEECH_PUBLIC SUMMARY_SPEECH_PUBLIC_HARDWARE SUMMARY_SPEECH_PUBLIC_SETUP SUMMARY_SPEECH_UNUSED

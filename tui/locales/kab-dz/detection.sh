#!/usr/bin/env bash
CONTENT="
Ha-tent-in ddaw-a telɣa i d-yettwafen:

    - Anagraw n wammud:       ${DISTRO_LABEL:-}
    - Iɣes:   ${KERNEL:-}
    - RPi:      ${RASPBERRYPI_MODEL:-}
    - Python:   $(echo "${PYTHON:-}" | awk '{ print $NF }')
    - AVX/SIMD: ${CPU_IS_CAPABLE:-}
    - Arrum: ${HARDWARE_DETECTED:-}
    - Tawennaḍt tuhlist:     ${VENV_PATH:-}
    - Aqeddac n yimesli:    ${SOUND_SERVER:-}
    - Aqeddac n ubeqqeḍ:  ${DISPLAY_DETECTED:-${DISPLAY_SERVER:-N/A}}
"
TITLE="Asbeddi n Open Voice OS - Tifin"

HARDWARE_CONFIRMATION_TITLE="Asbeddi n Open Voice OS - Asenqed n warrum"
HARDWARE_CONFIRMATION_MARK2_CONTENT="Yettwaf-d Raspberry Pi 4 akked TAS5806 n yimesli.\n\nAya yezmer ad yili d Mycroft Mark II, maca kra n tkarḍiwin n tmerna (HAT) zemrent ad d-fkent assaɣ i icban wa.\n\nArrum-a d Mycroft Mark II s tidet?"
HARDWARE_CONFIRMATION_DEVKIT_CONTENT="Yettwaf-d Raspberry Pi 4 akked TAS5806 d attiny1614.\n\nAya yezmer ad yili d Mycroft DevKit, maca kra n tkarḍiwin n tmerna (HAT) zemrent ad d-fkent assaɣ i icban wa.\n\nArrum-a d Mycroft DevKit s tidet?"
HARDWARE_CONFIRMATION_GENERIC_NOTE="Fren Uhu akken ad tkemmleḍ s wudem amatu n Raspberry Pi."

export CONTENT TITLE HARDWARE_CONFIRMATION_TITLE HARDWARE_CONFIRMATION_MARK2_CONTENT HARDWARE_CONFIRMATION_DEVKIT_CONTENT HARDWARE_CONFIRMATION_GENERIC_NOTE

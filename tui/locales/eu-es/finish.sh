#!/usr/bin/env bash
# The satellite note is defined before CONTENT so CONTENT can interpolate it. It is
# shown only when the caller asks for it, which is only after a satellite install -
# every other profile either runs the listener itself or has nothing to do with one.
# The command names and the values the installer fills in are not translated.
HIVEMIND_SATELLITE_NOTE="
Satelite honi oraindik hitz egiteko baimena eman behar zaio, ${HIVEMIND_HOST-}:${HIVEMIND_PORT:-5678} helbidean HiveMind entzulea exekutatzen ari den makinan:

  hivemind-core list-clients
  hivemind-core allow-msg recognizer_loop:utterance <node-id>

Erabili list-clients sarbide-gakoaren hasieran ${HIVEMIND_KEY_PREFIX-} duen Node ID aurkitzeko - hori da satelite hau. Baimena eman arte, satelitea konektatu eta autentifikatu egingo da, baina esaten duen guztia ukatu egingo da.
"
HIVEMIND_SATELLITE_HINT="${SHOW_HIVEMIND_SATELLITE_NOTE:+$HIVEMIND_SATELLITE_NOTE}"

# How the sign-in the installer tried went; at most one of the two is shown.
HIVEMIND_SIGNED_IN_NOTE="
The HiveMind listener at ${HIVEMIND_HOST-}:${HIVEMIND_PORT:-5678} accepted this satellite's access key and password.
"
HIVEMIND_SIGNED_IN_HINT="${SHOW_HIVEMIND_SIGNED_IN_NOTE:+$HIVEMIND_SIGNED_IN_NOTE}"
HIVEMIND_NOT_SIGNED_IN_NOTE="
WARNING: this satellite could not sign in to the HiveMind listener at ${HIVEMIND_HOST-}:${HIVEMIND_PORT:-5678}.

Check that the listener is running, and the address, port, access key and password, then run the installer again.
"
HIVEMIND_NOT_SIGNED_IN_HINT="${SHOW_HIVEMIND_NOT_SIGNED_IN_NOTE:+$HIVEMIND_NOT_SIGNED_IN_NOTE}"

# Shown only where the text client exists - finish.sh leaves the command empty for a
# satellite and for a containers server, neither of which has ovos-tui. The command
# itself is not translated.
OVOS_TEXT_CLIENT_NOTE="
To talk to it from a terminal, without a microphone:

  ${OVOS_TEXT_CLIENT_COMMAND-}
"
OVOS_TEXT_CLIENT_HINT="${OVOS_TEXT_CLIENT_COMMAND:+$OVOS_TEXT_CLIENT_NOTE}"

# The sign-in result comes first: below the closing words it would be off the screen.
CONTENT="$HIVEMIND_SIGNED_IN_HINT$HIVEMIND_NOT_SIGNED_IN_HINT
Instalazioa behar bezala amaitu da! 🎉

Zure ahots-laguntzailea prest dago. Pozik gaude ahots-laguntzaile honek eskaintzen dituen funtzio eta gaitasun sorta zabala arakatzeko.

Trebetasun-eginbide lehenetsia gaitu baduzu, zure laguntzailearekin elkarreraginean has zaitezke esanez:

  - Hey Mycroft, zer ordu da?
  - Hey Mycroft, zein da tenperatura?
  - Hey Mycroft, nork egin zaitu?
  - Hey Mycroft, nor da Ada Lovelace?
  - Hey Mycroft, zer esango luke Duke Nukemek?

Zure laguntzailearen ezarpenak ${CONFIG_FILE:-} konfigurazio fitxategian alda daitezke.

Etorkizunean laguntza edo eguneratzerik behar baduzu, jar zaitez harremanetan. Gozatu Open Voice OS esperientzia!
$OVOS_TEXT_CLIENT_HINT
$HIVEMIND_SATELLITE_HINT
"
TITLE="Ireki Voice OS instalazioa - Amaitu"

export CONTENT TITLE HIVEMIND_SATELLITE_NOTE HIVEMIND_SATELLITE_HINT OVOS_TEXT_CLIENT_NOTE OVOS_TEXT_CLIENT_HINT
export HIVEMIND_SIGNED_IN_NOTE HIVEMIND_SIGNED_IN_HINT HIVEMIND_NOT_SIGNED_IN_NOTE HIVEMIND_NOT_SIGNED_IN_HINT

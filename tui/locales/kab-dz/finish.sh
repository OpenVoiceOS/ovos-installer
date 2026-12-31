#!/usr/bin/env bash
# The satellite note is defined before CONTENT so CONTENT can interpolate it. It is
# shown only when the caller asks for it, which is only after a satellite install -
# every other profile either runs the listener itself or has nothing to do with one.
# The command names and the values the installer fills in are not translated.
HIVEMIND_SATELLITE_NOTE="
Agensa-a mazal ilaq ad as-yettwasireg ad immeslay, ɣef tmacint anda yetteddu umseflid n HiveMind deg ${HIVEMIND_HOST-}:${HIVEMIND_PORT:-5678}:

  hivemind-core list-clients
  hivemind-core allow-msg recognizer_loop:utterance <node-id>

Seqdec list-clients akken ad d-tafeḍ Node ID i yesɛan tasarut n unekcum ibeddun s ${HIVEMIND_KEY_PREFIX-} - wagi d agensa-a. Skud mazal ur tefkiḍ ara tasiregt-a, ad yeqqen yerna ad yessentem timagit-is akken iwata, maca ayen akk ara d-yini ad yettwagi.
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
Asbeddi yekfa akken iwata! 🎉

Amalal-ik n taɣect iheyya i useqdec. Nefṛeḥ imi ara d-tesnirmeḍ timahilin akked tzemmar n umalal-a n taɣect.

Ma tremdeḍ tamahilt n tzemmar timezwura, tzemreḍ ad tebduḍ ad temmeslayeḍ akked umalal-ik s taɣect:

- Azul a Mycroft, acḥal ssaɛa?
- A Mycroft, anda i tewweḍ teẓɣelt?
- A Mycroft, anwa i k-id-isnulfan?
- A Mycroft, anta i d Ada Lovelace?
- A Mycroft, d acu ara d-yini Duke Nukem?

Iɣewwaren n umalal-ik zemren ad ttwabeddlen deg ufaylu n twila ${CONFIG_FILE:-}.

Ma teḥwaǧeḍ tallalt neɣ ileqman sya d asawen, ur ttsetḥi ara ad aɣ-d-tnermseḍ. Faṛes tarmit-ik n Open Voice OS!
$OVOS_TEXT_CLIENT_HINT
$HIVEMIND_SATELLITE_HINT
"
TITLE="Asbeddi n Open Voice OS - Tagara"

export CONTENT TITLE HIVEMIND_SATELLITE_NOTE HIVEMIND_SATELLITE_HINT OVOS_TEXT_CLIENT_NOTE OVOS_TEXT_CLIENT_HINT
export HIVEMIND_SIGNED_IN_NOTE HIVEMIND_SIGNED_IN_HINT HIVEMIND_NOT_SIGNED_IN_NOTE HIVEMIND_NOT_SIGNED_IN_HINT

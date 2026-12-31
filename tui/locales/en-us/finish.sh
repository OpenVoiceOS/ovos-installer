#!/usr/bin/env bash
# The satellite note is defined before CONTENT so CONTENT can interpolate it. It is
# shown only when the caller asks for it, which is only after a satellite install -
# every other profile either runs the listener itself or has nothing to do with one.
# The command names and the values the installer fills in are not translated.
HIVEMIND_SATELLITE_NOTE="
This satellite still has to be allowed to speak, on the machine running the HiveMind listener at ${HIVEMIND_HOST-}:${HIVEMIND_PORT:-5678}:

  hivemind-core list-clients
  hivemind-core allow-msg recognizer_loop:utterance <node-id>

Use list-clients to find the Node ID whose access key begins ${HIVEMIND_KEY_PREFIX-} - that is this satellite. Until the grant is made it will connect and authenticate, and everything it says will be refused.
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
The installation has been successfully completed! 🎉

Your voice assistant is ready to go. We're excited for you to explore the wide array of features and capabilities this voice assistant has to offer.

${OVOS_SERVICE_SCOPE_HINT:-}

If you enabled the default skills feature then you can start to interact with your assistant by saying:

  - Hey Mycroft, what time is it?
  - Hey Mycroft, what is the temperature?
  - Hey Mycroft, who made you?
  - Hey Mycroft, who is Ada Lovelace?
  - Hey Mycroft, what would Duke Nukem say?

The settings of your assistant could be changed in the ${CONFIG_FILE:-} configuration file.

Should you need any assistance or updates in the future, feel free to reach out. Enjoy your Open Voice OS experience!

Press OK to exit the installer.
$OVOS_TEXT_CLIENT_HINT
$HIVEMIND_SATELLITE_HINT
"
TITLE="Open Voice OS Installation - Finish"

export CONTENT TITLE HIVEMIND_SATELLITE_NOTE HIVEMIND_SATELLITE_HINT OVOS_TEXT_CLIENT_NOTE OVOS_TEXT_CLIENT_HINT
export HIVEMIND_SIGNED_IN_NOTE HIVEMIND_SIGNED_IN_HINT HIVEMIND_NOT_SIGNED_IN_NOTE HIVEMIND_NOT_SIGNED_IN_HINT

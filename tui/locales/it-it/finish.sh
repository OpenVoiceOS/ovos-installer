#!/usr/bin/env bash
# The satellite note is defined before CONTENT so CONTENT can interpolate it. It is
# shown only when the caller asks for it, which is only after a satellite install -
# every other profile either runs the listener itself or has nothing to do with one.
# The command names and the values the installer fills in are not translated.
HIVEMIND_SATELLITE_NOTE="
Questo satellite deve ancora essere autorizzato a parlare, sulla macchina che esegue l'ascoltatore di HiveMind all'indirizzo ${HIVEMIND_HOST-}:${HIVEMIND_PORT:-5678}:

  hivemind-core list-clients
  hivemind-core allow-msg recognizer_loop:utterance <node-id>

Usa list-clients per trovare il Node ID la cui chiave di accesso inizia ${HIVEMIND_KEY_PREFIX-} - si tratta di questo satellite. Finché l'autorizzazione non viene concessa, il satellite si collegherà e si autenticherà correttamente, ma tutto ciò che dice verrà rifiutato.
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
Per parlarci da un terminale, senza microfono:

  ${OVOS_TEXT_CLIENT_COMMAND-}
"
OVOS_TEXT_CLIENT_HINT="${OVOS_TEXT_CLIENT_COMMAND:+$OVOS_TEXT_CLIENT_NOTE}"

# The sign-in result comes first: below the closing words it would be off the screen.
CONTENT="$HIVEMIND_SIGNED_IN_HINT$HIVEMIND_NOT_SIGNED_IN_HINT
L'installazione è stata completata con successo! 🎉

Il vostro assistente vocale è ora pronto per l'uso. Non vediamo l'ora di farvi esplorare l'ampia gamma di funzioni e possibilità di questo assistente vocale.

Se avete attivato la funzione Competenze, potete interagire con il vostro assistente dicendo:

  - Hey Mycroft, che ore sono?
  - Hey Mycroft, che temperatura c'è?
  - Hey Mycroft, chi ti ha fatto?
  - Hey Mycroft, chi è Ada Lovelace?
  - Hey Mycroft, cosa direbbe Duke Nukem?

Le impostazioni della procedura guidata possono essere modificate nel file di configurazione ${CONFIG_FILE:-}.

Se in futuro avrete bisogno di assistenza o di aggiornamenti, non esitate a contattarci. Buon divertimento con Open Voice OS!
$OVOS_TEXT_CLIENT_HINT
$HIVEMIND_SATELLITE_HINT
"
TITLE="Installazione di Open Voice OS - Conclusione"

export CONTENT TITLE HIVEMIND_SATELLITE_NOTE HIVEMIND_SATELLITE_HINT OVOS_TEXT_CLIENT_NOTE OVOS_TEXT_CLIENT_HINT
export HIVEMIND_SIGNED_IN_NOTE HIVEMIND_SIGNED_IN_HINT HIVEMIND_NOT_SIGNED_IN_NOTE HIVEMIND_NOT_SIGNED_IN_HINT

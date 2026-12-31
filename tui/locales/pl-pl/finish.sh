#!/usr/bin/env bash
# The satellite note is defined before CONTENT so CONTENT can interpolate it. It is
# shown only when the caller asks for it, which is only after a satellite install -
# every other profile either runs the listener itself or has nothing to do with one.
# The command names and the values the installer fills in are not translated.
HIVEMIND_SATELLITE_NOTE="
Ten satelita musi jeszcze otrzymać pozwolenie na mówienie - na maszynie, na której działa nasłuch HiveMind, pod adresem ${HIVEMIND_HOST-}:${HIVEMIND_PORT:-5678}:

  hivemind-core list-clients
  hivemind-core allow-msg recognizer_loop:utterance <node-id>

Użyj list-clients, aby znaleźć Node ID, którego klucz dostępu zaczyna się od ${HIVEMIND_KEY_PREFIX-} - to właśnie ten satelita. Dopóki uprawnienie nie zostanie nadane, satelita będzie się łączyć i uwierzytelniać, ale wszystko, co powie, zostanie odrzucone.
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
Aby porozmawiać z nim z terminala, bez mikrofonu:

  ${OVOS_TEXT_CLIENT_COMMAND-}
"
OVOS_TEXT_CLIENT_HINT="${OVOS_TEXT_CLIENT_COMMAND:+$OVOS_TEXT_CLIENT_NOTE}"

# The sign-in result comes first: below the closing words it would be off the screen.
CONTENT="$HIVEMIND_SIGNED_IN_HINT$HIVEMIND_NOT_SIGNED_IN_HINT
Instalacja została pomyślnie ukończona! 🎉

Twój asystent głosowy jest gotowy do użycia. Cieszymy się, że możesz odkryć szeroką gamę funkcji i możliwości, jakie oferuje ten asystent głosowy.

Jeśli włączyłeś funkcję domyślnych umiejętności, możesz zacząć interakcję ze swoim asystentem, mówiąc:

- Hej Mycroft, która godzina?
- Hej Mycroft, jaka jest temperatura?
- Hej Mycroft, kto cię stworzył?
- Hej Mycroft, kim jest Ada Lovelace?
- Hej Mycroft, co powiedziałby Duke Nukem?

Ustawienia asystenta można zmienić w pliku konfiguracyjnym ${CONFIG_FILE:-}.

Jeśli w przyszłości będziesz potrzebować pomocy lub aktualizacji, skontaktuj się z nami. Ciesz się korzystaniem z Open Voice OS!
$OVOS_TEXT_CLIENT_HINT
$HIVEMIND_SATELLITE_HINT
"
TITLE="Instalacja Open Voice OS – Zakończ"

export CONTENT TITLE HIVEMIND_SATELLITE_NOTE HIVEMIND_SATELLITE_HINT OVOS_TEXT_CLIENT_NOTE OVOS_TEXT_CLIENT_HINT
export HIVEMIND_SIGNED_IN_NOTE HIVEMIND_SIGNED_IN_HINT HIVEMIND_NOT_SIGNED_IN_NOTE HIVEMIND_NOT_SIGNED_IN_HINT

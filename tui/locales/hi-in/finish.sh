#!/usr/bin/env bash
# The satellite note is defined before CONTENT so CONTENT can interpolate it. It is
# shown only when the caller asks for it, which is only after a satellite install -
# every other profile either runs the listener itself or has nothing to do with one.
# The command names and the values the installer fills in are not translated.
HIVEMIND_SATELLITE_NOTE="
इस सैटेलाइट को बोलने की अनुमति अभी दी जानी बाकी है। यह अनुमति उस मशीन पर दी जाती है जिस पर HiveMind listener चल रहा है, पते ${HIVEMIND_HOST-}:${HIVEMIND_PORT:-5678} पर:

  hivemind-core list-clients
  hivemind-core allow-msg recognizer_loop:utterance <node-id>

list-clients चलाकर वह Node ID ढूँढें जिसकी एक्सेस कुंजी ${HIVEMIND_KEY_PREFIX-} से शुरू होती है - वही यह सैटेलाइट है। जब तक यह अनुमति नहीं दी जाती, यह जुड़ भी जाएगा और प्रमाणीकरण भी पूरा कर लेगा, लेकिन यह जो कुछ भी कहेगा वह अस्वीकार कर दिया जाएगा।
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
स्थापना सफलतापूर्वक पूर्ण हो गई है! 🎉

आपका voice assistant वॉयस असिस्टेंट (voice assistant) कार्य करने के लिए तैयार है। हम इस वॉयस असिस्टेंट (voice assistant) द्वारा पेश की जाने वाली सुविधाओं और क्षमताओं की विस्तृत श्रृंखला का पता लगाने के लिए उत्साहित हैं।

यदि आपने डिफ़ॉल्ट (default) कौशल सुविधा सक्षम की है तो आप यह कहकर अपने सहायक के साथ बातचीत करना शुरू कर सकते हैं:

  - Hey Mycroft, समय क्या हुआ?
  - Hey Mycroft, तापमान क्या है?
  - Hey Mycroft, आपको किसने बनाया?
  - Hey Mycroft, एडा लवलेस कौन है?
  - Hey Mycroft, ड्यूक नुकेम क्या कहेंगे?

आपके सहायक की सेटिंग्स को ${CONFIG_FILE:-} कॉन्फ़िगरेशन फ़ाइल(configuration file) में बदला जा सकता है।

यदि आपको भविष्य में किसी सहायता या अपडेट की आवश्यकता हो तो बेझिझक संपर्क करें। अपने Open Voice OS अनुभव का आनंद लें!
$OVOS_TEXT_CLIENT_HINT
$HIVEMIND_SATELLITE_HINT
"
TITLE="Open Voice OS Installation - अन्त"

export CONTENT TITLE HIVEMIND_SATELLITE_NOTE HIVEMIND_SATELLITE_HINT OVOS_TEXT_CLIENT_NOTE OVOS_TEXT_CLIENT_HINT
export HIVEMIND_SIGNED_IN_NOTE HIVEMIND_SIGNED_IN_HINT HIVEMIND_NOT_SIGNED_IN_NOTE HIVEMIND_NOT_SIGNED_IN_HINT

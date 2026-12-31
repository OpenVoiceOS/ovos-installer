import json
import os
from os.path import dirname

TEMPLATE = """
#!/usr/bin/env bash
CONTENT="
{content}
"
TITLE="{title}"

export CONTENT TITLE

"""

OVERCLOCK_TEMPLATE = """
#!/usr/bin/env bash
OVERCLOCK_CONTENT="
{content}
"
OVERCLOCK_TITLE="{title}"

export OVERCLOCK_CONTENT OVERCLOCK_TITLE
"""

MISC_TEMPLATE = """
#!/usr/bin/env bash
OK_BUTTON="{ok_button}"
YES_BUTTON="{yes_button}"
NO_BUTTON="{no_button}"
BACK_BUTTON="{back_button}"
QUIT_BUTTON="{quit_button}"
QUIT_TITLE="{quit_title}"
QUIT_CONTENT="{quit_content}"
NAV_HINT="{nav_hint}"

export OK_BUTTON YES_BUTTON NO_BUTTON BACK_BUTTON QUIT_BUTTON QUIT_TITLE QUIT_CONTENT NAV_HINT
"""

METHODS_TEMPLATE = """
#!/usr/bin/env bash
CONTENT="
{content}
"
LOCKED_CONTENT="
{locked_content}
"
TITLE="{title}"

export CONTENT LOCKED_CONTENT TITLE
"""

DETECTION_TEMPLATE = """
#!/usr/bin/env bash
CONTENT="
{content}
"
TITLE="{title}"

HARDWARE_CONFIRMATION_TITLE="{hardware_confirmation_title}"
HARDWARE_CONFIRMATION_MARK2_CONTENT="{hardware_confirmation_mark2_content}"
HARDWARE_CONFIRMATION_DEVKIT_CONTENT="{hardware_confirmation_devkit_content}"
HARDWARE_CONFIRMATION_GENERIC_NOTE="{hardware_confirmation_generic_note}"

export CONTENT TITLE HARDWARE_CONFIRMATION_TITLE HARDWARE_CONFIRMATION_MARK2_CONTENT HARDWARE_CONFIRMATION_DEVKIT_CONTENT HARDWARE_CONFIRMATION_GENERIC_NOTE
"""

SUMMARY_TEMPLATE = """
#!/usr/bin/env bash
CONTENT="
{content}
"
TITLE="{title}"

SUMMARY_STATE_ENABLED="{state_enabled}"
SUMMARY_STATE_DISABLED="{state_disabled}"
SUMMARY_STATE_UNSUPPORTED_PROFILE="{state_unsupported_profile}"
SUMMARY_STATE_MISSING_URL="{state_missing_url}"
SUMMARY_STATE_MISSING_CONFIGURATION="{state_missing_configuration}"
SUMMARY_SPEECH_LOCAL="{speech_local}"
SUMMARY_SPEECH_PUBLIC="{speech_public}"
SUMMARY_SPEECH_PUBLIC_HARDWARE="{speech_public_hardware}"
SUMMARY_SPEECH_PUBLIC_SETUP="{speech_public_setup}"
SUMMARY_SPEECH_UNUSED="{speech_unused}"

export CONTENT TITLE SUMMARY_STATE_ENABLED SUMMARY_STATE_DISABLED SUMMARY_STATE_UNSUPPORTED_PROFILE SUMMARY_STATE_MISSING_URL SUMMARY_STATE_MISSING_CONFIGURATION SUMMARY_SPEECH_LOCAL SUMMARY_SPEECH_PUBLIC SUMMARY_SPEECH_PUBLIC_HARDWARE SUMMARY_SPEECH_PUBLIC_SETUP SUMMARY_SPEECH_UNUSED
"""

FEATURES_TEMPLATE = """
#!/usr/bin/env bash
CONTENT="
{content}
"
TITLE="{title}"
SKILL_DESCRIPTION="{skill_description}"
EXTRA_SKILL_DESCRIPTION="{extra_skill_description}"
GUI_DESCRIPTION="{gui_description}"
HOMEASSISTANT_DESCRIPTION="{homeassistant_description}"
LLM_DESCRIPTION="{llm_description}"

export CONTENT TITLE SKILL_DESCRIPTION EXTRA_SKILL_DESCRIPTION GUI_DESCRIPTION HOMEASSISTANT_DESCRIPTION LLM_DESCRIPTION
"""

SPEECH_TEMPLATE = """
#!/usr/bin/env bash
CONTENT="
{content}
"
TITLE="{title}"
LOCAL_DESCRIPTION="{local_description}"
PUBLIC_DESCRIPTION="{public_description}"

export CONTENT TITLE LOCAL_DESCRIPTION PUBLIC_DESCRIPTION
"""

WAKE_WORD_TEMPLATE = """
#!/usr/bin/env bash
CONTENT="
{content}
"
TITLE="{title}"

export CONTENT TITLE
"""

SAT_TEMPLATE = """
#!/usr/bin/env bash
# Global message
content="{content}"

# Host
CONTENT_HOST="
$content

{content_host}
"

# Port
CONTENT_PORT="
$content

{content_port}
"

# Key
CONTENT_KEY="
$content

{content_key}
"

# Password
CONTENT_PASSWORD="
$content

{content_password}
"

TITLE_HOST="{title_host}"
TITLE_PORT="{title_port}"
TITLE_KEY="{title_key}"
TITLE_PASSWORD="{title_password}"

export CONTENT_HOST CONTENT_PORT CONTENT_KEY CONTENT_PASSWORD TITLE_HOST TITLE_PORT TITLE_KEY TITLE_PASSWORD

"""

FINISH_TEMPLATE = """
#!/usr/bin/env bash
# The satellite note is defined before CONTENT so CONTENT can interpolate it. It is
# shown only when the caller asks for it, which is only after a satellite install -
# every other profile either runs the listener itself or has nothing to do with one.
# The command names and the values the installer fills in are not translated.
HIVEMIND_SATELLITE_NOTE="
{hivemind_satellite_note}
"
HIVEMIND_SATELLITE_HINT="${{SHOW_HIVEMIND_SATELLITE_NOTE:+$HIVEMIND_SATELLITE_NOTE}}"

# How the sign-in the installer tried went; at most one of the two is shown.
HIVEMIND_SIGNED_IN_NOTE="
{hivemind_signed_in_note}
"
HIVEMIND_SIGNED_IN_HINT="${{SHOW_HIVEMIND_SIGNED_IN_NOTE:+$HIVEMIND_SIGNED_IN_NOTE}}"
HIVEMIND_NOT_SIGNED_IN_NOTE="
{hivemind_not_signed_in_note}
"
HIVEMIND_NOT_SIGNED_IN_HINT="${{SHOW_HIVEMIND_NOT_SIGNED_IN_NOTE:+$HIVEMIND_NOT_SIGNED_IN_NOTE}}"

# Shown only where the text client exists - finish.sh leaves the command empty for a
# satellite and for a containers server, neither of which has ovos-tui. The command
# itself is not translated.
OVOS_TEXT_CLIENT_NOTE="
{ovos_text_client_note}

  ${{OVOS_TEXT_CLIENT_COMMAND-}}
"
OVOS_TEXT_CLIENT_HINT="${{OVOS_TEXT_CLIENT_COMMAND:+$OVOS_TEXT_CLIENT_NOTE}}"

# The sign-in result comes first: below the closing words it would be off the screen.
CONTENT="$HIVEMIND_SIGNED_IN_HINT$HIVEMIND_NOT_SIGNED_IN_HINT
{content}
$OVOS_TEXT_CLIENT_HINT
$HIVEMIND_SATELLITE_HINT
"
TITLE="{title}"

export CONTENT TITLE HIVEMIND_SATELLITE_NOTE HIVEMIND_SATELLITE_HINT OVOS_TEXT_CLIENT_NOTE OVOS_TEXT_CLIENT_HINT
export HIVEMIND_SIGNED_IN_NOTE HIVEMIND_SIGNED_IN_HINT HIVEMIND_NOT_SIGNED_IN_NOTE HIVEMIND_NOT_SIGNED_IN_HINT
"""

TEMPLATES = {
    "misc.sh": MISC_TEMPLATE,
    "channels.sh": TEMPLATE,
    "detection.sh": DETECTION_TEMPLATE,
    "features.sh": FEATURES_TEMPLATE,
    "finish.sh": FINISH_TEMPLATE,
    "methods.sh": METHODS_TEMPLATE,
    "overclock.sh": OVERCLOCK_TEMPLATE,
    "profiles.sh": TEMPLATE,
    "satellite.sh": SAT_TEMPLATE,
    "speech.sh": SPEECH_TEMPLATE,
    "summary.sh": SUMMARY_TEMPLATE,
    "telemetry.sh": TEMPLATE,
    "tuning.sh": TEMPLATE,
    "uninstall.sh": TEMPLATE,
    "update.sh": TEMPLATE,
    "usage_telemetry.sh": TEMPLATE,
    "welcome.sh": TEMPLATE,
    "wake_word.sh": WAKE_WORD_TEMPLATE
}

TRANSLATIONS_FOLDER = f"{dirname(dirname(__file__))}/translations"
LOCALE_FOLDER = f"{dirname(dirname(__file__))}/tui/locales"


def load_lang_data(lang):
    with open(f"{TRANSLATIONS_FOLDER}/{lang}/strings.json") as f:
        data = json.load(f)
    return data


EN_DATA = load_lang_data("en-us")


def update_locale(lang):
    data = load_lang_data(lang)
    for f, template in TEMPLATES.items():
        if f not in data and f not in EN_DATA:
            continue
        keys = {k.lower(): v for k, v in data.get(f, {}).items()}
        # A locale lags behind en-us until a new string is translated. Fill the
        # gap, a whole new screen included, with English instead of failing on
        # it or leaving the locale without the file the screen loads.
        for key, value in EN_DATA.get(f, {}).items():
            keys.setdefault(key.lower(), value)
        os.makedirs(f"{LOCALE_FOLDER}/{lang}", exist_ok=True)
        with open(f"{LOCALE_FOLDER}/{lang}/{f}", "w") as f:
            f.write(template.format(**keys).strip()+"\n")


for lang in os.listdir(TRANSLATIONS_FOLDER):
    update_locale(lang)

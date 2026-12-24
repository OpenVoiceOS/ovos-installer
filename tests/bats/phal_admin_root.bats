#!/usr/bin/env bats
#
# The PHAL admin service runs as root, so nothing it executes or reads may be below
# the user's home. The unit, the launchd entry, the wrapper and the settings are
# rendered here as ansible renders them, with a home that is easy to find.

function setup() {
    load "$HOME/shell-testing/test_helper/bats-support/load"
    load "$HOME/shell-testing/test_helper/bats-assert/load"

    if ! command -v ansible-playbook >/dev/null 2>&1; then
        skip "ansible-playbook is not available"
    fi

    T="$(mktemp -d "${BATS_TEST_TMPDIR:-/tmp}/phaladmin.XXXXXX")"
    R="$PWD/ansible/roles/ovos_services"
    cat >"$T/play.yml" <<YAML
- hosts: localhost
  gather_facts: false
  vars_files:
    - $R/defaults/main.yml
  vars:
    ovos_installer_user: tester
    ovos_installer_group: tester
    ovos_installer_uid: 4242
    ovos_installer_user_home: /home/tester
    ovos_installer_profile: ovos
    ovos_installer_method: virtualenv
    ovos_installer_locale: pt-pt
    ovos_installer_tuning: false
    ansible_facts:
      system: "{{ system }}"
  tasks:
    - ansible.builtin.template:
        src: "$R/templates/{{ item.src }}"
        dest: "$T/{{ item.dest }}"
        mode: "0644"
      loop:
        - { src: virtualenv/ovos-phal-admin.service.j2, dest: unit }
        - { src: virtualenv/wrapper-ovos-phal-admin.sh.j2, dest: wrapper }
        - { src: admin/mycroft.conf.j2, dest: conf }
    - ansible.builtin.template:
        src: "$R/templates/launchd/service.plist.j2"
        dest: "$T/plist"
        mode: "0644"
      loop: "{{ ovos_services_launchd_unit_definitions | selectattr('scope', 'equalto', 'system') | list }}"
YAML
}

function teardown() {
    [ -n "${T:-}" ] && rm -rf "$T"
}

# render <Linux|Darwin>
function render() {
    run ansible-playbook -i localhost, -c local "$T/play.yml" -e "system=$1"
    assert_success
}

@test "phal_admin_unit_and_wrapper_use_nothing_below_the_user_home" {
    render Linux
    run grep -F "/home/tester" "$T/unit" "$T/wrapper"
    assert_failure
    run grep -E '%h|PYTHONPATH|EnvironmentFile' "$T/unit" "$T/wrapper"
    assert_failure
    # What the service writes is removed with it.
    run grep -x "Environment=XDG_CONFIG_HOME=/opt/ovos-phal-admin/xdg/config" "$T/unit"
    assert_success
    run grep -x "Environment=XDG_CACHE_HOME=/opt/ovos-phal-admin/xdg/cache" "$T/unit"
    assert_success
    run grep -x "ExecStart=/opt/ovos-phal-admin/wrapper-ovos-phal-admin.sh" "$T/unit"
    assert_success
    run grep -x "exec /opt/ovos-phal-admin/venv/bin/ovos_PHAL_admin" "$T/wrapper"
    assert_success
    run grep -x "Environment=OVOS_DISTRIBUTION_CONFIG=/etc/ovos-phal-admin/mycroft.conf" "$T/unit"
    assert_success
    # The service has its own temporary folder.
    run grep -x "RuntimeDirectory=ovos-phal-admin" "$T/unit"
    assert_success
    run grep -x "Environment=TMPDIR=/run/ovos-phal-admin" "$T/unit"
    assert_success
}

@test "phal_admin_launchd_entry_and_wrapper_use_nothing_below_the_user_home" {
    render Darwin
    run grep -F "/home/tester" "$T/plist" "$T/wrapper"
    assert_failure
    run grep -F "<string>/opt/ovos-phal-admin/venv/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>" "$T/plist"
    assert_success
    run grep -F "<string>/var/log/ovos-phal-admin.log</string>" "$T/plist"
    assert_success
    run grep -F "/var/root/." "$T/plist"
    assert_failure
    run bash -n "$T/wrapper"
    assert_success
    run grep -A1 -F "<key>TMPDIR</key>" "$T/plist"
    assert_output --partial "<string>/opt/ovos-phal-admin/tmp</string>"
}

@test "phal_admin_settings_hold_what_the_service_needs" {
    render Linux
    run python3 - "$T/conf" <<'PY'
import json, re, sys
conf = json.loads(re.sub(r"(?m)^\s*//.*$", "", open(sys.argv[1]).read()))
assert conf["lang"] == "pt-pt", conf
assert conf["websocket"]["host"] == "127.0.0.1", conf
assert conf["PHAL"]["admin"]["ovos-PHAL-plugin-system"] == {
    "core_service_user": "tester", "enabled": True}, conf
PY
    assert_success
}

@test "phal_admin_wrapper_path_is_outside_usr_local" {
    run grep -x 'ovos_services_wrapper_path: "{{ ovos_services_admin_prefix }}/wrapper-ovos-phal-admin.sh"' \
        ansible/roles/ovos_services/defaults/main.yml
    assert_success
}

@test "installer_warns_about_admin_settings_left_in_the_user_configuration" {
    python3 - "$PWD/ansible/roles/ovos_config/tasks/install.yml" "$T/tasks.yml" <<'PY'
import sys, yaml
name = "Find settings for the PHAL admin service in the user's configuration"
tasks = [t for t in yaml.safe_load(open(sys.argv[1])) if t.get("name") == name]
assert len(tasks) == 1, tasks
yaml.safe_dump(tasks, open(sys.argv[2], "w"), sort_keys=False)
PY
    cat >"$T/user.conf" <<'JSON'
// a comment, as people write them
{"websocket": {"host": "127.0.0.1", "port": 9999, "route": "/core"},
 "PHAL": {"admin": {"ovos-PHAL-plugin-system": {"enabled": true, "reboot_script": "~/r.sh"},
                    "other-plugin": {"enabled": true}}}}
JSON
    cat >"$T/warn.yml" <<YAML
- hosts: localhost
  gather_facts: false
  vars:
    ovos_installer_method: virtualenv
    ovos_installer_profile: ovos
    ovos_config_mycroft_conf_path: $T/user.conf
    ovos_config_existing_conf:
      content: "{{ lookup('file', '$T/user.conf') | b64encode }}"
  tasks:
    - ansible.builtin.import_tasks: $T/tasks.yml
YAML
    run ansible-playbook -i localhost, -c local "$T/warn.yml"
    assert_success
    assert_output --partial "PHAL.admin.ovos-PHAL-plugin-system.reboot_script, PHAL.admin.other-plugin, websocket.port."
}

# An uninstall removes both root-owned directories.
@test "phal_admin_virtualenv_and_settings_are_removed_on_uninstall" {
    for file in uninstall.yml uninstall-launchd.yml; do
        run grep -F 'ovos_services_admin_prefix' "ansible/roles/ovos_services/tasks/$file"
        assert_success
        run grep -F 'ovos_services_admin_config_dir' "ansible/roles/ovos_services/tasks/$file"
        assert_success
    done
}

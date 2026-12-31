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
    # ansible-core before 2.19 evaluates every launchd definition, the user ones too.
    ovos_installer_enable_ggwave: false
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

@test "phal_admin_wrapper_path_is_removed_wherever_it_is" {
    for file in uninstall.yml uninstall-launchd.yml; do
        run grep -F -- '- "{{ ovos_services_wrapper_path }}"' "ansible/roles/ovos_services/tasks/$file"
        assert_success
    done
}

# Runs the tasks of admin.yml with the given names against a virtualenv of this host.
function admin_tasks() {
    python3 - "$R/tasks/admin.yml" "$T/tasks.yml" "$@" <<'PY'
import sys, yaml
def walk(tasks):
    for task in tasks:
        yield task
        yield from walk(task.get("block", []))
found = {t.get("name"): t for t in walk(yaml.safe_load(open(sys.argv[1])))}
yaml.safe_dump([found[n] for n in sys.argv[3:]], open(sys.argv[2], "w"), sort_keys=False)
PY
}

@test "phal_admin_virtualenv_of_another_python_is_replaced" {
    mkdir -p "$T/venv/bin"
    # a virtualenv made for 3.9, while 3.11 is asked for
    printf '#!/bin/sh\necho 3.9.1\n' >"$T/venv/bin/python"
    chmod +x "$T/venv/bin/python"
    admin_tasks "Look for an earlier PHAL admin virtualenv" \
        "Read the Python of an earlier PHAL admin virtualenv" \
        "Replace a PHAL admin virtualenv made for another Python"
    printf -- '---\n- name: Stop stand-in\n  ansible.builtin.debug:\n    msg: stopped\n' >"$T/admin-stop.yml"
    cat >"$T/venv.yml" <<YAML
- hosts: localhost
  gather_facts: false
  vars:
    ovos_services_admin_venv_path: $T/venv
    ovos_services_admin_python: "3.11"
  tasks:
    - ansible.builtin.import_tasks: $T/tasks.yml
YAML

    # the same version is kept
    run ansible-playbook -i localhost, -c local "$T/venv.yml" -e ovos_services_admin_python=3.9
    assert_success
    [ -d "$T/venv" ]

    run ansible-playbook -i localhost, -c local "$T/venv.yml"
    assert_success
    assert_output --partial "stopped"
    [ ! -e "$T/venv" ]

    # nothing to replace on a first install
    run ansible-playbook -i localhost, -c local "$T/venv.yml"
    assert_success
    refute_output --partial "stopped"
}

@test "phal_admin_package_upgrade_counts_as_a_change" {
    python3 - "$R/tasks/admin.yml" >"$T/changed_when" <<'PY'
import sys, yaml
def walk(tasks):
    for task in tasks:
        yield task
        yield from walk(task.get("block", []))
task = next(t for t in walk(yaml.safe_load(open(sys.argv[1])))
            if t.get("name") == "Install ovos-PHAL and the admin plugins")
print(" ".join(task["changed_when"].split()))
PY
    cat >"$T/changed.yml" <<YAML
- hosts: localhost
  gather_facts: false
  tasks:
    - ansible.builtin.assert:
        that: (($(cat "$T/changed_when")) | bool) == item.changed
      vars:
        ovos_services_admin_install:
          stdout: ""
          stderr: "{{ item.err }}"
      loop:
        - { err: "Installed 1 package in 1ms", changed: true }
        - { err: "Uninstalled 1 package in 1ms", changed: true }
        - { err: "Checked 4 packages in 0ms", changed: false }
YAML
    run ansible-playbook -i localhost, -c local "$T/changed.yml"
    assert_success
}

@test "phal_admin_files_stay_while_the_service_still_runs" {
    mkdir -p "$T/bin" "$T/units"
    touch "$T/units/ovos-phal-admin.service"
    printf '#!/bin/sh\necho "$STATE"\n' >"$T/bin/systemctl"
    chmod +x "$T/bin/systemctl"
    python3 - "$R/tasks/admin-stop.yml" "$T/tasks.yml" <<'PY'
import sys, yaml
keep = ("Look for a PHAL admin service", "Look for a running systemd",
        "Check that the PHAL admin service no longer runs (systemd)")
tasks = [t for t in yaml.safe_load(open(sys.argv[1])) if t["name"] in keep]
assert len(tasks) == 3, tasks
yaml.safe_dump(tasks, open(sys.argv[2], "w"), sort_keys=False)
PY
    cat >"$T/stop.yml" <<YAML
- hosts: localhost
  gather_facts: false
  vars_files:
    - $R/defaults/main.yml
  environment:
    PATH: "$T/bin:/usr/bin:/bin"
    STATE: "{{ state }}"
  tasks:
    - ansible.builtin.import_tasks: $T/tasks.yml
YAML
    # stop <state systemctl answers> <systemd runtime folder>
    stop() {
        run ansible-playbook -i localhost, -c local "$T/stop.yml" -e "state=$1" \
            -e ovos_services_manager=systemd -e "ovos_services_systemd_system_path=$T/units" \
            -e "ovos_services_systemd_runtime_path=$2"
    }
    local state
    for state in inactive failed; do
        stop "$state" "$T/units"
        assert_success
    done
    for state in active activating maintenance ""; do
        stop "$state" "$T/units"
        assert_failure
    done
    # without a running systemd there is nothing to ask, and uninstall goes on
    stop "" "$T/no-systemd"
    assert_success
}


@test "phal_admin_uninstall_confirms_the_service_stopped_before_it_deletes" {
    local file
    for file in uninstall.yml uninstall-launchd.yml; do
        run python3 - "$R/tasks/$file" <<'PY'
import sys, yaml
tasks = yaml.safe_load(open(sys.argv[1]))
stop = next(i for i, t in enumerate(tasks) if t.get("ansible.builtin.import_tasks") == "admin-stop.yml")
first_delete = next(i for i, t in enumerate(tasks)
                    if t.get("ansible.builtin.file", {}).get("state") == "absent"
                    and any(word in str(t) for word in ("admin", "unit_files")))
assert stop < first_delete, (stop, first_delete)
assert tasks[stop].get("become") is True
PY
        assert_success
    done
}

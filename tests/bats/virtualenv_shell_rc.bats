#!/usr/bin/env bats
#
# The installer writes two lines into the user's shell init file and takes them out
# again on uninstall. It used to match them as "^PATH" and "^VIRTUAL_ENV", which
# overwrote the user's own PATH line and then deleted every one of them. The tasks
# are taken from venv.yml and uninstall.yml as they are and run under
# ansible-playbook against a shell init file in a temporary directory.

function setup() {
    load "$HOME/shell-testing/test_helper/bats-support/load"
    load "$HOME/shell-testing/test_helper/bats-assert/load"

    if ! command -v ansible-playbook >/dev/null 2>&1; then
        skip "ansible-playbook is not available"
    fi

    T="$(mktemp -d "${BATS_TEST_TMPDIR:-/tmp}/shellrc.XXXXXX")"
    VENV="$T/home/zoé/.venvs/ovos"
    RC="$T/rc"
    cat >"$T/user-lines" <<'RC'
export EDITOR=vim
PATH="$HOME/.cargo/bin:$PATH"
VIRTUAL_ENV_DISABLE_PROMPT=1
PATH=$PATH:/opt/zoé/bin
alias ll='ls -l'
RC
    cp "$T/user-lines" "$RC"

    python3 - "$PWD/ansible/roles/ovos_virtualenv/tasks" "$T" <<'PY'
import sys, yaml
tasks_dir, out = sys.argv[1], sys.argv[2]
wanted = {
    "install": ("venv.yml", "Add VIRTUAL_ENV variable to shell init file and update user PATH"),
    "uninstall": ("uninstall.yml", "Remove VIRTUAL_ENV variable and update PATH in shell init file"),
}
for action, (source, name) in wanted.items():
    tasks = [t for t in yaml.safe_load(open(f"{tasks_dir}/{source}")) if t.get("name") == name]
    assert len(tasks) == 1, (source, name)
    task = tasks[0]
    # Ownership needs real accounts and the guards need facts: the edit is under test.
    for key in ("owner", "group"):
        task["ansible.builtin.lineinfile"].pop(key, None)
    task.pop("when", None)
    task.pop("tags", None)
    play = [{"hosts": "localhost", "gather_facts": False, "tasks": [task]}]
    yaml.safe_dump(play, open(f"{out}/{action}.yml", "w"), sort_keys=False, allow_unicode=True)
PY
}

function teardown() {
    # An if: a skipped setup leaves T unset, and teardown must still succeed.
    if [ -n "${T:-}" ]; then
        rm -rf "$T"
    fi
}

# play <install|uninstall>
function play() {
    run ansible-playbook -i localhost, -c local "$T/$1.yml" -e "{
        \"ovos_virtualenv_path\": \"$VENV\", \"ovos_virtualenv_shell_init_file\": \"$RC\"
    }"
    assert_success
}

@test "shell rc: install adds its two lines and leaves the user's PATH lines alone" {
    play install
    run cat "$RC"
    assert_output "$(cat "$T/user-lines")
VIRTUAL_ENV=$VENV
PATH=\$PATH:$VENV/bin"
}

@test "shell rc: VIRTUAL_ENV is the virtualenv, not its bin directory" {
    play install
    run grep '^VIRTUAL_ENV=' "$RC"
    assert_output "VIRTUAL_ENV=$VENV"
}

@test "shell rc: installing twice adds nothing more" {
    play install
    cp "$RC" "$T/once"
    play install
    run diff "$T/once" "$RC"
    assert_success
}

@test "shell rc: an older install's VIRTUAL_ENV line is corrected in place" {
    printf 'VIRTUAL_ENV=%s/bin\nPATH=$PATH:%s/bin\n' "$VENV" "$VENV" >>"$RC"
    play install
    run cat "$RC"
    assert_output "$(cat "$T/user-lines")
VIRTUAL_ENV=$VENV
PATH=\$PATH:$VENV/bin"
}

@test "shell rc: uninstall removes only the installer's lines" {
    play install
    play uninstall
    run diff "$T/user-lines" "$RC"
    assert_success
}

@test "shell rc: uninstall removes what an older installer wrote" {
    printf 'VIRTUAL_ENV=%s/bin\nPATH=$PATH:%s/bin\n' "$VENV" "$VENV" >>"$RC"
    play uninstall
    run diff "$T/user-lines" "$RC"
    assert_success
}

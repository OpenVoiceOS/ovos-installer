#!/usr/bin/env bats
#
# The ovos_dkms role installs and removes the DKMS driver of a board. These run its real
# tasks on a temporary root, with a local repository as the driver.

function setup() {
    load "$HOME/shell-testing/test_helper/bats-support/load"
    load "$HOME/shell-testing/test_helper/bats-assert/load"

    if ! command -v ansible-playbook >/dev/null 2>&1; then
        skip "ansible-playbook is not available"
    fi

    ROLE="$(cd "$BATS_TEST_DIRNAME/../../ansible/roles/ovos_dkms" && pwd)"
    DIR="$(mktemp -d)"
    SRC="$DIR/driver-repo"
    mkdir -p "$DIR/bin" "$DIR/src" "$DIR/dkms" "$SRC/driver"

    local kernel
    for kernel in 6.6.74+rpt-rpi-v8 6.12.47+rpt-rpi-v8 6.18.65+rpt-rpi-v8 6.18.65+rpt-rpi-2712 \
        6.1.0-rpi6-rpi-v8 6.1.0-rpi7-rpi-v8 6.1.0-rpi8-rpi-v8; do
        mkdir -p "$DIR/modules/$kernel/build"
        touch "$DIR/modules/$kernel/build/Makefile"
    done
    # A kernel without headers.
    mkdir -p "$DIR/modules/6.18.70+rpt-rpi-v8"

    # make fails for the kernel in $DIR/broken. The scripts leave what the real ones do.
    printf '%s\n' 'KDIR ?= none' 'modules:' \
        "	echo \"make \$(notdir \$(patsubst %/build,%,\$(KDIR)))\" >>$DIR/calls" \
        "	! grep -qxF \"\$(notdir \$(patsubst %/build,%,\$(KDIR)))\" $DIR/broken" \
        'clean:' 'dtbos:' "	echo dtbos >>$DIR/calls" '.PHONY: modules clean dtbos' >"$SRC/driver/Makefile"
    printf '%s\n' 'set -eu' "echo install.sh >>$DIR/calls" "mkdir -p $DIR/dkms/board $DIR/src/board-1.0" >"$SRC/install.sh"
    printf '%s\n' 'set -eu' "echo uninstall.sh >>$DIR/calls" "rm -r $DIR/dkms/board $DIR/src/board-1.0" >"$SRC/uninstall.sh"
    git -C "$SRC" init -q
    git -C "$SRC" add .
    git -C "$SRC" -c user.name=t -c user.email=t@example.com commit -q -m x
    touch "$DIR/broken"
}

function teardown() {
    rm -rf "$DIR"
}

# $1: the task file of the role
function run_tasks() {
    printf '%s\n' '#!/bin/sh' "echo \"dkms \$*\" >>$DIR/calls" "echo '${DKMS_SAYS:-}'" "exit ${DKMS_STATUS:-0}" >"$DIR/bin/dkms"
    chmod +x "$DIR/bin/dkms"
    : >"$DIR/calls"
    cat >"$DIR/play.yml" <<YAML
- hosts: localhost
  gather_facts: false
  vars:
    ansible_facts: { kernel: '${RUNNING:-6.12.47+rpt-rpi-v8}' }
  tasks:
    - ansible.builtin.include_role: { name: ovos_dkms, tasks_from: $1 }
      vars:
        ovos_dkms_board: Test
        ovos_dkms_repo_url: $SRC
        ovos_dkms_version: $(git -C "$SRC" rev-parse HEAD)
        ovos_dkms_src_path: $DIR/clone
        ovos_dkms_module: board/1.0
        ovos_dkms_overlays_target: dtbos
        ovos_dkms_install_cmd: install.sh
        ovos_dkms_uninstall_cmd: uninstall.sh
        ovos_dkms_package_marker_path: $DIR/packages.json
        ovos_dkms_modules_dir: $DIR/modules
        ovos_dkms_tree_dir: $DIR/dkms
        ovos_dkms_source_dir: $DIR/src
  handlers:
    - name: Set Reboot
      ansible.builtin.debug: { msg: reboot requested }
YAML
    ANSIBLE_ROLES_PATH="$(dirname "$ROLE")" PATH="$DIR/bin:$PATH" \
        run ansible-playbook -i localhost, -c local "$DIR/play.yml"
}

@test "dkms driver: the running kernel and a newer one of its flavour get the driver" {
    run_tasks driver.yml
    assert_success
    assert_output --partial "Kernel 6.18.70+rpt-rpi-v8 has no headers, so it gets no Test driver"
    assert_output --partial "reboot requested"
    run cat "$DIR/calls"
    assert_output "$(printf '%s\n' 'make 6.12.47+rpt-rpi-v8' 'make 6.18.65+rpt-rpi-v8' dtbos install.sh \
        'dkms install board/1.0 -k 6.12.47+rpt-rpi-v8' 'dkms install board/1.0 -k 6.18.65+rpt-rpi-v8')"
}

@test "dkms driver: a driver that does not build for the next kernel is not installed" {
    echo 6.18.65+rpt-rpi-v8 >"$DIR/broken"
    run_tasks driver.yml
    assert_failure
    run grep install "$DIR/calls"
    assert_failure
}

@test "dkms driver: a second run changes nothing, and a lost DKMS module is installed again" {
    run_tasks driver.yml
    assert_success
    DKMS_SAYS='Module board/1.0 already installed on this kernel' run_tasks driver.yml
    assert_success
    assert_output --partial "changed=0 "
    run grep -c install.sh "$DIR/calls"
    assert_output 0

    rmdir "$DIR/dkms/board"
    run_tasks driver.yml
    assert_success
    run grep -c install.sh "$DIR/calls"
    assert_output 1
}

@test "dkms driver: an install that stopped midway is done again" {
    mkdir -p "$DIR/dkms/board" "$DIR/src/board-1.0"
    run_tasks driver.yml
    assert_success
    run grep -c install.sh "$DIR/calls"
    assert_output 1
}

@test "dkms driver: the headers package follows the flavour of the kernel" {
    local kernel flavour
    while read -r kernel flavour; do
        cat >"$DIR/packages.yml" <<YAML
- hosts: localhost
  gather_facts: false
  vars: { ansible_facts: { kernel: '$kernel' } }
  vars_files: [$ROLE/defaults/main.yml]
  tasks:
    - ansible.builtin.copy: { content: "{{ ovos_dkms_packages | join(' ') }}", dest: $DIR/packages }
YAML
        run ansible-playbook -i localhost, -c local "$DIR/packages.yml"
        assert_success
        run cat "$DIR/packages"
        assert_output "linux-headers-$flavour linux-headers-$kernel dkms device-tree-compiler"
    done <<'KERNELS'
6.12.47+rpt-rpi-v8 rpi-v8
6.12.47+rpt-rpi-2712 rpi-2712
6.1.0-rpi7-rpi-v8 rpi-v8
KERNELS
}

@test "dkms driver: the uninstall runs the script of the driver, also without the clone" {
    run_tasks driver.yml
    assert_success
    rm -rf "$DIR/clone"
    run_tasks uninstall.yml
    assert_success
    assert_output --partial "reboot requested"
    run cat "$DIR/calls"
    assert_output uninstall.sh
    assert [ ! -e "$DIR/dkms/board" ]
}

@test "dkms driver: an uninstall without a driver runs nothing" {
    run_tasks uninstall.yml
    assert_success
    assert_output --partial "changed=0 "
    assert [ ! -e "$DIR/clone" ]
    run cat "$DIR/calls"
    assert_output ""
}

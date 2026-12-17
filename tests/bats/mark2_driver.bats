#!/usr/bin/env bats
#
# The SJ201 kernel driver replaces VocalFusionDriver and sj201.service. These run the real
# tasks and defaults of the role on a temporary root: two drivers for the board make the
# audio fail, and an overlay removed by mistake stops the fan or the ring.

function setup() {
    load "$HOME/shell-testing/test_helper/bats-support/load"
    load "$HOME/shell-testing/test_helper/bats-assert/load"

    if ! command -v ansible-playbook >/dev/null 2>&1; then
        skip "ansible-playbook is not available"
    fi

    ROLES="$(cd "$BATS_TEST_DIRNAME/../../ansible/roles" && pwd)"
    ROLE="$ROLES/ovos_hardware_mark2"
    DIR="$(mktemp -d)"
    mkdir -p "$DIR/boot/overlays" "$DIR/units" "$DIR/modules/6.1/updates/dkms" "$DIR/home" "$DIR/opt"

    # The tasks stop and reload systemd units. Without these, a run on a desktop asks the
    # system manager of the host, and each refused password prompt counts to a locked account.
    mkdir -p "$DIR/bin"
    printf '%s\n' '#!/bin/sh' "echo \"systemctl \$*\" >>$DIR/systemctl-calls" 'exit 1' >"$DIR/bin/systemctl"
    printf '%s\n' '#!/bin/sh' 'echo "no sudo in tests" >&2' 'exit 1' >"$DIR/bin/sudo"
    chmod +x "$DIR/bin/systemctl" "$DIR/bin/sudo"
    export PATH="$DIR/bin:$PATH"
    unset DBUS_SESSION_BUS_ADDRESS
}

function teardown() {
    rm -rf "$DIR"
}

# $1: JSON list of the detected I2C devices, $2: cleaning (true/false), $3: tasks
function run_play() {
    cat >"$DIR/vars.yml" <<YAML
ovos_installer_i2c_devices: $1
ovos_installer_cleaning: $2
ovos_installer_raspberrypi: Raspberry Pi 4 Model B Rev 1.5
ovos_installer_raspberry_pi_4_regex: Raspberry Pi 4
ovos_virtualenv_needs_fann2: false
ovos_installer_feature_gui: false
ovos_installer_locale: en-us
ovos_installer_user: nobody
ovos_installer_uid: 65534
ovos_installer_user_home: $DIR/home
ovos_installer_systemd_system_path: $DIR/units
ovos_hardware_mark2_working_dir: $DIR/opt
ovos_hardware_mark2_modules_dir: $DIR/modules
ovos_hardware_mark2_vocalfusion_paths: ["$DIR/opt/xvf3510-flash", "$DIR/opt/init_tas5806"]
YAML
    # A role default can be overridden by the caller, as the boot directory is here.
    [ "${DETECT_BOOT:-false}" = true ] ||
        grep -q '^ovos_hardware_mark2_boot_directory:' "$DIR/extra.yml" 2>/dev/null ||
        printf 'ovos_hardware_mark2_boot_directory: %s/boot\n' "$DIR" >>"$DIR/extra.yml"
    {
        printf '%s\n' "- hosts: localhost" "  gather_facts: false" \
            "  vars_files: [$ROLES/ovos_installer/defaults/main.yml, $ROLES/ovos_virtualenv/defaults/main.yml, $ROLE/defaults/main.yml]" "  tasks:"
        printf '%s\n' "$3"
        printf '%s\n' "  handlers:"
        local handler
        for handler in "Set Reboot" "Run Depmod" "Reload Systemd" "Reload Systemd User"; do
            printf '%s\n' "    - name: $handler" "      ansible.builtin.debug: { msg: x }"
        done
    } >"$DIR/play.yml"
    run ansible-playbook -i localhost, -c local -e "@$DIR/vars.yml" -e "@$DIR/extra.yml" "$DIR/play.yml"
}

function old_install() {
    printf '%s\n' 'arm_64bit=1' '[all]' 'dtoverlay=sj201' 'dtoverlay=sj201-buttons-overlay' \
        'dtoverlay=sj201-rev10-pwm-fan-overlay' 'enable_uart=1' 'dtoverlay=vc4-fkms-v3d' \
        'dtoverlay=sj201-custom' >"$DIR/boot/config.txt"
    printf 'dtoverlay=%s\n' "$@" >>"$DIR/boot/config.txt"
    local overlay
    for overlay in sj201 sj201-buttons-overlay sj201-rev10-pwm-fan-overlay "$@"; do
        touch "$DIR/boot/overlays/$overlay.dtbo"
    done
    touch "$DIR/units/sj201.service" "$DIR/opt/xvf3510-flash" "$DIR/opt/init_tas5806" \
        "$DIR/modules/6.1/vocalfusion-soundcard.ko" "$DIR/modules/6.1/updates/dkms/snd-soc-sj201.ko"
}

REMOVE() { printf '    - ansible.builtin.import_tasks: %s/tasks/old-drivers-remove.yml' "$ROLE"; }

@test "mark2 driver: a retail Mark II loses VocalFusion and keeps its fan and the new driver" {
    old_install sj201-leds sj201-rev10
    run_play '["tas5806"]' false "$(REMOVE)"
    assert_success

    run cat "$DIR/boot/config.txt"
    assert_output "$(printf '%s\n' 'arm_64bit=1' '[all]' 'dtoverlay=sj201-rev10-pwm-fan-overlay' \
        'enable_uart=1' 'dtoverlay=vc4-fkms-v3d' 'dtoverlay=sj201-custom' 'dtoverlay=sj201-leds' 'dtoverlay=sj201-rev10')"
    run env LC_ALL=C ls "$DIR/boot/overlays"
    assert_output "$(printf '%s\n' sj201-leds.dtbo sj201-rev10-pwm-fan-overlay.dtbo sj201-rev10.dtbo)"

    # The stub took the call, and not the systemctl of the host.
    run cat "$DIR/systemctl-calls"
    assert_output "systemctl daemon-reload"
    assert [ ! -e "$DIR/units/sj201.service" ]
    assert [ ! -e "$DIR/opt/xvf3510-flash" ]
    assert [ ! -e "$DIR/modules/6.1/vocalfusion-soundcard.ko" ]
    assert [ -e "$DIR/modules/6.1/updates/dkms/snd-soc-sj201.ko" ]

    run_play '["tas5806"]' false "$(REMOVE)"
    assert_success
    assert_output --partial "changed=0"
}

@test "mark2 driver: the DevKit keeps only the rev 6 overlay" {
    old_install sj201-leds sj201-rev10 sj201-rev6
    run_play '["attiny1614", "tas5806"]' false "$(REMOVE)"
    assert_success

    run grep '^dtoverlay=sj201' "$DIR/boot/config.txt"
    assert_output "$(printf '%s\n' dtoverlay=sj201-custom dtoverlay=sj201-rev6)"
    run env LC_ALL=C ls "$DIR/boot/overlays"
    assert_output sj201-rev6.dtbo
}

@test "mark2 driver: the uninstall removes the overlays of both stacks and both boards" {
    old_install sj201-leds sj201-rev10 sj201-rev6
    run_play '["tas5806"]' true "$(REMOVE)"
    assert_success

    run grep '^dtoverlay=sj201' "$DIR/boot/config.txt"
    assert_output dtoverlay=sj201-custom
    run env LC_ALL=C ls "$DIR/boot/overlays"
    assert_output ""
}

@test "mark2 driver: nothing of the LED-only driver is left, on an update or an uninstall" {
    local cleaning target
    for cleaning in false true; do
        old_install sj201-leds
        mkdir -p "$DIR/opt/leds-sj201-dkms/driver"
        touch "$DIR/units/sj201-leds-boot.service" "$DIR/units/sj201-leds-shutdown.service" \
            "$DIR/units/sj201-leds-stage@.service"
        for target in sysinit local-fs basic network-online multi-user shutdown reboot halt poweroff; do
            mkdir -p "$DIR/units/$target.target.wants"
        done
        ln -sf ../sj201-leds-boot.service "$DIR/units/sysinit.target.wants/"
        for target in shutdown reboot halt poweroff; do
            ln -sf ../sj201-leds-shutdown.service "$DIR/units/$target.target.wants/"
        done
        for target in local-fs sysinit basic network-online multi-user; do
            ln -sf ../sj201-leds-stage@.service "$DIR/units/$target.target.wants/sj201-leds-stage@$target.service"
        done

        run_play '["tas5806"]' "$cleaning" "$(REMOVE)"
        assert_success
        run find "$DIR/units" "$DIR/opt" -name '*sj201*'
        assert_output ""
    done
}

@test "mark2 driver: setup.sh --uninstall runs the uninstall of the role, after it finds the boot directory" {
    # The playbook up to the next role, whose tasks need collections.
    sed '/^    - role: ovos_installer$/,$d' "$ROLES/../site.yml" >"$DIR/site.yml"
    run bash -c "ANSIBLE_ROLES_PATH='$ROLES' ansible-playbook -i localhost, '$DIR/site.yml' --tags uninstall --list-tasks 2>/dev/null \
        | grep -o -E 'ovos_hardware_mark2 : (Set boot directory fact|Remove the SJ201 driver from DKMS|Remove Mark 2 runtime artifacts)'"
    assert_output "$(printf 'ovos_hardware_mark2 : %s\n' 'Set boot directory fact' \
        'Remove the SJ201 driver from DKMS' 'Remove Mark 2 runtime artifacts')"
}

@test "mark2 driver: an uninstall on its own edits /boot/firmware, not /boot" {
    old_install sj201-leds sj201-rev10
    mv "$DIR/boot" "$DIR/firmware"
    mkdir -p "$DIR/boot/overlays"
    mv "$DIR/firmware" "$DIR/boot/firmware"
    printf '%s\n' "ovos_installer_boot_default_path: $DIR/boot" \
        "ovos_installer_boot_firmware_path: $DIR/boot/firmware" >"$DIR/extra.yml"
    DETECT_BOOT=true run_play '["tas5806"]' true "    - ansible.builtin.import_tasks: $ROLE/tasks/boot.yml
$(REMOVE)"
    assert_success
    run grep '^dtoverlay=sj201' "$DIR/boot/firmware/config.txt"
    assert_output dtoverlay=sj201-custom
    run ls "$DIR/boot/firmware/overlays"
    assert_output ""
    assert [ ! -e "$DIR/boot/config.txt" ]
}

@test "mark2 driver: the uninstall knows every boot stage link of the driver" {
    run_play '["tas5806"]' true "    - ansible.builtin.copy:
        content: \"{{ ovos_hardware_mark2_driver_stage_link_paths | join(' ') }}\"
        dest: $DIR/links"
    assert_success
    run cat "$DIR/links"
    local target expected=""
    for target in local-fs sysinit basic network-online multi-user; do
        expected+="$DIR/units/$target.target.wants/sj201-stage@$target.service "
    done
    assert_output "${expected% }"
}

@test "mark2 driver: both boards and the satellite get the LED plugin, and no DevKit fan plugin" {
    local template devices
    for template in core satellite; do
        for devices in '["tas5806"]' '["attiny1614", "tas5806"]' '[]'; do
            run_play "$devices" false "    - ansible.builtin.template:
        src: $ROLES/ovos_virtualenv/templates/virtualenv/$template-requirements.txt.j2
        dest: $DIR/requirements.txt
      vars:
        ansible_facts: { system: Linux, distribution: Debian, distribution_major_version: '13', architecture: aarch64 }"
            assert_success
            run grep -c -x -F "ovos-phal-plugin-sj201-leds>=0.3.0a1" "$DIR/requirements.txt"
            if [ "$devices" = '[]' ]; then assert_output 0; else assert_output 1; fi
            run grep -E "mk2dev|fan-control|git\+https" "$DIR/requirements.txt"
            assert_failure
        done
    done
}

@test "mark2 driver: a system that boots from /boot is refused before anything changes" {
    touch "$DIR/boot/config.txt"
    run_play '["tas5806"]' false "    - ansible.builtin.import_tasks: $ROLE/tasks/sanity.yml"
    assert_failure
    assert_output --partial "The SJ201 driver writes its overlays to /boot/firmware"
    run bash -c "grep -n 'import_tasks' '$ROLE/tasks/install.yml' | grep -o '[a-z-]*\.yml' | head -2 | xargs"
    assert_output "prepare.yml sanity.yml"
}

# Runs the real driver.yml on an old install. The driver is a local repository whose make
# fails for the kernel in $DIR/broken, and whose install.sh writes what the real one does.
# Files belong to the user of the test and not to root.
function run_driver() {
    local src="$DIR/driver-repo" kernel
    mkdir -p "$src/driver"
    for kernel in ${KERNELS:-6.6.74+rpt-rpi-v8 6.12.47+rpt-rpi-v8 6.18.65+rpt-rpi-v8 6.18.65+rpt-rpi-2712}; do
        mkdir -p "$DIR/modules/$kernel/build"
        touch "$DIR/modules/$kernel/build/Makefile"
    done
    mkdir -p "$DIR/modules/6.18.70+rpt-rpi-v8"
    if [ ! -d "$src/.git" ]; then
        printf '%s\n' 'KDIR ?= none' 'modules:' \
            "	echo \"make \$(notdir \$(patsubst %/build,%,\$(KDIR)))\" >>$DIR/calls" \
            "	! grep -qxF \"\$(notdir \$(patsubst %/build,%,\$(KDIR)))\" $DIR/broken" \
            'clean:' '%.dtbo:' '	touch $@' '.PHONY: modules clean' >"$src/driver/Makefile"
        printf '%s\n' 'set -eu' "echo \"install.sh \$1\" >>$DIR/calls" "mkdir -p $DIR/dkms $DIR/src" \
            "printf 'dtoverlay=%s\\n' sj201-leds sj201-rev10 >>$DIR/boot/config.txt" >"$src/driver/install.sh"
        git -C "$src" init -q
        git -C "$src" add .
        git -C "$src" -c user.name=t -c user.email=t@example.com commit -q -m x
    fi
    printf '%s\n' '#!/bin/sh' "echo \"dkms \$*\" >>$DIR/calls" "echo '${DKMS_SAYS:-}'" "exit ${DKMS_STATUS:-0}" >"$DIR/bin/dkms"
    chmod +x "$DIR/bin/dkms"
    touch "$DIR/broken" "$DIR/blob"
    : >"$DIR/calls"
    # Of an empty file.
    local sum=sha256:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855
    cat >"$DIR/extra.yml" <<YAML
ovos_hardware_mark2_driver_repo_url: $src
ovos_hardware_mark2_driver_version: $(git -C "$src" rev-parse HEAD)
ovos_hardware_mark2_driver_dkms_tree: $DIR/dkms
ovos_hardware_mark2_driver_dkms_src_path: $DIR/src
ovos_hardware_mark2_firmware_dir: $DIR/firmware
ovos_hardware_mark2_firmware_url: file://$DIR/blob
ovos_hardware_mark2_firmware_checksum: $sum
ovos_hardware_mark2_fan_overlay_url: file://$DIR/blob
ovos_hardware_mark2_fan_overlay_checksum: $sum
YAML
    mkdir -p "$DIR/tasks"
    cp "$ROLE"/tasks/*.yml "$DIR/tasks/"
    # The last task needs root.
    sed -E -e '/^ *(owner|group): root$/d' -e '/^- name: Add the OVOS user to the gpio group/,$d' \
        "$ROLE/tasks/driver.yml" >"$DIR/tasks/driver.yml"
    run_play "$1" false "    - ansible.builtin.import_tasks: $DIR/tasks/driver.yml
      vars: { ansible_facts: { kernel: '${RUNNING:-6.12.47+rpt-rpi-v8}' } }"
}

@test "mark2 driver: a newer kernel gets the driver, an older one and another flavour do not" {
    old_install
    run_driver '["tas5806"]'
    assert_success
    assert_output --partial "Kernel 6.18.70+rpt-rpi-v8 has no headers"
    run cat "$DIR/calls"
    assert_output "$(printf '%s\n' 'make 6.12.47+rpt-rpi-v8' 'make 6.18.65+rpt-rpi-v8' 'install.sh rev10' \
        'dkms install leds-sj201/1.0 -k 6.12.47+rpt-rpi-v8' 'dkms install leds-sj201/1.0 -k 6.18.65+rpt-rpi-v8')"
    run grep -E '^dtoverlay=sj201(-buttons-overlay)?$' "$DIR/boot/config.txt"
    assert_failure
}

@test "mark2 driver: a newer kernel with another ABI number in its name gets the driver" {
    old_install
    RUNNING=6.1.0-rpi7-rpi-v8 \
        KERNELS="6.1.0-rpi6-rpi-v8 6.1.0-rpi7-rpi-v8 6.1.0-rpi8-rpi-v8 6.1.0-rpi8-rpi-2712" run_driver '["tas5806"]'
    assert_success
    run grep -E '^(make|dkms)' "$DIR/calls"
    assert_output "$(printf '%s\n' 'make 6.1.0-rpi7-rpi-v8' 'make 6.1.0-rpi8-rpi-v8' \
        'dkms install leds-sj201/1.0 -k 6.1.0-rpi7-rpi-v8' 'dkms install leds-sj201/1.0 -k 6.1.0-rpi8-rpi-v8')"
}

@test "mark2 driver: a driver that does not build for the next kernel changes nothing" {
    local kernel before
    for kernel in 6.12.47+rpt-rpi-v8 6.18.65+rpt-rpi-v8; do
        old_install
        echo "$kernel" >"$DIR/broken"
        before="$(grep '^dtoverlay=' "$DIR/boot/config.txt")"
        run_driver '["tas5806"]'
        assert_failure
        run grep install "$DIR/calls"
        assert_failure
        run grep '^dtoverlay=' "$DIR/boot/config.txt"
        assert_output "$before"
        assert [ -e "$DIR/units/sj201.service" ]
        assert [ -e "$DIR/modules/6.1/vocalfusion-soundcard.ko" ]
    done
}

@test "mark2 driver: no two drivers are left when the modules for a newer kernel do not install" {
    old_install
    DKMS_STATUS=1 run_driver '["tas5806"]'
    assert_failure
    run grep -E '^dtoverlay=sj201(-buttons-overlay)?$' "$DIR/boot/config.txt"
    assert_failure
    assert [ ! -e "$DIR/units/sj201.service" ]
}

@test "mark2 driver: a module that DKMS built but did not install is installed by the next run" {
    old_install
    run_driver '["tas5806"]'
    assert_success
    # What DKMS leaves when the copy into /lib/modules fails.
    mkdir -p "$DIR/dkms/1.0/6.18.65+rpt-rpi-v8"
    run_driver '["tas5806"]'
    assert_success
    assert_output --partial "changed=1 "
    run cat "$DIR/calls"
    assert_output "$(printf 'dkms install leds-sj201/1.0 -k %s\n' 6.12.47+rpt-rpi-v8 6.18.65+rpt-rpi-v8)"

    DKMS_SAYS='Module leds-sj201/1.0 already installed on this kernel' run_driver '["tas5806"]'
    assert_success
    assert_output --partial "changed=0 "
}

@test "mark2 driver: an installed driver is left alone, and installed again without its DKMS module" {
    old_install
    run_driver '["tas5806"]'
    assert_success
    run_driver '["tas5806"]'
    run grep -c install.sh "$DIR/calls"
    assert_output 0
    rmdir "$DIR/dkms"
    run_driver '["tas5806"]'
    run grep -c install.sh "$DIR/calls"
    assert_output 1
}

@test "mark2 driver: only rev 10 turns the on-board audio off" {
    old_install
    run_driver '["attiny1614", "tas5806"]'
    assert_success
    run grep '^dtparam=audio' "$DIR/boot/config.txt"
    assert_failure
    echo dtparam=audio=on >>"$DIR/boot/config.txt"
    run_driver '["tas5806"]'
    assert_success
    run grep '^dtparam=audio' "$DIR/boot/config.txt"
    assert_output dtparam=audio=off
}

@test "mark2 driver: the headers of the running kernel are installed" {
    run_play '["tas5806"]' false "    - ansible.builtin.copy:
        content: \"{{ ovos_hardware_mark2_kernel_headers_packages | join(' ') }}\"
        dest: $DIR/packages
      vars: { ansible_facts: { kernel: 6.12.47+rpt-rpi-v8, distribution: Debian, distribution_major_version: '13' } }"
    assert_success
    run cat "$DIR/packages"
    assert_output "linux-headers-rpi-v8 linux-headers-6.12.47+rpt-rpi-v8 dkms device-tree-compiler"
}

@test "mark2 driver: the uninstall runs dkms before it can remove the dkms package" {
    local dkms packages
    dkms="$(grep -n 'cmd: dkms remove' "$ROLE/tasks/uninstall.yml" | cut -d: -f1)"
    packages="$(grep -n 'Remove tracked kernel headers package' "$ROLE/tasks/uninstall.yml" | head -1 | cut -d: -f1)"
    assert [ "$dkms" -lt "$packages" ]
}

@test "mark2 driver: the uninstall stops when dkms cannot remove the driver" {
    printf '%s\n' '#!/bin/sh' "echo \"dkms \$*\" >>$DIR/calls" 'exit 1' >"$DIR/bin/dkms"
    chmod +x "$DIR/bin/dkms"
    printf 'ovos_hardware_mark2_driver_dkms_tree: %s/dkms\n' "$DIR" >"$DIR/extra.yml"
    # The first task of the uninstall, then one that stands for the removals after it.
    awk '/^- name: Load tracked kernel headers package ownership/ { exit } { print }' \
        "$ROLE/tasks/uninstall.yml" >"$DIR/dkms-remove.yml"
    local tasks="    - ansible.builtin.import_tasks: $DIR/dkms-remove.yml
    - ansible.builtin.file: { path: $DIR/cleaned, state: touch }"

    mkdir "$DIR/dkms"
    run_play '["tas5806"]' true "$tasks"
    assert_failure
    assert [ -e "$DIR/calls" ]
    assert [ ! -e "$DIR/cleaned" ]

    # Without a DKMS tree there is nothing to remove, and dkms is not called.
    rmdir "$DIR/dkms"
    rm "$DIR/calls"
    run_play '["tas5806"]' true "$tasks"
    assert_success
    assert [ ! -e "$DIR/calls" ]
    assert [ -e "$DIR/cleaned" ]
}

@test "mark2 driver: the driver is pinned and the downloads have checksums" {
    run grep -E "^ovos_hardware_mark2_driver_version: [0-9a-f]{40}$" "$ROLE/defaults/main.yml"
    assert_success
    run grep -c -E "^ovos_hardware_mark2_(firmware|fan_overlay)_checksum: sha256:[0-9a-f]{64}$" "$ROLE/defaults/main.yml"
    assert_output 2
    run grep -c "checksum: " "$ROLE/tasks/driver.yml"
    assert_output "$(grep -c 'ansible.builtin.get_url' "$ROLE/tasks/driver.yml")"
}

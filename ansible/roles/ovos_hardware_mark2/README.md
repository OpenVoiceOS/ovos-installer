# ovos_hardware_mark2

Sets up a Mark II (SJ201 rev 10) or a DevKit (SJ201 rev 6) on a Raspberry Pi 4.

## SJ201 driver

The role installs the kernel driver of the SJ201 from
[mycroft-sj201-dkms](https://github.com/OpenVoiceOS/mycroft-sj201-dkms), at a pinned commit.
DKMS builds the modules again for each kernel update. The kernel drives the whole board, so no
service has to run at boot:

| Part | Mark II (rev 10) | DevKit (rev 6) |
| :--- | :--- | :--- |
| Microphones (XVF3510) and amplifier (TAS5806) | `sj201-rev10` overlay | `sj201-rev6` overlay |
| Buttons and mute switch | `sj201-rev10` overlay | `sj201-rev6` overlay |
| LED ring | `sj201-leds` overlay | `sj201-rev6` overlay |
| Fan | `sj201-rev10-pwm-fan-overlay` from VocalFusionDriver | `sj201-rev6` overlay |

The role does these steps:

- It installs the headers of the running kernel. A kernel that is no longer in the package archive
  stops the role: update the system and reboot first.
- It downloads the XVF3510 firmware to `/lib/firmware/sj201`.
- It builds the modules and the overlays. Then it runs the `install.sh` of the driver, which also
  installs the udev rule and the units that show the boot stages on the ring. A driver that does
  not build leaves the old one in place.
- It does the same for a newer kernel that waits for the reboot, if its headers are installed. It
  names each newer kernel that gets no driver: run the installer again after a boot into it.
- On rev 10 it sets `dtparam=audio=off` in `config.txt`, and the uninstall sets back what was there.
- It adds the OVOS user to the `gpio` group, which can write to the LED files.
- It removes VocalFusionDriver, `sj201.service` and the LED-only version of the driver after the
  new driver is installed.

`ovos-phal-plugin-sj201-leds` shows the state of OVOS on the ring. The driver needs a system
that boots from `/boot/firmware`. A reboot loads it.

## Boot splash

With the GUI on, the role installs a Plymouth splash. The OVOS wave logo pulses on black from
the initramfs until `ovos-shell` starts. The screen shows no kernel text, no systemd text and
no login prompt. At reboot and power-off, the splash shows again.

The role does these steps:

- It installs `plymouth` and the `ovos` theme (`files/plymouth/ovos`), makes it the default
  theme, and rebuilds the initramfs.
- It sets `console=tty3` and adds `quiet splash loglevel=3 logo.nologo
  vt.global_cursor_default=0 plymouth.ignore-serial-consoles` in `cmdline.txt`. It adds
  `disable_splash=1` to `config.txt`.
- It disables `getty@tty1.service`. SSH and the serial console still work.
- It adds drop-ins that keep the splash until `ovos-shell` runs (120 s at most) and that start
  the shutdown splash after `ovos-shell` frees the display.

Set `ovos_hardware_mark2_splash_enabled: false` to turn the splash off. A re-run then reverts
these changes, and so does the uninstall. A reboot applies them.

The logo comes from `icons/ovos-wave.svg` in `ovos-shell`.

## License

Apache 2

## Author Information

Gaëtan Trellu - @goldyfruit

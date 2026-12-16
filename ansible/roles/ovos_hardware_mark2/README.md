# ovos_hardware_mark2

Setup the VocalFusionDriver kernel module for SJ201 Raspberry Pi HAT running on the Mark II device.

## LED ring

On a retail Mark II (SJ201 rev 10) on a Raspberry Pi 4, the role installs the kernel driver for the SJ201 LED ring from
[leds-sj201-dkms](https://github.com/OpenVoiceOS/leds-sj201-dkms). DKMS builds the module
again for each kernel update. The role also installs the device tree overlay, the
udev rule, the boot and shutdown pattern units, and turns the on-board audio off in
`config.txt`. It adds the OVOS user to the `gpio` group. The role skips the driver on a
Raspberry Pi 5 and on the DevKit (SJ201 rev 6, LEDs on I2C). A reboot loads the overlay. The `ovos-phal-plugin-sj201-leds` package
drives the ring from OVOS. The uninstall tasks remove all of these files.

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

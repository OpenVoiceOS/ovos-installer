# ovos_hardware_mark2

Setup the VocalFusionDriver kernel module for SJ201 Raspberry Pi HAT running on the Mark II device.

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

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

## License

Apache 2

## Author Information

Gaëtan Trellu - @goldyfruit

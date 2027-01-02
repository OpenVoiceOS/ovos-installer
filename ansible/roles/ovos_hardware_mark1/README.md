# ovos_hardware_mark1

Sets up the faceplate and the sound card of a Mycroft Mark 1.

| Channel | Setup |
| :--- | :--- |
| `alpha`, on a system that boots from `/boot/firmware` | The kernel driver |
| The others | The user space setup |

The driver needs `ovos-PHAL-plugin-mk1` 0.4.0a1 or later, which only the `alpha` channel installs.
A run of the installer on another channel changes the setup and removes the other one, because both
use the serial port of the faceplate. A reboot applies the change.

## Kernel driver

The role installs [mycroft-mark1-dkms](https://github.com/OpenVoiceOS/mycroft-mark1-dkms) at a
pinned commit, through the [`ovos_dkms`](../ovos_dkms/README.md) role. The driver runs the eyes, the
mouth, the knob and the sound card, and shows the boot stages on the face. The role does these steps:

- It sets `enable_uart=1` and `dtoverlay=miniuart-bt` in `config.txt`, and removes the serial console
  from `cmdline.txt`. The install script of the driver adds its overlay, turns the on-board audio off
  and removes `dtoverlay=proto-codec`.
- It adds the OVOS user to the groups `gpio` (the faceplate) and `input` (the button and the knob).
- It removes `mark1.service` and its script.

## User space setup

`mark1.service` resets the atmega328p with `avrdude`, writes to `/dev/ttyAMA0` and sets the mixer of
the `sndrpiproto` card. On a new system the serial port appears after a reboot, so the installer has
to run two times.

## Uninstall

The uninstall removes both setups and their overlays. `dtparam=audio=off`, `enable_uart=1` and the
removed serial console stay as they are.

## License

Apache 2

## Author Information

Gaëtan Trellu - @goldyfruit

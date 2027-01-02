# ovos_dkms

Installs and removes one of the OpenVoiceOS DKMS drivers on a Raspberry Pi. The role of a
board includes it and sets the variables that `defaults/main.yml` lists.

`install.yml` does these steps:

- It installs `dkms`, `device-tree-compiler` and the headers of the running kernel. A kernel that
  is no longer in the package archive stops the role: update the system and reboot first.
- It clones the driver at a pinned commit.
- It builds the modules for the running kernel, and for a newer kernel that waits for the reboot
  if its headers are installed. It names each newer kernel that gets no driver.
- It runs the install script of the driver. A driver that does not build changes nothing.

DKMS builds the modules again for each kernel update. A reboot loads the driver.

`uninstall.yml` runs the uninstall script of the driver, then removes the packages that the
install added.

`ovos_hardware_mark2` has its own copy of these steps, because its driver installs for two boards.

## License

Apache 2

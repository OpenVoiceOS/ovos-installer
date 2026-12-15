# Supported systems

Versions the installer has been tested against.
[Back to the README](../README.md).

`rolling` means a rolling-release distribution with no fixed version number.

| Distribution | Version |
| --- | --- |
| AlmaLinux | `>= 8` |
| Arch | `rolling` |
| CachyOS | `rolling` |
| CentOS | `>= 8` |
| Debian GNU/Linux | `>= 10` |
| elementary OS | `>= 7` |
| EndeavourOS | `rolling` |
| Fedora | `>= 37` |
| KDE Neon | `>= 20.04` |
| Linux Mint | `>= 21` |
| Manjaro | `rolling` |
| openSUSE Leap | `>= 15` |
| openSUSE Slowroll | `rolling` |
| openSUSE Tumbleweed | `rolling` |
| Pop!\_OS | `>= 22.04` |
| Raspberry Pi OS | `>= 11` |
| Raspbian | `10` |
| Rocky Linux | `>= 8` |
| Ubuntu | `>= 20.04` |
| WSL2 | `20.04` |
| Zorin OS | `>= 16` |

macOS is supported on Apple Silicon, macOS 15 or later, with
[some extra setup](macos.md). Homebrew has stopped building new packages for
Intel Macs and rarely builds them for macOS 14, so an install on either can stop
at the first formula that has no package for it.

A distribution not on this list may still work if it is close to one that is:
the roles declare which OS families they support in
`ansible/roles/*/meta/main.yml` (Debian/Ubuntu, EL, Fedora, Arch, SUSE).

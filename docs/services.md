# Managing OVOS

How to start, stop and check Open Voice OS after it is installed.
[Back to the README](../README.md).

## Linux

Installs using the `virtualenv` method (the default) get systemd units.

Most installs put them in **user scope**. Installs that enabled Raspberry Pi
tuning put them in **system scope** instead, because the tuning needs it. The
installer tells you which one you got on its last screen; if you no longer have
that, try the user-scope command first and use the system-scope one if it finds
nothing.

### User scope

```shell
systemctl --user list-units 'ovos*'
systemctl --user status ovos.service
systemctl --user start ovos.service
systemctl --user stop ovos.service
systemctl --user restart ovos.service
```

### System scope

```shell
sudo systemctl list-units 'ovos*'
sudo systemctl status ovos.service
sudo systemctl start ovos.service
sudo systemctl stop ovos.service
sudo systemctl restart ovos.service
```

`ovos.service` is the whole assistant. Individual pieces — `ovos-listener`,
`ovos-audio`, `ovos-core`, `ovos-gui` — can be controlled the same way when you
need to poke at one of them.

### The screen restarts itself now and then (Mark II, DevKit)

`ovos-shell`, the program that draws the screen, keeps memory it never gives
back. Weather pages are the worst: each one can cost it tens of megabytes. Its
code is no longer maintained, so this won't be fixed there
([#646](https://github.com/OpenVoiceOS/ovos-installer/issues/646)).

To keep it from filling the memory and slowing the voice down, a Mark II or a
DevKit with the screen on runs `ovos-gui-watchdog.service`. It restarts the
screen once `ovos-shell` holds more than 30% of the RAM (about 550 MB on a
Mark II). The screen goes blank for a few seconds and comes back on the
homescreen. Each restart is logged:

```shell
sudo journalctl -u ovos-gui-watchdog.service
```

To change the limit, run `sudo systemctl edit ovos-gui-watchdog.service` and
replace the command. The empty `ExecStart=` line clears the old one first:

```ini
[Service]
ExecStart=
ExecStart=/usr/local/bin/ovos-gui-watchdog 700 ovos-gui.service --user
```

The first argument is a whole number of megabytes, or a share of the RAM from
1% to 100% written with a doubled percent sign (`40%%`), because systemd reads
`%` as the start of a placeholder. The last argument is the scope the screen
runs in: `--user`, or `--system` on an install with Raspberry Pi tuning. The
watchdog refuses any other limit and stops, rather than restarting the screen
in a loop: `systemctl status` then says why.

### The hardware ready signal

A hardware driver for a voice device shows the boot progress on its LEDs or
screen, and ends with the stage `ready`. Each driver ships one unit for that
stage: `sj201-stage-ready.service`, `mark1-stage-ready.service`,
`aiy-stage-ready.service` or `respeaker-stage-ready.service`. Without OVOS, the
unit runs after `multi-user.target`.

For each of these units that is on the device, the installer adds the drop-in
`/etc/systemd/system/<unit>.d/ovos.conf`. The drop-in delays the stage until OVOS
is ready, for at most 120 s. The helper `/usr/local/sbin/ovos-wait-ready` decides:

- On a HiveMind satellite, `hivemind-satellite.service` is active.
- Otherwise, `ovos-core.service` is active and the skills service answers
  `mycroft.skills.is_ready` with status true. The helper asks as the OVOS user,
  so it reads that user's `mycroft.conf`.

The helper reads the layout from the unit files of the installer, and treats a
user manager that is not up yet as not ready. It uses `runuser` and
`systemctl --user`, so it works on Debian 11 and later.

The drop-in ignores a failure of the helper. When OVOS is missing or broken, the
stage `ready` follows after the 120 s at the latest. To remove the delay, delete
the drop-in and run `sudo systemctl daemon-reload`.

The installer writes a drop-in only for a driver unit that is on the device when
it runs. When the driver package comes later, run the installer again. An
uninstall removes the drop-ins, their empty directories and the helper.

## macOS

macOS uses `launchd`. The installer deploys an `ovos` wrapper command and
sources it from `~/.zshrc`, so open a new terminal after installing.

```shell
ovos list
ovos status ovos
ovos start ovos-audio
ovos stop ovos
ovos restart ovos-listener
```

`ovos` on its own is a meta target covering every installed OVOS service.

## Containers

Installs using the `containers` method run under Docker instead of systemd.
Manage them with the usual Docker commands by container name - `docker ps`
lists them. `~/ovos` holds the configuration and data the containers mount
(`config/`, `share/`, `tmp/`), not the compose files: those are cloned to
`/tmp/ovos-docker/compose`, or `/tmp/hivemind-docker/compose` for a satellite,
and a `docker compose` command needs `--project-directory` pointed there.

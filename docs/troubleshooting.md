# Troubleshooting

[Back to the README](../README.md).

## The assistant does not answer

Check the services are running — [Managing OVOS](services.md) has the commands
for your install. If they are running and it still does not hear you, the
microphone is the usual culprit. The calibration helper is a standalone script,
and the installer removes its own copy once it finishes, so fetch it:

```shell
curl -fsSL https://raw.githubusercontent.com/OpenVoiceOS/ovos-installer/main/scripts/audio-calibrate.sh -o audio-calibrate.sh \
  && bash audio-calibrate.sh
```

The `&&` matters: without it a failed or half-finished download leaves you
running whatever `audio-calibrate.sh` happened to be there already.

It records a few short samples — silence, speech, the wake word — measures the
levels, and recommends a capture volume and listener multiplier. Add `--apply`
to have it set the recommended volume for you.

Bluetooth headsets work, but the microphone needs the HFP/HSP profile. The
installer switches profiles automatically when a Bluetooth microphone is the
default input.

On macOS, an assistant that runs but never hears anything is usually the
microphone permission — see [macOS](macos.md).

## Getting around the installer screens

Every question screen has **Next** and **Back**. Move between them with the
arrow keys or **Tab**, and choose with **Enter**.

**Back** keeps working all the way to the first screen, so an answer you gave
several screens ago is still yours to change. Past the first screen you reach
the language selection, whose **Exit** button leaves the installer. Nothing is
installed until every screen has been answered, so leaving there changes
nothing on the machine.

**Ctrl-C does nothing** while a screen is open, and neither does ESC on many
systems. The installer draws its screens with `whiptail`, which puts the
terminal in raw mode, so the keys never reach it. Use the buttons.

## A screen looks cramped or cut off

The screens fit themselves to the terminal, down to 80x24. In a window too
small for a screen's text, the blank lines between paragraphs are dropped so
the text still fits. If even that is not enough, the text scrolls — and then
the keyboard focus starts in the text rather than on a button, so press **Tab**
to reach **Next** and **Back**.

Making the window taller is the easy fix. Around 30 rows is enough for every
screen to fit without any of this.

## The install failed

The installer writes `/var/log/ovos-installer.log` and the Ansible output to
`/var/log/ovos-ansible.log`. On failure it offers to upload the log and gives
you a URL to share.

Re-running with `DEBUG=true` produces considerably more detail:

```shell
sudo env DEBUG=true sh -c "$(curl -fsSL https://raw.githubusercontent.com/OpenVoiceOS/ovos-installer/main/installer.sh)"
```

If a download failed partway through, `REUSE_CACHED_ARTIFACTS=true` makes a
retry pick up cached artifacts instead of fetching everything again. Conversely,
setting it to `false` forces a clean-room run when you suspect a bad cache.

## Podman containers are created but never start

The error mentions one of these, usually for one or two containers while the
others start:

```text
crun: write to `/proc/sys/net/ipv4/ping_group_range` (are all the IDs mapped in the user namespace?): Invalid argument
crun: mount 'devpts' to 'dev/pts': Invalid argument
```

This is [a podman bug](https://github.com/podman-container-tools/podman/issues/29848):
containers created at the same time over its socket can get a broken user
mapping. It is fixed in podman 5.8.9 and 6.1.4 (`podman --version` tells you
which you have).

The installer creates its containers one at a time with podman, so it is not
affected, and running it again replaces containers that an earlier run created
and could not start. If you run `docker compose up` yourself on an older podman,
you can still hit it: update podman, or run the installer again.

## Homescreen clock stops updating

Check `df -h ~/.local/state/mycroft`. On tuned Linux installations this
state directory uses a 100 MiB tmpfs. If logs fill it, the scheduler cannot
save events and the homescreen clock can stop updating while the GUI remains
running.

Native installs whose state directory uses tmpfs default to 1,000,000 bytes
per log with one rotated backup. This includes tuned Raspberry Pi and Mark II
installations. Disk-backed native installs keep their logging defaults.
The `ovos_config_logs_max_bytes` and `ovos_config_logs_backup_count` Ansible
variables set these defaults; existing `logs` and `logging` configuration
values take precedence. Container installs continue logging to stdout.

Re-running the installer archives oversized active logs and rotated logs from
the live and persisted state directories into `~/.local/state/mycroft-persistent-log-backups/`
(on disk) before reclaiming their space. Before each boot restore, persisted logs (including small and newly rotated
logs) are archived outside the sync destination. Boot restores skip `*.log` and
`*.log.*`, keeping archived diagnostics on disk rather than filling tmpfs
again. Backups retain the newest 100 MB across at most 100 files; an individual
oversized log retains only its newest 100 MB. Nested log directories are covered
without following symlinks. Other state, including `schedule.json`, is restored
normally. If archival fails, the error is logged and state restoration still runs,
but sync stays disabled until archival and restore both complete successfully. After
space is recovered, restart OVOS and check that the clock advances.

## Reporting a problem

Open an issue at
[OpenVoiceOS/ovos-installer](https://github.com/OpenVoiceOS/ovos-installer/issues)
with your distribution and version, whether you chose `virtualenv` or
`containers`, and the log URL the installer gave you.

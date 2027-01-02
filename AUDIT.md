Last Edit: Claude (Opus 5.6) - 2027-01-02 - Motive: Install the Mark 1 kernel driver.

# Audit

## 2027-01-02 — Mark 1 kernel driver

- **Fixed:** the serial console stayed on the port of the Mark 1 faceplate. The expression in
  [`defaults/main.yml`](ansible/roles/ovos_hardware_mark1/defaults/main.yml) had its backslashes
  escaped twice and matched nothing.
- **Fixed:** `setup.sh --uninstall` left the Mark 1 setup behind, because `ovos_hardware_mark1` had
  no `uninstall` tag in [`site.yml`](ansible/site.yml) and no uninstall tasks.
- **Open:** the driver install was not run on a Mark 1 through the installer.
- **Open:** [`ovos_hardware_mark2`](ansible/roles/ovos_hardware_mark2/tasks/driver.yml) has its own
  copy of the steps in [`ovos_dkms`](ansible/roles/ovos_dkms/README.md).

## 2027-01-02 — Raspberry Pi packages are checked in CI

- **Fixed:** no job installed the Raspberry Pi packages, so two libraries `avrdude` needs were found
  by hand. [`raspberrypi_packages.yml`](.github/workflows/raspberrypi_packages.yml) installs them on
  Debian ARM and starts `avrdude`.
- **Fixed:** its first run found a third one, `libelf1`, missing from the list.
- **Open:** no job runs the Raspberry Pi tasks or touches hardware, and Raspberry Pi OS itself is not
  tested.

## 2027-01-02 — Fewer macOS jobs after a merge

- **Fixed:** a push to `main` asked GitHub for four macOS runners again, and a job that never gets
  one fails the run. A push now asks for two.
- **Open:** the minimal and server scenarios no longer run on `main` until the nightly run. A change
  that only breaks when two merged pull requests meet shows there later.

## 2027-01-02 — libgpiod for Mark 1 detection

- **Fixed:** the installer did not install `libgpiod`, which picks the `avrdude` build and is loaded
  by it. A Debian system without it skipped Mark 1 detection. Raspberry Pi OS Lite ships it.

## 2027-01-01 — Raspberry Pi packages have their own file

- **Fixed:** changing the Raspberry Pi package list edited `utils/common.sh`, which every platform
  loads, so CI ran the macOS jobs for a change a Mac never executes.
- **Limit:** `utils/common.sh` still loads the new file on macOS. A mistake that only breaks there
  would show on the push to `main`, not on the pull request.

## 2027-01-01 — A library missing for Mark 1 detection

- **Fixed:** `avrdude` needs `libftdi`, which the installer did not install. Raspberry Pi OS has it
  through `rpi-eeprom`; a system without it could not detect a Mark 1 on the first run.
- **Open, not tested:** on AlmaLinux and Rocky, `hidapi` is installed before EPEL is enabled, and
  the base repositories do not carry it. `libgpiod` is installed by this step on the Debian family
  only, the one Mark 1 is supported on.

## 2027-01-01 — Downloads without an integrity check

- **Fixed:** `avrdude` and its configuration were downloaded from `artifacts.smartgic.io` and used
  as root without any check. They come from the `avrdude-v8.1` release of this repository now and
  must match a SHA-256 pinned in [`constants.sh`](utils/constants.sh).
- **Fixed:** the ggwave step ran `uv` with `--trusted-host whl.smartgic.io`, which turns
  certificate checking off for that host. Its wheels (0.4.2) had not been selected since PyPI
  published 0.4.3 in March 2026, so the server is no longer used.
- **Open:** nothing independent can confirm how the `avrdude` binaries were built. A workflow that
  builds them from the upstream source would give them a traceable origin.

## 2026-12-31 — Size of the quality tests

- **Fixed:** one 6,000-line test file ran its 236 tests one after another in CI and made every pull
  request that added a test conflict with the others.

## 2026-12-31 — ansible-core patch releases

- **Fixed:** security and bug fixes of the pinned ansible-core series would not have been proposed.

## 2026-12-31 — Satellite sign-in

- **Fixed:** a wrong address, key or password was only noticed as a silent satellite.
- **Open:** the check does not tell a wrong key from a listener that is off, and it cannot see
  whether the satellite has been allowed to speak.

## 2026-12-31 — Wake word settings

- **Open:** `ovos-ww-plugin-precise-onnx` 0.1.0 does not pass `sensitivity` or `trigger_level` to its
  engine, so the values [`mycroft.conf.j2`](ansible/roles/ovos_config/templates/mycroft.conf.j2)
  writes have no effect; it always runs at 0.5 and 3.
- **Open:** the wake word models were measured with synthetic voices only.

## 2026-12-31 — Raspberry Pi conditions

- **Fixed:** installs on a Pi with Python 3.12 or newer would have stopped at a condition
  ansible-core 2.19+ refuses, and Mark II devices at the firmware step.
- **Open:** no CI job runs the Raspberry Pi tasks, so such a condition is only caught by
  [`conditionals.bats`](tests/bats/conditionals.bats) and review.

## 2026-12-31 — PHAL admin uninstall gate

- **Fixed:** no answer from `systemctl` counted as a stopped service, so the root service's files
  could be deleted while it ran ([`admin-stop.yml`](ansible/roles/ovos_services/tasks/admin-stop.yml)).

## 2026-12-31 — Combined pull requests

- **Fixed:** the PHAL admin unit still reloaded with `HUP`, which ends the service
  ([`ovos-phal-admin.service.j2`](ansible/roles/ovos_services/templates/virtualenv/ovos-phal-admin.service.j2)).

## 2026-12-31 — macOS queue

- **Open:** macOS 15 BATS, the alpha and macOS 15 uninstalls and three scenarios are only covered
  nightly, so a break there shows up after the merge.

## 2026-12-31 — Platform detection

- **Fixed:** macOS and Linux installs ran on every pull request.
- **Open:** the platform-only lists are kept by hand. A file that is not listed runs both, so a
  missing entry costs runners, not coverage. Skipping `tui/` holds while every install job runs from
  a scenario file.

## 2026-12-31 — ansible-core support

- **Fixed:** hosts on Python 3.12 and newer were given an ansible-core past its end of life.
- **Open:** Python 3.9 to 3.11 still get 2.15 or 2.17, as no maintained series runs on them.

## 2026-12-31 — Python 3.15

- **Fixed:** choosing 3.15 failed late, while the packages were resolved.
- **Open:** the check names a version, so it has to be raised once
  [`onnxruntime`](https://github.com/microsoft/onnxruntime/pull/33359) publishes a 3.15 build.

## 2026-12-31 — Ansible packaging

- **Fixed:** every install downloaded and unpacked the collections of the full `ansible`
  package without using them.
- **Open:** CI lint and syntax checks still install the latest `ansible` package
  ([`install_ansible_requirements.sh`](.github/scripts/install_ansible_requirements.sh)), so only
  the new test catches a collection missing from `requirements.yml` there.
- **Open:** four tests of [`containers_runtime.bats`](tests/bats/containers_runtime.bats) expect
  the output format of a newer ansible-core and fail when run with the shipped 2.17, although
  the role behaves as intended.

## 2026-12-31 — Playbook duration

- **Fixed:** an unanswered geo lookup added three minutes to an install; pipelining had no effect.
- **Open:** pipelining with `become` needs a sudo without `requiretty`. None of the supported
  distributions sets it by default; a host that does would fail at the first task.

## 2026-12-31 — Language screen

- **Fixed:** Danish and Polish translations could not be selected
  ([`language.sh`](tui/language.sh)).
- **Fixed:** the update screen had no text in Basque or Portuguese
  ([`update.sh`](tui/update.sh)).
- **Open:** the Basque, Portuguese and Polish update screens are machine translated
  (`translations/*/strings.json`).

## 2026-12-31 — Renovate

- **Open:** without the dashboard, an update blocked by a closed pull request (`community.docker` 5
  today) is no longer listed anywhere ([`renovate.json`](renovate.json)).

## 2026-12-31 — CI duration

- **Fixed:** test files wrote the same `/tmp` files and removed `utils/detect_sound.py`, so the
  suite could only run one file at a time.
- **Open:** [`mark2_driver.bats`](tests/bats/mark2_driver.bats) takes about 270 seconds by itself and
  now sets the floor of the BATS job. Splitting it would lower that.

## 2026-12-17 — README badges

- **Fixed:** the telemetry badges depended on a live fetch through shields.io and showed
  "inaccessible" when it failed
  ([`render_telemetry_charts.py`](scripts/render_telemetry_charts.py)).

## 2026-12-17 — Satellite identity

- **Fixed:** a fresh satellite install on alpha called `hivemind-client set-identity` without the
  `--shared` that hivemind-bus-client 1.3 requires
  ([`venv.yml`](ansible/roles/ovos_virtualenv/tasks/venv.yml),
  [`composer.yml`](ansible/roles/ovos_containers/tasks/composer.yml)).
- **Open:** the installer writes the identity file that every HiveMind application of the user
  shares. hivemind-bus-client 1.3 wants one identity per application (`--app`), which the voice
  satellite reads from hivemind-voice-sat 2.2.6a1.

## 2026-12-16 — SJ201 kernel driver

- **Fixed:** `setup.sh --uninstall` ran no uninstall task of `ovos_hardware_mark2`, because the role
  had no `uninstall` tag in [`site.yml`](ansible/site.yml).
- **Fixed:** the uninstall of the role edited `/boot/config.txt`, because only the install looked
  for `/boot/firmware`. Its list of overlay files was also wrong.
- **Fixed:** a newer kernel got no driver when the ABI number is part of the kernel flavour in its
  name (`6.1.0-rpi8-rpi-v8`), in [`driver.yml`](ansible/roles/ovos_hardware_mark2/tasks/driver.yml).
- **Fixed:** the uninstall ignored a failed `dkms remove` and deleted the driver source that another
  try needs, in [`uninstall.yml`](ansible/roles/ovos_hardware_mark2/tasks/uninstall.yml).
- **Open:** `ovos_hardware_mark1` and `ovos_stage_ready` have no `uninstall` tag either.
- **Open:** a run that fails after the driver install does not ask for the reboot on the next run.
- **Open:** a driver update needs a new commit in `ovos_hardware_mark2_driver_version`
  ([`defaults/main.yml`](ansible/roles/ovos_hardware_mark2/defaults/main.yml)).

## 2026-12-16 — Mark II boot splash

- **Open:** `plymouth-quit.service` waits up to 120 s for an `ovos-shell` process while
  plymouth still holds the display
  ([`splash.yml`](ansible/roles/ovos_hardware_mark2/tasks/splash.yml)); not run on a Mark II.
- **Fixed:** the uninstall restores the boot options and settings recorded before the splash
  was installed.

## 2026-12-16 — Older review comments

- **Fixed:** German prompt spacing, Polish "Tuning", two tests weaker than they read:
  [`code_quality.bats`](tests/bats/code_quality.bats),
  [`hardware_detection.bats`](tests/bats/hardware_detection.bats).

## 2026-12-16 — Parallel container creation on podman

- **Fixed:** the installer's own `docker compose up` creating containers in parallel on podman,
  see [`podman_serial_create.bats`](tests/bats/podman_serial_create.bats).
- **Open:** a `docker compose up` run by hand on podman before 5.8.9 or 6.1.4 can still hit it,
  and there is no CI job that installs with podman end to end.

## 2026-12-16 — Shell init file edits

- **Fixed:** `^PATH` / `^VIRTUAL_ENV` matching the user's own lines, see
  [`virtualenv_shell_rc.bats`](tests/bats/virtualenv_shell_rc.bats).
- **Open:** PATH lines that an earlier installer already overwrote or deleted cannot be
  restored; no backup was kept.

## 2026-12-16 — Podman follow-ups from review

- **Fixed:** forced checkout discarding operator edits, compose teardown without compose,
  lingering check for escaped user names.
- **Open:** with operator edits in a compose file, a refresh stops on git's "local
  modifications" message, as it does with Docker; the operator has to resolve it.

## 2026-12-16 — community.general held back

- **Open:** the installer ships ansible-core 2.17, which keeps
  community.general on 12.x ([`utils/common.sh`](utils/common.sh) `install_ansible`,
  [`renovate.json`](renovate.json)).

## 2026-12-16 — hivemind-docker pinned to a commit

- **Open:** the pin is a commit until hivemind-docker releases #91
  ([`defaults/main.yml`](ansible/roles/ovos_installer/defaults/main.yml)). The weekly
  `contracts.yml` run uses `--fail-on-stale`, which compares the pin with the newest
  release tag, so it will report this pin as stale until it moves back to a tag.

## 2026-12-16 — Radiolist Enter returned the marked entry

- **Fixed:** every single-choice screen is shown as a menu, so Enter takes the highlighted
  entry ([`tui/dialogs.sh`](tui/dialogs.sh) `tui_whiptail_radiolist_as_menu`; walks in
  [`tui_whiptail.bats`](tests/bats/tui_whiptail.bats)). Before, a user who highlighted
  "containers" and pressed Enter got a virtualenv install.
- **Open:** the conversion happens for every `--radiolist` the screens build; a screen that
  one day needs the radio marks (several marks on view, Space to change) has to use a
  checklist or opt out. The scenario runs do not go through the TUI, so only the walks
  above cover the real screen.

## 2026-12-16 — bitstring 5 breaks hivemind installs

- **Fixed here, upstream already fixed in newer clients:** `hivemind-bus-client` 0.4.4
  (still what the testing and stable channels resolve) has no upper bound on `bitstring`
  and imports `BitStream`, removed in `bitstring` 5.0.0, so a fresh HiveMind virtualenv
  install failed. `hivemind_bus_client` 1.2.11a2 and later work on bitstring 4 and 5
  (JarbasHiveMind/hivemind-websocket-client#310). The installer pins `bitstring<5`
  ([`constraints-pins.yml`](ansible/roles/ovos_virtualenv/tasks/constraints-pins.yml)), like
  hivemind-docker#91; remove it once every channel resolves a client with #310.
- **Not covered here:** the hivemind-docker images are built outside this repo; #91 there
  has the same cap, not re-checked by me.

## 2026-12-16 — Podman runtime (untested end to end)

- **Fixed:** a host with `podman-docker` no longer stops at the Docker steps; the
  role uses podman through the rootless API socket (supersedes the stop-early check
  from #694 and the open note in the entries below).
- **Open:** the full ovos-docker stack under podman has not been run by the
  installer. Only the API calls were measured.
- **Open:** rootful podman is not handled; the socket and containers are the
  installer user's. The compose provider is not installed for the user.
- **Open:** Docker and podman both present, with a real Docker Engine, selects
  Docker; use `ovos_installer_container_runtime=podman` to force podman.
- **Open:** uninstall runs `community.docker` tasks as root against the user's
  podman socket; not exercised.

## 2026-12-16 — Podman-backed docker command

- **Fixed:** the containers role stops with a clear message instead of failing on a
  missing group or `docker.service`. Replaces the "Open" note in the entry below.
- **Open:** the installer does not install Docker Engine over `podman-docker`; the
  user has to remove it first. Replacing it automatically needs per-distro handling
  because the packages may conflict.

## 2026-12-16 — Docker detected but no docker group

- **Fixed:** the group is created when missing, so the user-add step no longer fails.
- **Open:** `install.yml` treats any working `docker` command as Docker Engine. A
  `podman-docker` shim passes the check, skips setup and has no `docker.service`,
  so `Start docker service` in `common.yml` can still fail on such a host. The
  installer should detect it and install Docker Engine or stop with a clear message.

## 2026-12-15 — Distro allowlist (issue #682)

- **Fixed:** `elementary` is accepted by [`required_packages()`](utils/common.sh).
- **Open:** support is a hand-kept list of `os-release` `ID` values in two places in
  `required_packages()`. Every Ubuntu or Debian derivative needs its own entry;
  falling back to `ID_LIKE` would cover them but also feeds telemetry and the
  Ansible vars, so it needs its own change and tests.
- **Open:** how Ansible reports `os_family` on elementary OS is unconfirmed, so
  later roles that match `Debian` or `Zorin OS` are untested there.

## 2026-12-15 — Missing user bus no longer ignored for virtualenv installs

- **Fixed:** a virtualenv install whose user systemd bus never came up finished
  without any service able to start. [`systemd.yml`](ansible/roles/ovos_services/tasks/systemd.yml)
  now fails it, gated by `ovos_services_user_systemd_required` in
  [`defaults/main.yml`](ansible/roles/ovos_services/defaults/main.yml).
- **Open:** the cause of a failed `enable-linger` is still only visible in the
  warning. Containers and LXC without user systemd keep installing, with a warning.
- Validation: `services_*` BATS tests and `ansible-lint` pass.

## 2026-12-15 — Silent loss of the user systemd bus

- **Fixed:** [`block-sound.yml`](ansible/roles/ovos_services/handlers/block-sound.yml)
  ran `systemctl --user` even when the probe in
  [`systemd-user-runtime.yml`](ansible/roles/ovos_services/tasks/systemd-user-runtime.yml)
  had found no user bus, which failed the whole run.
- **Open:** the linger, `/run/user` and `user@<uid>` steps are all
  `failed_when: false`, so the cause of a missing bus is only visible in the new
  warning. Why `enable-linger` did not stick on the reporting host is unknown.
- Validation: `services_*` BATS tests and `ansible-lint` pass; `yamllint` line-length
  warnings in `systemd-user-runtime.yml` predate this change.

## 2026-10-09 — PR 666 review fixes

- **Fixed:** [`setup.sh`](setup.sh) retains satellite values outside the Home
  Assistant/LLM condition, with tracing off. `upload_wizard_logs()` in
  [`utils/common.sh`](utils/common.sh) passes retained or current shell values
  explicitly to the sanitizer. The field-free satellite fixture in
  [`error_report.bats`](tests/bats/error_report.bats) covers exported, unexported
  and retained credentials through the actual failure/upload handoff.
- **Fixed:** [`bounded_log()`](scripts/sanitize_error_log.py) rejects oversized
  sources and concurrent growth instead of selecting a tail inside a multiline
  secret. The oversized-private-key upload regression failed before this fix;
  now no request or URL is produced and the local log remains.
- **Fixed:** upload-local EXIT/INT/TERM/HUP traps remove the private report file
  without replacing caller traps. [`error_report_cleanup.bats`](tests/bats/error_report_cleanup.bats)
  reproduces a leftover file on the old code and covers normal returns, errors
  and interruptions while sanitizing or uploading.
- Validation: **39 BATS tests**, **42 pytest tests and 28 subtests** pass;
  ShellCheck, Ruff, Bash syntax and whitespace checks pass. Merged the upstream
  terminal-symbol fix and retained `on_error()` for Ansible failures.
- Limits: oversized automatic reports are skipped; filtering is not anonymity.
  No network log uploads or physical-device installation were performed.

## 2026-10-08 — Automatic wizard failure reports

- [`on_error()` and `upload_wizard_logs()`](utils/common.sh) require explicit
  wizard flags and a writable descriptor before an automatic upload. The default
  still asks; invalid flags and EOF cannot authorize a standalone upload.
- Only the current run's fresh installer log is read; persistent prior Ansible
  logs are excluded. [`sanitize()`](scripts/sanitize_error_log.py) bounds input and
  removes known values and common credential syntax. The temporary payload is
  mode 0600 and removed after upload; curl ignores configuration and verifies TLS
  to the fixed paste origin with no redirect or insecure retry.
- Failures of descriptor checks, filtering, uploads and URL validation retain the
  installation failure and never fall back to raw logs. [BATS coverage](tests/bats/error_report.bats)
  uses mocked uploads; [Python coverage](scripts/test_sanitize_error_log.py) checks
  redaction, unsafe files, oversized input and malformed-log performance.
- Validation: 55 focused BATS passes with one existing sound-detection skip;
  54 pytest passes and four subtests; ShellCheck, Bash syntax and diff checks pass.
- Limits: filtering cannot guarantee anonymous logs. The standalone consented
  uploader retains its existing transport behavior; this change hardens only the
  newly automatic path. No real upload or device installation was run.

## 2026-10-08 — Consented error-report handoff

- **Fixed:** the Ansible failure branch in [`setup.sh`](setup.sh) now uses
  `on_error()` instead of uploading logs without asking. `ask_optin()` treats EOF
  as refusal. [`error_report.bats`](tests/bats/error_report.bats) executes the real
  failure branch with yes/no answers and verifies upload calls and report bytes.
- `report_upload_url()` in [`utils/common.sh`](utils/common.sh) accepts only the
  fixed paste origin and bounded ASCII ID. It writes only after consent and only
  to explicitly enabled FD 3. Tests cover malicious URLs, unavailable descriptors,
  failed uploads and noninteractive refusal; no actual upload occurs.
- Validation: 53 BATS passes, one existing sound-detection skip; 28 pytest passes
  and 4 subtests; changed-shell ShellCheck and whitespace checks pass. This covers
  the installer contract, not the separate launcher's live deployment.

## 2026-10-08 — Terminal status glyphs

- **Fixed:** status arrows, warning symbols and drink emoji rendered as empty
  boxes on terminals without those glyphs.
  [`set_status_marks()`](utils/common.sh) now chooses them once: `→`, `⚠` and
  the drinks where the terminal can draw them, `>` and `WARNING:` on the Linux
  text console, dumb or serial terminals, and locales that are not UTF-8. The
  user's own locale is read before [setup](setup.sh) replaces it.
  `OVOS_INSTALLER_ASCII=1` forces plain text and `=0` the symbols.
- **Limit:** a shell cannot see the font. A UTF-8 desktop terminal whose font
  lacks a glyph still shows a box; `OVOS_INSTALLER_ASCII=1` is the way out.
- **Verification:** BATS tests for each terminal case, ShellCheck, and real
  output under `TERM=linux`, `TERM=dumb`, `LANG=C` and a UTF-8 xterm. No
  physical-device installation was performed.

## 2026-10-08 — PR 648 follow-up

- **Fixed: rejected STT downloads survived failed probes.** Timeout and unsuccessful
  process exits now call `forget_model()` in
  [`first_working()`](ansible/roles/ovos_config/files/speech_setup.py).
  [`SpeechSetupTest.test_failed_probes_remove_only_new_downloads()`](scripts/test_speech_setup.py)
  reproduces both failures, checks that existing caches survive and verifies the
  successful fallback's files remain. The new assertions failed before the fix.
- **Fixed: local-speech privacy wording.** The selection and summary disclose
  public fallback. The speech screen and [automation guide](docs/automation.md)
  describe failed/empty recognition uploads and public speech when a local model
  cannot run; they make no fully offline promise.
- **Verification:** `pytest -q scripts/test_speech_setup.py scripts/test_local_speech_bus.py`
  passes **28 tests and 4 subtests**. **99 BATS tests pass with no skips**, including
  all locales, navigation, real whiptail and speech Ansible tasks. Ruff, ShellCheck,
  the offline contract checker and `git diff --check` pass. Display verification
  is recorded in [the maintenance report](MAINTENANCE_REPORT.md).
- **Outstanding integration evidence:** the full matrix for reviewed head
  `f10c2d5f` failed two container scenarios with skill-ID errors before completing
  all speech checks. See [run 37778575537](https://github.com/OpenVoiceOS/ovos-installer/actions/runs/37778575537).
  The affected launch IDs are not changed by this patch. A new matrix run and
  Raspberry Pi 5 timing are required before claiming complete device coverage.

This is a focused review of the changed paths, not a whole-repository security audit.

## 2026-10-09 — macOS report fixture correction

`tests/bats/error_report.bats:setup` used GNU-only `stat -c`, producing an empty mode on macOS. The fixture now uses Python `os.stat()` and `stat.S_IMODE()`; the new regression verifies 0600 and 0644 while shell `stat` is unavailable. Twenty-five report/error BATS cases and ten sanitizer pytest methods pass. Production upload permissions remain unchanged.

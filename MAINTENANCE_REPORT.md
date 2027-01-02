Last Edit: Claude (Opus 5.6) - 2027-01-02 - Motive: Install the Mark 1 kernel driver.

# Maintenance report

## 2027-01-02 — Mark 1 kernel driver

- On the alpha channel, [`ovos_hardware_mark1`](ansible/roles/ovos_hardware_mark1/README.md) installs
  `mycroft-mark1-dkms`. The other channels keep the user space setup, because their
  `ovos-PHAL-plugin-mk1` does not know the driver.
- New role [`ovos_dkms`](ansible/roles/ovos_dkms/README.md) holds the steps that are the same for
  each DKMS driver.
- [`detect_mark1_device()`](utils/common.sh) takes a bound driver as a Mark 1. The driver holds the
  reset line that the `avrdude` probe needs.
- Covered by [`dkms_driver.bats`](tests/bats/dkms_driver.bats) and
  [`mark1_driver.bats`](tests/bats/mark1_driver.bats). Not run on a Mark 1.

### Transparency Report

- **AI Model:** Claude Opus 5.6.
- **Actions Taken:** wrote the role, the tasks, the detection, the tests and these entries.
- **Oversight:** requested by a maintainer; the change awaits their review.

## 2027-01-02 — The Pi package check moves to Ubuntu 26.04

- Renovate moved [`raspberrypi_packages.yml`](.github/workflows/raspberrypi_packages.yml) to
  `ubuntu-26.04-arm`, which actionlint does not list:
  [`actionlint.yaml`](.github/actionlint.yaml) declares it. Both Debian jobs passed on that runner.

### Transparency Report

- **AI Model:** Claude Sonnet 5.6.
- **Actions Taken:** added the runner label and this entry.
- **Oversight:** requested by a maintainer; the change awaits their review.

## 2027-01-02 — CI check for the Raspberry Pi packages

- New [`raspberrypi_packages.yml`](.github/workflows/raspberrypi_packages.yml) runs
  [`assert_pi_packages.sh`](.github/scripts/assert_pi_packages.sh) on Debian bookworm and trixie
  (arm64): `required_packages()` with a Pi model set, then `setup_avrdude()` and one `avrdude` call.
- Runs when the package lists or download code change, and weekly.
  [`platform_changes.sh`](.github/scripts/platform_changes.sh) treats both files as run by no
  install job.
- The first run failed on both releases for `libelf.so.1`:
  [`raspberrypi_packages()`](utils/raspberrypi_packages.sh) now adds `libelf1` on the Debian family.

### Transparency Report

- **AI Model:** Claude Sonnet 5.6.
- **Actions Taken:** wrote the workflow, script, test and these entries.
- **Oversight:** requested by a maintainer; the change awaits their review.

## 2027-01-02 — Two macOS jobs on a push to main

- [`macos_ci.yml`](.github/workflows/macos_ci.yml): a push runs the BATS suite and the full scenario
  with its uninstall. Pull requests keep three scenarios and the nightly run keeps the grid.
- [`ci_macos.bats`](tests/bats/ci_macos.bats) states each matrix.

### Transparency Report

- **AI Model:** Claude Sonnet 5.6.
- **Actions Taken:** changed the matrix choice, its test and these entries.
- **Oversight:** requested by a maintainer; the change awaits their review.

## 2027-01-02 — libgpiod for Mark 1 detection

- [`raspberrypi_packages()`](utils/raspberrypi_packages.sh) adds `gpiod` on the Debian family. It
  depends on the `libgpiod` of each release, so one name covers them all.
- Covered by [`raspberrypi.bats`](tests/bats/raspberrypi.bats), run in CI. No install was run on a
  system lacking the library.

### Transparency Report

- **AI Model:** Claude Sonnet 5.6.
- **Actions Taken:** checked the Raspberry Pi OS package list, changed the list, test and these entries.
- **Oversight:** requested by a maintainer; the change awaits their review.

## 2027-01-01 — Raspberry Pi packages in their own file

- The list moved from `required_packages()` to
  [`raspberrypi_packages()`](utils/raspberrypi_packages.sh). The packages installed are unchanged.
- [`platform_changes.sh`](.github/scripts/platform_changes.sh) treats the file as Linux only, and its
  tests moved to [`raspberrypi.bats`](tests/bats/raspberrypi.bats). The Arch scenario watches it too.
- Review fix: [`common.sh`](utils/common.sh) loads the file without `dirname`, so it still loads with
  an empty `PATH`, as a test in [`mark1.bats`](tests/bats/mark1.bats) requires.

### Transparency Report

- **AI Model:** Claude Sonnet 5.6.
- **Actions Taken:** moved the list and its tests, updated CI detection and these entries.
- **Oversight:** requested by a maintainer; the change awaits their review.

## 2027-01-01 — libftdi for Mark 1 detection

- [`required_packages()`](utils/common.sh) adds `libftdi1-2` (Debian family, openSUSE) or `libftdi`
  (Fedora, Arch) on a Raspberry Pi. Enterprise Linux is unchanged: only EPEL has it there.
- Package names checked against the distribution indexes. Covered by
  [`mark1.bats`](tests/bats/mark1.bats), run in CI.

### Transparency Report

- **AI Model:** Claude Sonnet 5.6.
- **Actions Taken:** ran the detection on a Mark 1, changed the package list, tests and these entries.
- **Oversight:** requested by a maintainer; the change awaits their review.

## 2027-01-01 — Downloaded files are checked

- [`setup_avrdude()`](utils/common.sh) downloads from the `avrdude-v8.1` pre-release of this
  repository and removes any file that does not match its pinned SHA-256. The four files are the
  ones served before, byte for byte, with the AVRDUDE source attached for its licence.
- The official AVRDUDE ARM64 builds have no GPIO support and Debian ships 7.1 without `libgpiod`,
  so a separate build is still needed.
- The ggwave task installs from PyPI like every other package; no install turns certificate
  checks off.
- Verified: both builds downloaded from the release and matched; tests in
  [`hardware_detection.bats`](tests/bats/hardware_detection.bats) cover a mismatch.
  Not tested on a Mark 1.

### Transparency Report

- **AI Model:** Claude Sonnet 5.6.
- **Actions Taken:** checked both download servers' use, published the release, changed the
  download code and the ggwave task, wrote tests and these entries.
- **Oversight:** requested by a maintainer; the change awaits their review.

## 2026-12-31 — Test files by topic

- `code_quality.bats` had 236 tests and 6,000 lines. They are in 13 `quality_<topic>.bats` files now,
  the shell style tests staying in [`code_quality.bats`](tests/bats/code_quality.bats), with the
  shared setup in [`quality_helper.bash`](tests/bats/quality_helper.bash). CI runs files in
  parallel and the tests of one file in turn, so smaller files finish sooner.
- Moved verbatim: the same 236 test names, and no line of the old file dropped.
- Older entries below name `code_quality.bats` for tests that have since moved.

### Transparency Report

- **AI Model:** Claude Sonnet 5.6, via Claude Code.
- **Actions Taken:** split the file with a script and compared the result with the original.
- **Oversight:** requested by the maintainer.

## 2026-12-31 — Renovate and ansible-core patches

- Renovate proposes only the newest release of a major, and minor updates of ansible-core are off,
  so a newer minor hid the patch releases of the pinned series. `separateMinorPatch` looks them up
  on their own ([`renovate.json`](renovate.json)).
- Verification: the rule is pinned in [`code_quality.bats`](tests/bats/code_quality.bats). **Not
  verified:** a Renovate run with the change.

### Transparency Report

- **AI Model:** Claude Sonnet 5.6, via Claude Code.
- **Actions Taken:** acted on a CodeRabbit review note on #730.
- **Oversight:** requested by the maintainer.

## 2026-12-31 — Satellite sign-in check

- After writing a satellite's identity, the playbook tries `hivemind-client test-identity` for 30
  seconds (#725), with both methods. The result is on the finish screen and in the log; a failure
  warns and does not fail the install.
- hivemind-bus-client 0.4.4 retries a refused sign-in for ever, so the time limit reports it.
  Checked against a local hivemind-core 4.0.0: right credentials succeed in 1 s; a wrong password, a
  wrong key and a closed port never return.
- The two new finish texts are in English in every language until they are translated.
- Verification: [`hivemind_check.bats`](tests/bats/hivemind_check.bats). **Not verified:** a
  satellite install against a real listener on another machine, and the containers method.

### Transparency Report

- **AI Model:** Claude Sonnet 5.6, via Claude Code.
- **Actions Taken:** tried the client against a local listener, wrote the change and its tests.

## 2026-12-31 — Wake word choice

- A wake word screen, a `wake_word` scenario setting and a `WAKE_WORD` variable (#724), with a line
  on the summary screen. Hey Mycroft stays the default and leaves the configuration as before.
- The list is the published precise-onnx models that answered to their own phrase with synthetic
  voices (60 utterances each, two voice sets, added noise on the second): Hey Scout 57/60 with 1
  false trigger in 19 minutes of other speech, Hey Kit 53/60 with 1, Sheila 47/60 with 0, against
  Hey Mycroft 50/60 with 4. "Computer" was never heard and is not offered.
- [`sync_translations.py`](scripts/sync_translations.py) writes a screen no language has translated
  yet in English, instead of leaving the locale without the file.
- Verification: [`wake_word.bats`](tests/bats/wake_word.bats) and
  [`tui_navigation.bats`](tests/bats/tui_navigation.bats). **Not verified:** a real voice at a real
  microphone, and an install with a word other than the default.

### Transparency Report

- **AI Model:** Claude Sonnet 5.6, via Claude Code.
- **Actions Taken:** measured the models, wrote the screen, settings and tests; the summary label is
  machine-translated.

## 2026-12-31 — Conditions under newer ansible-core

- Python 3.12 and newer now get ansible-core 2.21 or 2.22, which refuse a condition that is not true
  or false. Four Raspberry Pi 4 checks used the text `regex_search` returns; they use the `search`
  test now.
- The Mark II firmware step kept `None` when no reboot was needed, then measured its length.
- The Bluetooth source test was true for every source, on old and new ansible-core alike.
- The Arch Linux CI scenario runs when [`common.sh`](utils/common.sh) changes, which picks its
  ansible-core.
- Verification: [`conditionals.bats`](tests/bats/conditionals.bats), with the three failures
  reproduced on ansible-core 2.22.1 before the change. **Not verified:** an install on a Raspberry Pi.

### Transparency Report

- **AI Model:** Claude Sonnet 5.6, via Claude Code.
- **Actions Taken:** acted on the CodeRabbit review, audited the other conditions, wrote the tests.
- **Oversight:** requested by the maintainer.

## 2026-12-31 — Review of the combined pull requests

- [`admin-stop.yml`](ansible/roles/ovos_services/tasks/admin-stop.yml): where systemd runs, the
  uninstall and the upgrade go on only when the PHAL admin service answers `inactive` or `failed`.
  An empty answer used to pass.
- [`phal_admin_root.bats`](tests/bats/phal_admin_root.bats): renders on ansible-core 2.17, and
  evaluates the task's own `changed_when`.
- [`ci_macos.bats`](tests/bats/ci_macos.bats): each matrix is read from an empty file, so a nightly
  scenario that skips the uninstall is caught.

### Transparency Report

- **AI Model:** Claude Sonnet 5.6, via Claude Code.
- **Actions Taken:** checked the four CodeRabbit comments, fixed them and their tests, and broke
  each case on purpose to see the test fail.
- **Oversight:** requested by the maintainer.

## 2026-12-31 — Ten pull requests combined

- #710, #712, #713, #714, #715, #719, #720, #721, #722, #726 and #727 are merged together, so
  that their conflicts are resolved once and CI runs once.
- With #710 in, the PHAL admin unit loses the same `ExecReload=... HUP` line that #714 removed
  from the other services.
- The Ubuntu replay step installs `ansible-core` (#720) and `uv` (#710) together
  ([`scenarios-ubuntu2404.yml`](.github/workflows/scenarios-ubuntu2404.yml)). The reports and the
  BATS files keep both sides.
- Verification: the whole BATS suite, the Python tests in `scripts/`, `actionlint` and `shellcheck`.

### Transparency Report

- **AI Model:** Claude Sonnet 5.6, via Claude Code.
- **Actions Taken:** merged the branches, resolved the conflicts and ran the tests.
- **Oversight:** the maintainer approved combining these ten pull requests.

## 2026-12-31 — Fewer macOS jobs

- A push to `main` runs the same four macOS jobs as a pull request. The whole grid runs nightly.
- A pull request uninstalls in one of its three scenarios instead of all of them.
- Draft pull requests take no macOS runner.
- Verification: [`ci_macos.bats`](tests/bats/ci_macos.bats) and the CI of the pull request.

### Transparency Report

- **AI Model:** Claude Sonnet 5.6, via Claude Code.
- **Actions Taken:** measured queue and run times of recent CI jobs, changed the workflow.

## 2026-12-31 — Choosing the platforms a pull request runs on

- [`platform_changes.sh`](.github/scripts/platform_changes.sh) skipped nothing on any of the last
  63 pull requests: the reports and tests that nearly every one updates counted as affecting both
  platforms. Markdown, tests, `tui/` and unrelated workflows no longer start an install.
- On macOS the BATS suite and the install scenarios are decided apart: a test or interface change
  runs BATS alone.
- Verification: [`platform_changes.bats`](tests/bats/platform_changes.bats) and the CI of the pull
  request.

### Transparency Report

- **AI Model:** Claude Sonnet 5.6, via Claude Code.
- **Actions Taken:** ran the old rules over recent pull requests, rewrote the script and its tests.

## 2026-12-31 — ansible-core follows the Python that runs it

- [`utils/common.sh`](utils/common.sh) `ansible_core_version_for`: 2.22.1 on Python 3.13 and newer,
  2.21.7 on 3.12, 2.17.14 on 3.10 and 3.11, 2.15.13 below. Every install got 2.17, whose support
  ended in November 2025, by default.
- The Arch Linux install and the role replay on Ubuntu ask the same function.
- `community.general` stays on 12: 14 needs ansible-core 2.19.
- Verification: the playbook tests on 2.21 and 2.22 and the CI installs of the pull request.

### Transparency Report

- **AI Model:** Claude Sonnet 5.6, via Claude Code.
- **Actions Taken:** compared the support dates of each series, wrote the change and its tests.
- **Oversight:** requested by the maintainer; the pull request is for human review.

## 2026-12-31 — Python 3.15 and the Python pins

- `onnxruntime` has no build for Python 3.15, so a virtualenv install of the `ovos`, `listener`
  or `satellite` profile on it now stops before the playbook, with what to do
  ([`utils/common.sh`](utils/common.sh) `require_python_with_onnxruntime`). The `server` profile
  resolves on 3.15 and is let through.
- `docker` 7.1.0 to 7.2.0 and `requests` 2.32.5 to 2.34.2 (kept below Python 3.10).
- `install_ansible` picks its releases from the interpreter of the installer virtualenv, not from
  the Python asked for the OVOS virtualenv.
- Renovate tracks the three pins ([`renovate.json`](renovate.json)); `ansible-core` gets patch
  releases only.
- Verification: the role and workflow tests and the CI installs of the pull request. **Not
  verified:** a full install on Python 3.15.

### Transparency Report

- **AI Model:** Claude Sonnet 5.6, via Claude Code.
- **Actions Taken:** resolved each profile's packages for Python 3.15, wrote the changes and tests.
- **Oversight:** requested by the maintainer; the pull request is for human review.

## 2026-12-31 — ansible-core instead of the ansible package

- The installer installs `ansible-core` 2.17.14 (2.15.13 below Python 3.10) instead of
  `ansible` 10.7.0 (8.7.0). Those releases already resolved to the same core series; what goes
  away is about 230 MB and 21,000 files of bundled collections the playbook did not use, as the
  five collections of [`requirements.yml`](ansible/requirements.yml) are installed anyway.
- The Arch Linux install and the role replay on Ubuntu use the same pin.
- Two new tests: every collection the playbook names is in `requirements.yml`, and CI uses the
  core version of [`utils/common.sh`](utils/common.sh).
- Verification: every module, lookup and filter of the playbook resolved with `ansible-core`
  and the listed collections only; syntax check; playbook tests; the CI installs of the pull
  request. **Not measured:** the install time on a Raspberry Pi.

### Transparency Report

- **AI Model:** Claude Sonnet 5.6, via Claude Code.
- **Actions Taken:** measured both installs, wrote the change and its tests.
- **Oversight:** requested by the maintainer; the pull request is for human review.

## 2026-12-31 — Faster playbook

- The two `ip-api.com` lookups (timezone, telemetry country) give up after two tries of 5 seconds.
  With the 30-second default and 5 retries, an unanswered lookup held one CI install for 197 of its
  320 seconds before it used the system timezone.
- Pipelining was set under `[ssh_connection]`, which the local connection does not read. It is under
  `[connection]` in [`ansible.cfg`](ansible.cfg).
- The task files of the Mark II, containers, virtualenv and tuning roles are included, not imported,
  so a machine that does not need them skips one include instead of every task. Variables and
  handlers of the first three roles stay in scope as before.
- On macOS the restart handlers reload each service instead of using `restarted`, which reloads,
  starts again and sleeps 5 seconds per service (22 seconds of a CI server install).
- Verification: `ansible-lint`, the role and workflow tests, and the CI installs of the pull request.
  **Not measured:** a Raspberry Pi.

### Transparency Report

- **AI Model:** Claude Sonnet 5.6, via Claude Code.
- **Actions Taken:** profiled the CI installs, wrote the changes and their tests.
- **Oversight:** requested by the maintainer; the pull request is for human review.

## 2026-12-31 — Danish and Polish on the language screen

- Both languages were translated but the language screen offered neither
  ([`language.sh`](tui/language.sh)).
- Danish keeps its `da` folder and reaches OpenVoiceOS as `da-dk`
  (`ovos_language_tag` in [`common.sh`](utils/common.sh)).
- Basque, Portuguese and Polish had no update screen text, which [`update.sh`](tui/update.sh)
  sources without a fallback. The first two were already offered. The text is added to their
  `translations/*/strings.json`; it is machine translated and wants a native speaker's check.
- Tests in [`locales.bats`](tests/bats/locales.bats) fail when a translation is left off the screen
  or an offered language lacks a screen file.

### Transparency Report

- **AI Model:** Claude Sonnet 5.6, via Claude Code.
- **Actions Taken:** wrote the change, the three update screen texts and the tests.
- **Oversight:** requested by the maintainer; the new texts are not yet reviewed by native speakers.

## 2026-12-31 — No Renovate dependency dashboard

- The maintainer does not want the standing issue (#430). [`renovate.json`](renovate.json) sets
  `dependencyDashboard` to `false`; update pull requests are unaffected. The list of blocked
  updates and its checkboxes go with it.
- Test: [`renovate.bats`](tests/bats/renovate.bats).

### Transparency Report

- **AI Model:** Claude Sonnet 5.6, via Claude Code.
- **Actions Taken:** changed the setting and added its test.
- **Oversight:** requested by the maintainer.

## 2026-12-31 — Faster, cheaper CI

- BATS test files now run side by side, one per CPU
  ([`shell_testing.yml`](.github/workflows/shell_testing.yml),
  [`macos_ci.yml`](.github/workflows/macos_ci.yml)). Run one at a time the suite took 18 minutes on
  Linux and 21 on macOS. For this, tests no longer share fixed paths in `/tmp` and no longer delete
  and restore the helpers in `utils/`.
- GitHub runs five macOS jobs at a time. A pull request now takes four instead of five: BATS runs on
  macos-26 only, and on both versions on `main`. `ansible-lint` runs once, on Linux, from the root.
- The seven syntax-check jobs are one job ([`linting.yml`](.github/workflows/linting.yml)).
- The Arch workflow ran twice for a branch of this repository; its `push` is now limited to `main`.
- Closing or merging a pull request cancels its runs
  ([`cancel_on_close.yml`](.github/workflows/cancel_on_close.yml)).
- The Linux install matrix no longer runs for a change of tests only, and the Linux BATS suite now
  also runs for a change under `ansible/`, which many of its tests read.
- Verification: `actionlint`, the workflow tests in
  [`code_quality.bats`](tests/bats/code_quality.bats), and the CI run of the pull request.

### Transparency Report

- **AI Model:** Claude Sonnet 5.6, via Claude Code.
- **Actions Taken:** measured the job and test durations from CI logs, wrote the changes and their tests.
- **Oversight:** requested by the maintainer, who asked for the pull requests to be merged when ready.

## 2026-12-17 — Static README badges

- The three telemetry badges of the README were live shields.io badges and showed "inaccessible"
  when shields.io could not reach the telemetry server.
  [`render_telemetry_charts.py`](scripts/render_telemetry_charts.py) now renders them as SVG next
  to the charts, and the daily workflow commits them.
- Verification: [`telemetry_badges.bats`](tests/bats/telemetry_badges.bats), and a render from the
  live summary looked at as an image.

### Transparency Report

- **AI Model:** Claude Sonnet 5.5, via Claude Code.
- **Actions Taken:** diagnosed the failing badges, wrote the change and its tests, and ran the checks above.
- **Oversight:** requested by the maintainer; the pull request is for human review.

## 2026-12-17 — Satellite identity with hivemind-bus-client 1.3

- hivemind-bus-client 1.3 refuses to create the shared `_identity.json` without `--shared`, and the
  alpha channel requires 1.3.1a1, so a fresh satellite install on alpha could not write its identity.
- [`venv.yml`](ansible/roles/ovos_virtualenv/tasks/venv.yml) and
  [`composer.yml`](ansible/roles/ovos_containers/tasks/composer.yml) pass `--shared` when
  `hivemind-client --help` lists it. Older clients have no such option and are called as before.
- Verification: [`satellite_identity.bats`](tests/bats/satellite_identity.bats) runs the real tasks
  of both methods against both behaviours; `ansible-lint`. The virtualenv tasks were also run with
  hivemind-bus-client 1.3.1a1 and 0.4.4, and both wrote the identity. **Not run:** a complete
  satellite install against a hub.

### Transparency Report

- **AI Model:** Claude Sonnet 5.5, via Claude Code.
- **Actions Taken:** reproduced the failure, wrote the change and its tests, and ran the checks above.
- **Oversight:** requested by the maintainer; the pull request is for human review.

## 2026-12-16 — Mark II and DevKit on the SJ201 kernel driver

- [`driver.yml`](ansible/roles/ovos_hardware_mark2/tasks/driver.yml) installs
  `mycroft-sj201-dkms`, pinned to 0.3.0a1, for both boards. The kernel boots the XVF3510 and
  drives the amplifier, the buttons and the LED ring, and the fan of the DevKit. The role no
  longer builds VocalFusionDriver and has no `sj201.service`, no `~/.venvs/sj201` and no
  flash script.
- [`old-drivers-remove.yml`](ansible/roles/ovos_hardware_mark2/tasks/old-drivers-remove.yml)
  removes the old stack from an existing install after the new driver is installed. The
  uninstall runs the same file.
- `setup.sh --uninstall` runs the uninstall of the role, and
  [`boot.yml`](ansible/roles/ovos_hardware_mark2/tasks/boot.yml) finds the boot directory for it.
- The role installs the headers of the running kernel, builds the modules before `install.sh`
  removes the installed ones, and builds them for a newer kernel that waits for the reboot, if its
  headers are installed. It removes the old driver directly after `install.sh`.
- The tests put a stub `systemctl` and `sudo` first in `PATH`, so a run on a desktop does not ask
  the system manager of the host.
- Both boards and the HiveMind satellite get `ovos-phal-plugin-sj201-leds`. The DevKit loses
  `ovos-PHAL[mk2dev]`: the kernel owns the I2C controller that its fan plugin wrote to.
- The same file removes the LED-only version of the driver that #683 installed.
- `dkms` and `device-tree-compiler` are tracked packages, so the uninstall removes them only if
  the installer added them.
- Verification: [`mark2_driver.bats`](tests/bats/mark2_driver.bats) and
  [`mark2_leds.bats`](tests/bats/mark2_leds.bats) run the real task files; `ansible-lint`.
- Run on a DevKit (SJ201 rev 6, Debian 13, kernel 6.18) that had the VocalFusionDriver overlays,
  module file and a `sj201.service` put back: the driver tasks removed them, a repeat run changed
  nothing, and after a reboot the sound card, the amplifier, the LED ring, the fan control and the
  buttons were there and the microphone stream ran.
- Run in a Debian 13 container (amd64, real DKMS) with `site.yml` on an install of the old driver
  and the LED-only driver: a failed build, the upgrade, a repeat run, an install after an
  interrupted uninstall, and the uninstall. **Not run:** the role on a retail Mark II, the complete
  installer, and the uninstall on a device. A retail Mark II with the same driver commit
  and overlays, installed by hand, works.

### Transparency Report

- **AI Model**: Claude Opus 5.5 (claude-opus-5-5)
- **Actions Taken**: Replaced the driver stack, wrote the tests and docs, ran the role on a DevKit.
- **Oversight**: Opened as a pull request for maintainer review.

## 2026-12-16 — SJ201 kernel driver: review fixes

- [`driver.yml`](ansible/roles/ovos_hardware_mark2/tasks/driver.yml) leaves the ABI number out of the
  kernel flavour, so `6.1.0-rpi8-rpi-v8` gets the driver while `6.1.0-rpi7-rpi-v8` runs.
- [`uninstall.yml`](ansible/roles/ovos_hardware_mark2/tasks/uninstall.yml) stops when `dkms remove`
  fails, before it deletes the driver source and the firmware.
- Verification: one new test for each in [`mark2_driver.bats`](tests/bats/mark2_driver.bats), both
  failing before the fix; `mark2_driver.bats` and `mark2_leds.bats` pass. Not run on a device.

### Transparency Report

- **AI Model**: Claude Sonnet 5.5 (claude-sonnet-5-5)
- **Actions Taken**: Fixed the two open review findings and wrote their tests.
- **Oversight**: Requested by the maintainer; CI and pull request review.

## 2026-12-16 — SJ201 LED ring: review fixes

- The driver is pinned to `492a40e`, the last LED-only commit. Its `dev` branch has since
  grown an audio stack that would compete with the one this role installs. The PHAL plugin
  is held below 0.2 with it.
- A driver install counts as done only once `install.sh` has succeeded, and is skipped on a
  host that boots from `/boot` instead of `/boot/firmware`, which the script cannot handle.
- The audio edit keeps other parameters on the `dtparam` line and works with CRLF.
- Verification: [`mark2_leds.bats`](tests/bats/mark2_leds.bats). **Not run:** anything on a
  Mark II.
- AI: Claude Sonnet 5.5 made the fixes and ran the checks; a maintainer reviews the PR.

## 2026-12-16 — SJ201 LED ring: the uninstall gives the on-board audio back

- The LED ring driver needs `dtparam=audio=off`, and nothing turned the audio on again
  when the installer was removed.
  [`leds-audio.yml`](ansible/roles/ovos_hardware_mark2/tasks/leds-audio.yml) leaves a marker
  when it turns off audio that was on, and
  [`leds-audio-restore.yml`](ansible/roles/ovos_hardware_mark2/tasks/leds-audio-restore.yml)
  only acts on that marker.
- Verification: [`mark2_leds.bats`](tests/bats/mark2_leds.bats) runs both task files on a
  temporary `config.txt` (on, off, on again; second run unchanged; already off stays off).
  **Not run:** anything on a Mark II.
- AI: Claude Sonnet 5.5 made the fix and ran the checks; a maintainer reviews the PR.

## 2026-12-16 — Mark II boot splash: review fixes

- The settings the splash changes (boot options, console, `disable_splash`, the tty1 login,
  the Plymouth theme) are recorded first, and the removal puts back those values instead of
  assuming defaults.
- An initramfs rebuild that fails is noted and done on the next run, on install and removal.
- The boot and shutdown waits match `ovos-gui-app` as well as `ovos-shell`.
- Verification: [`mark2_splash.bats`](tests/bats/mark2_splash.bats). **Not run:** anything on
  a Mark II.
- AI: Claude Sonnet 5.5 made the fixes and ran the checks; a maintainer reviews the PR.

## 2026-12-16 — Mark II boot splash: revert only what was installed

- The revert ran on every install without the GUI, so it would strip `quiet splash` from
  `cmdline.txt` and re-enable the tty1 login on a Mark II that never had the splash. It now
  runs only when the OVOS theme is there.
- The revert deleted the theme before asking `plymouth-set-default-theme` which theme is
  set. The tool answers with a fallback for a theme whose files are gone, so the reset and
  the initramfs rebuild were skipped. The theme is now deleted last.
- Verification: [`mark2_splash.bats`](tests/bats/mark2_splash.bats) runs the real task files
  for both cases. **Not run:** anything on a Mark II.
- AI: Claude Sonnet 5.5 made the fixes and ran the checks; a maintainer reviews the PR.

## 2026-12-16 — Review comments left open on older pull requests

- German HiveMind prompts had double spaces (#418).
- Polish says "Tuning" instead of "Strojenie", as a native speaker asked (#164).
- The macOS gate test asserted the two halves of the condition separately (#608).
- The `apt_ensure` mixed-packages test stubbed `dpkg-query` on the wrong argument and
  asserted nothing about what was installed (#341).
- Verification: `locales.bats` and the two affected tests.

### Transparency Report

- **AI Model**: Claude Sonnet 5.5
- **Actions Taken**: Checked the open threads against `main` and fixed those still valid.
- **Oversight**: Opened as a pull request for maintainer review.

## 2026-12-16 — Containers created one at a time on podman

- Rootless podman up to 5.8.8, and 6.0 to 6.1.3, can give containers created in parallel over
  its socket an ID mapping with only the calling user in it (podman-container-tools/podman#29848),
  and `docker compose up` creates in parallel. Reported by a user on rootless podman.
- With podman, [`podman-create.yml`](ansible/roles/ovos_containers/tasks/podman-create.yml) pulls
  the images and creates each service's container in its own call, and the `up` that follows
  only starts them. Containers that an earlier run created and never started are replaced.
  Docker runs the same tasks as before.
- Verification: `bats tests/bats/podman_serial_create.bats` (11 tests),
  `containers_runtime.bats`, `ansible-lint`, and runs against rootless podman 5.8.11 with
  Docker Compose 5.8.1. The race itself was not reproduced locally; it is measured upstream.

### Transparency Report

- **AI Model**: Claude Sonnet 5.5
- **Actions Taken**: Investigated the upstream issue, wrote the tasks, tests and docs.
- **Oversight**: Opened as a pull request for maintainer review.

## 2026-12-16 — The user's PATH lines in the shell init file

- The virtualenv role matched its two lines in `~/.bashrc` (`~/.zshrc` on macOS) as `^PATH`
  and `^VIRTUAL_ENV`. An install overwrote the user's last `PATH=` line and an uninstall
  deleted every one. [`venv.yml`](ansible/roles/ovos_virtualenv/tasks/venv.yml) and
  [`uninstall.yml`](ansible/roles/ovos_virtualenv/tasks/uninstall.yml) now match only the
  lines the installer writes.
- `VIRTUAL_ENV` was set to the `bin` directory. It is the virtualenv now, and the old line
  is corrected on the next install and removed on uninstall. Raised in review on #405.
- Verification: `bats tests/bats/virtualenv_shell_rc.bats` (6 tests, running the real tasks),
  `virtualenv_uninstall.bats`, `uninstall_footprint.bats`, `ansible-lint`.

### Transparency Report

- **AI Model**: Claude Sonnet 5.5
- **Actions Taken**: Reproduced the bug, narrowed the two regexps, wrote the tests.
- **Oversight**: Opened as a pull request for maintainer review.

## 2026-12-16 — Review findings left open on the podman pull request (#696)

- A repository refresh under podman forced the checkout, to get past the installer's own
  `userns_mode` edit, and so also discarded an operator's edits to the compose files.
  [`podman-repo-guard.yml`](ansible/roles/ovos_containers/tasks/podman-repo-guard.yml) reads
  the diff first and the checkout is only forced when nothing else changed.
- The uninstall called `docker_compose_v2`, which needs compose even for `state: absent`.
  Both teardown tasks are skipped without compose; the removal by label does the work.
- The lingering check looked for a file named after the user, but systemd escapes the name
  (`zoé`). [`podman-linger.yml`](ansible/roles/ovos_containers/tasks/podman-linger.yml) also
  asks `loginctl`.
- Verification: BATS cases for the guard (on a real git checkout, both ways) and for logind,
  and a static one for the two teardown conditions. **Not run:** a podman uninstall.
- AI: Claude Sonnet 5.5 made the fixes and ran the checks; a maintainer reviews the PR.

## 2026-12-16 — Hold community.general at 12.x

- Renovate proposed community.general 14 (#677), which requires ansible-core 2.19. The
  installer installs Ansible 10.7 (core 2.17), or 8.7 on Python 3.9. CI stayed green only
  because Ansible warns about the mismatch and carries on.
- [`renovate.json`](renovate.json) allows `<13`. Lift it with the move to Ansible 12.
- Verification: `community_general_is_held_at_12_until_ansible_is_upgraded` in
  [`code_quality.bats`](tests/bats/code_quality.bats).
- AI: Claude Sonnet 5.5 made the change and ran the checks; a maintainer reviews the PR.

## 2026-12-16 — hivemind-docker pinned to the commit with the bitstring cap

- `ovos_installer_hivemind_docker_repo_branch` moves from `v2.1.2` to
  `9fe58d3c595be4f027561ee301ab921d9f9c07be` (JarbasHiveMind/hivemind-docker#91,
  `bitstring<5` in the image requirements). No hivemind-docker release contains it yet.
- The installer pulls prebuilt images by channel tag, so the pin only selects the compose
  files; between the two refs those differ in comments only. Measured on the published
  `hivemind-cli` and `hivemind-listener` images (alpha, testing, stable): all have
  `bitstring` 4.4.0 and import `hivemind_bus_client`, so they already carry the fix.
- Verification: `hivemind_docker_tracks_the_maintained_branch_and_passes_the_site_id` now
  refuses a release tag at or below v2.1.2 (checked: fails on the old pin), and
  `scripts/check_contracts.py` passes offline. **Not run:** a full satellite install.
- AI: Claude Sonnet 5.5 made the change and ran the checks; a maintainer reviews the PR.

## 2026-12-16 — Podman refuses a ~/.config that is not the user's

- A first run on rootless podman failed on bestouff's host (uid 1005) with
  `path "/home/ovos/.config" exists and it is not owned by the current user`. The
  installer creates `~/.config/systemd/user` as root (`ovos_config`, "Create container
  directories") and the parents come along, so `.config` ended up owned by root or by
  uid 1000, and nothing gave it back.
- [`podman-home-ownership.yml`](ansible/roles/ovos_containers/tasks/podman-home-ownership.yml)
  gives the installer user `.config`, `.config/systemd`, `.config/systemd/user`,
  `.local` and `.local/share`, before podman starts. Only those directories, not what is
  inside them, and not on an uninstall.
- Second failure on the same host: podman could not pull until `/var/tmp` was
  `chmod 1777`. The installer never touches `/var/tmp`, but podman does: the image content
  it copies and its temporary authentication file go there, as the user. The install now
  checks, as the installer user, that it can write to `/var/tmp`
  ([`podman-tmp-check.yml`](ansible/roles/ovos_containers/tasks/podman-tmp-check.yml)) and
  stops before anything changes. Review round: the directory checked is the one
  `podman info` reports (`image_copy_tmp_dir` of `containers.conf`), asked without `TMPDIR`
  because the socket-activated service that pulls does not inherit it (measured), and after
  the home directories are fixed because podman answers nothing before; `/var/tmp` only
  when podman gives no answer, and it must be a directory the user can write to and
  enter (a writable file or a directory without search permission fails). The message names
  that directory and a setting that really moves it. The home directories keep their modes
  (a private `~/.local` stays `0700`); only owners change.
- Verification: a BATS case runs the task on a temporary home (directories exist, are the
  user's, files inside are kept) and one checks it runs before the podman socket starts.
  **Not run:** the actual change of owner from root to the user, which needs root; the
  run on his host will show it.

## 2026-12-16 — Single choices are menus: Enter takes the entry that is highlighted

- A user chose "containers" every time and got a virtualenv install. The method screen
  was a whiptail radiolist: the cursor starts on the first entry (containers) while the
  mark sits on virtualenv, and Enter returns the marked entry, never the highlighted one.
  Only Space moves the mark, and nothing on the screen says so. Measured with the real
  whiptail in a pseudo terminal: highlighted containers + Enter returned `virtualenv`;
  Space then Enter returned `containers`.
- [`tui_whiptail_radiolist_as_menu`](tui/dialogs.sh) turns every `--radiolist` the screens
  build into a `--menu` just before whiptail runs, with `--default-item` on the entry that
  was ON, so the cursor starts there and Enter takes whatever is highlighted. Screens
  (method, channel, profile, speech, tuning, language, the yes/no style ones) are unchanged
  and still answer with the same tag. Measured: Enter keeps the default, Up+Enter returns
  containers, Up Down Up Enter returns containers.
- Tests: two walks through the real whiptail
  ([`tui_whiptail.bats`](tests/bats/tui_whiptail.bats)): Up+Enter on the methods screen ends
  with `method=containers`, Enter alone with `virtualenv`; the first fails with the
  conversion switched off. The stub whiptail of the other TUI tests turns a menu call back
  into the radiolist those tests describe ([`whiptail_menu.bash`](tests/bats/whiptail_menu.bash)).

## 2026-12-16 — bitstring 5 breaks hivemind installs

- A virtualenv install of a HiveMind profile failed at "Read the HiveMind clients from the
  hub database" (`hivemind-core export-clients`) with
  `ImportError: cannot import name 'BitStream' from 'bitstring'`. `hivemind-bus-client`
  0.4.4, the latest release, asks for `bitstring>=4.1.1` with no upper bound and imports
  `BitStream`, which `bitstring` 5.0.0 removed (measured: every 4.x has it, 5.0.0 does not).
- [`constraints-pins.yml`](ansible/roles/ovos_virtualenv/tasks/constraints-pins.yml) adds
  `bitstring<5` (list `ovos_virtualenv_extra_constraints`) to the cached channel constraints
  file, which feeds the install, the copy kept in the virtualenv, `pip.conf` and
  `PIP_CONSTRAINT`. ovos-releases constraints only name OVOS packages, so the pin lives
  here. Upstream is fixed from `hivemind_bus_client` 1.2.11a2
  (JarbasHiveMind/hivemind-websocket-client#310, bitstring 4 and 5), but the testing and
  stable channels still resolve 0.4.4; hivemind-docker#91 caps `bitstring<5` in its images
  for the same reason. The pin can go once every channel resolves a client with #310.
- Verification: `uv pip compile hivemind-bus-client==0.4.4` with the testing channel
  constraints resolves `bitstring==5.0.0` without the pin and `4.4.0` with it.
  [`virtualenv_pins.bats`](tests/bats/virtualenv_pins.bats) runs the real task on a
  constraints file (pin added, a second run and a refreshed download end with one block, no
  file is created, no pins leaves the file alone); changing the pin to `<6` fails it.
  **Not run:** a full HiveMind install. The containers method is not covered: the images
  are built from their own Dockerfiles.

## 2026-12-16 — Rootless podman for the containers method

- New [`runtime-select.yml`](ansible/roles/ovos_containers/tasks/runtime-select.yml)
  (detect and choose, changes nothing on the host) and
  [`runtime.yml`](ansible/roles/ovos_containers/tasks/runtime.yml) (prepares podman),
  imported from [`main.yml`](ansible/roles/ovos_containers/tasks/main.yml) before install
  and uninstall, select `ovos_containers_runtime_selected`. `auto` (default) picks
  podman when `docker` is only a podman shim (`podman-docker`), or when there is no
  docker and podman is installed; a real Docker Engine keeps being used.
  `ovos_installer_container_runtime=docker|podman` forces it.
- For podman it checks `podman` and `docker compose version`, brings up the
  installer user's systemd instance (reusing `ovos_services` `systemd-user-runtime.yml`,
  lingering included), starts `podman.socket` and `podman-restart.service` as that
  user and sets `ovos_containers_docker_host` to the rootless socket.
- All 17 `community.docker` tasks take `docker_host`; the Docker group, user-add and
  `docker.service` steps in [`common.yml`](ansible/roles/ovos_containers/tasks/common.yml)
  are skipped for podman. This replaces the stop-early check from #694.
- Review feedback on #696: the uninstall looked for `/var/run/docker.sock` even under
  podman (now `ovos_containers_docker_socket_path` follows the runtime), and the
  container config was owned by uid 1000 whatever the user's uid. Under podman it now
  belongs to the installer user (`ovos_config_container_runtime_uid/gid`), and the
  runtime is selected before `ovos_config` runs
  ([`ovos_installer/tasks/main.yml`](ansible/roles/ovos_installer/tasks/main.yml)). The
  other half, mapping that user onto the image user (uid 1000), is the compose
  `userns_mode` in ovos-docker (OpenVoiceOS/ovos-docker#215). Measured with podman:
  plain `keep-id` cannot write a bind mount when the image user differs from the host
  user, `keep-id:uid=<image uid>,gid=<image gid>` can. Until that merges, a host uid
  other than 1000 still fails on podman.
- Docker Engine with a uid other than 1000: it cannot map the installer user onto the
  image user, and the audio socket (`/run/user/<uid>/pulse`, mode 0700) is out of reach
  of uid 1000, so `runtime-select.yml` warns (every profile but `server`; never on an
  uninstall). It first stopped the install, which broke the installer's own scenarios:
  they run as uid 1001 on Docker and only check that the services start. Stopping is
  `ovos_installer_container_docker_uid_strict=true`. Running the container as the host uid
  is not an option: measured on a built image, `/home/ovos` is mode 0700. CI: cases in
  `tests/bats/containers_runtime.bats`, and one on a real Docker Engine (skipped on a
  podman shim or uid 1000) showing uid 1000 cannot open another user's 0700 directory.
- bestouff's review of e01b38cac:
  - **Endpoint in other roles:** `ovos_config/tasks/speech.yml` ran `docker_container_exec`
    without `docker_host`, so local speech setup went to the default Docker socket and
    its suppressed failure fell back to public speech. It passes the endpoint now, and
    `containers_every_docker_module_task_uses_the_docker_host` scans every role.
  - **Restart at boot:** `podman-restart.service` of podman 4.3 to 5.7 starts only
    `restart-policy=always`; 5.8 uses `should-start-on-boot=true` (checked in upstream
    tags v4.3.1 to v5.8.0). The compose files use `unless-stopped`, so most hosts
    (Ubuntu 24.04 has 4.9, Debian 13 has 5.4) did not get the containers back. The unit
    is read after enabling it, a missing unit stops the install, and an older one gets a
    drop-in (`10-ovos-unless-stopped.conf`) with both filters. Measured on podman 5.8:
    `restart-policy=always` selects only the `always` container,
    `restart-policy=unless-stopped` the other. **Not run:** an actual reboot.
  - **OOM score:** the compose files give the message bus `oom_score_adj: -500`
    (`OVOS_MESSAGEBUS_OOM_SCORE_ADJ`, OpenVoiceOS/ovos-docker#215). The installer sets it
    to the score of the user's systemd manager under podman. **Not reproduced here:** on
    this laptop -500 works through the real `podman.socket` (manager score 100); the
    kernel rule that a process cannot go below its parent's is why it fails on his host.
  - **Bus binding:** `ovos_installer_messagebus_host` (env `OVOS_INSTALLER_MESSAGEBUS_HOST`)
    sets where the bus listens; the default is unchanged. `setup.sh` passes this and
    `OVOS_INSTALLER_CONTAINER_RUNTIME` only when set: before, there was no way to set the
    runtime from the wizard at all.
  - **Not done:** running the whole OVOS stack under a non-1000 uid with the companion
    mapping, a reboot without login, and an uninstall with unrelated containers around.
    That needs the real images and a host; the checks above are decisions and mechanisms.
- CodeRabbit's second review of #696 (all valid):
  - **Pinned ovos-docker has no mapping:** `v2.2.0` still has plain `keep-id`, and merging
    #215 does not move the pin. `podman-userns.yml` writes the mapping into the cloned
    compose files for podman (idempotent, any pin), and the clone may discard that edit
    on an update (`force`). Bump the pin once #215 is released.
  - **Uninstall without compose:** the compose front end is required on install only.
  - **`--check`:** the three version probes run in check mode (`check_mode: false`); a
    skipped probe reads as rc=0 with no output, which made a podman shim look like
    Docker. The podman endpoint is also set outside the mutating block.
  - **Forced Docker over a podman shim** stops with the reason instead of skipping the
    Docker setup and starting a `docker.service` that does not exist.
  - **Lingering** is checked on its own file (`/var/lib/systemd/linger/<user>`): a live
    bus does not prove it.
  - Tests in `containers_runtime.bats` for each, run against stand-in commands and
    fixtures. The `--check` one first passed for the wrong reason (the Docker uid warning
    contains the text `RUNTIME=podman`); removing the fix now fails it.
- CodeRabbit, third round on #696:
  - **Boot drop-in:** it started every `unless-stopped` container of the user's storage.
    It is limited to the stack's compose project now (measured on podman 5.8: with the
    label filter only the labelled container starts). It is removed when the vendor unit
    covers `unless-stopped` (podman 5.8) and on uninstall, and the decision reads the
    vendor text only (`systemctl --user cat` also prints our own drop-in). **Known
    limit:** podman before 5.8 has no "stopped by the user" mark, so a container of the
    stack stopped by hand starts again at boot there; 5.8 and later do not.
  - **Bus address:** only `0.0.0.0` and `127.0.0.1` are accepted, because the server
    composition probes `localhost:8181` and an address of its own would report a working
    bus as unhealthy.
  - The unset-settings test no longer inherits `OVOS_INSTALLER_*` from the environment.
- Verification: measured on this laptop (podman 5.8, compose 5.8) with a throwaway
  rootless API socket: `docker compose ps`, `docker_host_info` (with the uninstall's
  flags), `docker_compose_v2` up and down with the `x-podman` keys, and
  `docker_container_exec` all worked. The selection logic was run for six cases with
  stubbed command results. CI now runs that selection for real:
  [`tests/bats/containers_runtime.bats`](tests/bats/containers_runtime.bats) plays
  `runtime-select.yml` (and the fail-first check of `runtime.yml`) with stub `docker` and
  `podman` commands, 9 cases; breaking the shim detection makes two of them fail. New BATS cases, `ansible-lint`, and `--syntax-check` for
  containers/ovos and containers/server pass. **Not run:** the installer end to end
  on a podman host, and the ovos-docker stack itself under podman.

### Transparency Report

- **AI Model:** Claude Sonnet 5.5.
- **Actions Taken:** read the containers role, measured podman API compatibility,
  wrote `runtime.yml`, the `docker_host` plumbing and the tests.
- **Oversight:** the maintainer said the installer must use podman when the user has
  it; nothing was run on the reporting host.

## 2026-12-16 — Detect a podman-backed docker command

- [`install.yml`](ansible/roles/ovos_containers/tasks/install.yml) now fails early
  when `docker --version` mentions podman (`podman-docker`, or podman symlinked as
  `docker`). Those pass the existing CLI and Compose checks, so the Docker setup
  was skipped and the run failed later on the missing `docker` group and
  `docker.service`.
- Verification: new case in [`code_quality.bats`](tests/bats/code_quality.bats)
  (checks the detection and that it runs before the setup and `common.yml`); the
  detection expression was evaluated with `ansible-playbook` for a podman shim,
  Docker Engine and a missing command. `ansible-lint` on the role. No install was
  run on the reporting host.

### Transparency Report

- **AI Model:** Claude Sonnet 5.5.
- **Actions Taken:** added the detection and failure tasks and a BATS case.
- **Oversight:** the maintainer asked for this PR after the reporter's output
  showed the podman wrapper message; the installer was not run on that host.

## 2026-12-16 — Create the docker group in the containers role

- [`common.yml`](ansible/roles/ovos_containers/tasks/common.yml) now ensures the
  `ovos_containers_docker_group` group exists before adding the installer user. On
  a host where `docker` was already present, [`install.yml`](ansible/roles/ovos_containers/tasks/install.yml)
  skips the Docker setup and the run stopped with `Group docker does not exist`.
- Verification: new case in [`code_quality.bats`](tests/bats/code_quality.bats)
  (it fails without the change), `ansible-lint` on the role. No install was run
  on the reporting host.

### Transparency Report

- **AI Model:** Claude Sonnet 5.5.
- **Actions Taken:** read the containers role, added the group task and a BATS case.
- **Oversight:** the maintainer asked for this PR from a user's error output; the
  cause on that host is not confirmed.

## 2026-12-15 — elementary OS (issue #682)

- [`required_packages()`](utils/common.sh) matched `/etc/os-release` `ID` against a
  fixed list, so `elementary` hit "Operating system not supported." Added it to
  both Debian-family lists, to `OS_DISPLAY_NAMES` in
  [`render_telemetry_charts.py`](scripts/render_telemetry_charts.py) and to
  [`docs/supported-systems.md`](docs/supported-systems.md) (`>= 7`).
- Verification: two new cases in [`packages.bats`](tests/bats/packages.bats); the
  success case fails without the `common.sh` change, and all 37 cases pass.
  ShellCheck is clean. No install was run on elementary OS, and the `ID=elementary`
  value is assumed from the issue's error, not read from an `os-release`.

### Transparency Report

- **AI Model:** Claude Sonnet 5.5.
- **Actions Taken:** traced the unsupported-OS path, added the distro to the lists,
  the telemetry map and the docs, and wrote the BATS cases.
- **Oversight:** the maintainer asked for this PR; nothing was tested on a real
  elementary OS machine.

## 2026-12-15 — Require the user systemd bus for virtualenv installs

- [`systemd-user-runtime.yml`](ansible/roles/ovos_services/tasks/systemd-user-runtime.yml)
  waits up to `ovos_services_user_bus_wait_timeout` seconds for `/run/user/<uid>/bus`
  after starting `user@<uid>`.
- [`systemd.yml`](ansible/roles/ovos_services/tasks/systemd.yml) fails the install
  when the bus is still missing and `ovos_services_user_systemd_required` is true
  (virtualenv method and user scope). The container method and system scope only
  get the warning. `ovos_services_user_systemd_strict: false` downgrades the
  failure to the warning. Uninstall imports the runtime file but not the check.
- Includes the sound-handler guard and warning from the earlier 2026-12-15 entry.
- Review fixes: the probe, fact and warning moved to
  [`systemd-user-probe.yml`](ansible/roles/ovos_services/tasks/systemd-user-probe.yml),
  which [`install.yml`](ansible/roles/ovos_services/tasks/install.yml) also runs for
  the container method (probe only, no linger). Without it the sound handlers
  never saw the fact on container installs and always skipped. With
  `ovos_services_user_systemd_strict: false`, user-scope unit starts in
  [`systemd.yml`](ansible/roles/ovos_services/tasks/systemd.yml) are skipped when
  the bus is missing. The BATS assertion for the `required` default was corrected.
- Verification: `services_*` BATS tests (10) and `ansible-lint` pass; the
  `required` expression was evaluated with `ansible-playbook` for virtualenv,
  containers, system scope and unset method. No install was run.

### Transparency Report

- **AI Model:** Claude Sonnet 5.5.
- **Actions Taken:** added the wait, the failure task, two defaults and a BATS test.
- **Oversight:** the maintainer chose the separate PR and noted the reporting
  user plans the container method, which set the scope of the failure. The change
  is untested on a real host.

## 2026-12-15 — Sound handler without a user systemd bus

- Guard both blocks of [`block-sound.yml`](ansible/roles/ovos_services/handlers/block-sound.yml)
  with `ovos_services_user_systemd_available`, as the restart handlers already are.
  Reported failure: `Failed to connect to user scope bus` on a headless server
  where `user@<uid>.service` was inactive and lingering was off.
- [`systemd-user-runtime.yml`](ansible/roles/ovos_services/tasks/systemd-user-runtime.yml)
  registers the `enable-linger` result and prints a warning with the probe error
  and recovery commands when user systemd is unavailable. The steps stay
  non-fatal.
- Verification: `services_reload_systemd_user_handler_is_defensive_against_missing_user_systemd`
  in [`code_quality.bats`](tests/bats/code_quality.bats) now covers the guards and
  fails without the `block-sound.yml` change; the `services_*` BATS tests and
  `ansible-lint` pass. No install was run on a host without a user bus.

### Transparency Report

- **AI Model:** Claude Sonnet 5.5.
- **Actions Taken:** read the handlers and runtime tasks, added the guards and
  the warning task, extended the BATS test.
- **Oversight:** the maintainer reviewed the diagnosis from the user's
  `loginctl`/`systemctl` output; the fix itself is untested on a real host.

## 2026-10-09 — PR 666 review fixes

- Capture satellite credentials independently of Home Assistant/LLM setup and
  supply them explicitly to [`upload_wizard_logs()`](utils/common.sh).
- Reject oversized complete logs in [`bounded_log()`](scripts/sanitize_error_log.py)
  so truncation cannot expose private-key fragments; keep bounded reads and the
  original log. Add upload-level and Python regressions for this behavior.
- Give the private report file upload-local cleanup on normal return and
  INT/TERM/HUP. New [interruption regressions](tests/bats/error_report_cleanup.bats)
  fail against the previous revision and verify caller traps remain unchanged.
- Merge upstream `main` through `f062c0ab`, preserving terminal-specific symbols
  and the shared Ansible failure handler. Update [the reporting contract](docs/automation.md).
- Verification: **39 BATS passed; 42 pytest and 28 subtests passed**. ShellCheck,
  Ruff, Bash syntax and `git diff --check` passed. All uploads are stubbed.

### Transparency Report

- **AI Model:** GPT-6 (Codex).
- **Actions Taken:** reviewed GitHub feedback, fixed reporting code, added and ran
  regressions, resolved upstream conflicts and updated existing documentation.
- **Oversight:** user requested the review fixes; automated checks and independent
  agent review cover the changed paths. No physical-device install was run.

## 2026-10-08 — Automatic wizard failure reports

- Added explicit automatic report mode in [`on_error()`](utils/common.sh), retaining
  standalone consent. The uploader requires writable FD 3 and uses a filtered
  current-run log, at most 1.5 MB, over verified HTTPS without curlrc or redirects.
- [`setup.sh`](setup.sh) marks fresh logs and retains Home Assistant/LLM credential
  values only in shell locals for filtering after their exported forms are unset.
- Added [`sanitize_error_log.py`](scripts/sanitize_error_log.py), 26 Python cases
  and eight additional [handoff BATS cases](tests/bats/error_report.bats). Mocked
  network calls verify single upload, failure status, private temporary cleanup,
  no stale logs, no raw fallback and no terminal question in wizard mode.
- Verification: 55 BATS passes and one existing skip; 54 pytest passes and four
  subtests; ShellCheck, Bash syntax and whitespace checks pass. No real upload or
  installation was performed.

### Transparency Report

- **AI Model:** GPT-6 (Codex).
- **Actions Taken:** implemented automatic reporting and credential filtering,
  wrote and ran isolated regression checks, and updated the existing guides.
- **Oversight:** user explicitly requested automatic wizard uploads; automated
  checks and an independent AI code review were performed before the change.

## 2026-10-08 — Consented paste-URL handoff

- Added optional `report_upload_url()` in [`utils/common.sh`](utils/common.sh).
  The launcher opens FD 3; only a validated paste URL is written after consent.
  Closed or unwritable descriptors do not replace the installer failure status.
- [`setup.sh`](setup.sh) now routes Ansible failures through `on_error()`, closing
  its prior unconditional upload path. EOF in the consent prompt declines upload.
- [Eight new BATS tests](tests/bats/error_report.bats) check actual consent,
  report bytes, the Ansible failure branch, invalid URLs and absent/unwritable
  descriptors. The existing exit-code fixture now mocks curl instead of uploading.
- Verification: 53 BATS passed, one existing skip; 28 pytest and 4 subtests passed;
  changed-shell ShellCheck (excluding source-following notices) and diff checks
  passed. New tests stub uploads; no OVOS installation was run.

### Transparency Report

- **AI Model:** GPT-6 (Codex).
- **Actions Taken:** implemented the optional handoff, corrected consent handling,
  added isolated regressions, ran checks and updated existing documentation.
- **Oversight:** user requested the wizard error link; automated checks and AI
  review performed. Separate launcher/relay rollout is not claimed here.

## 2026-10-09 — Status symbols where the terminal draws them

The status arrow, warning sign and drink emoji came out as empty boxes on some
terminals. Rather than drop them everywhere,
[`set_status_marks()`](utils/common.sh) chooses once per run: `→`, `⚠` and the
drinks where the terminal can draw them, and `>` and `WARNING:` on the Linux
text console, dumb or serial terminals, and non-UTF-8 locales. The user's own
locale is captured in [setup](setup.sh) before the installer replaces it.
`OVOS_INSTALLER_ASCII=1` forces plain text, `=0` the symbols. Messages in
[common helpers](utils/common.sh), [speech detection](utils/speech.sh) and
[cancellation](tui/navigation.sh) use the chosen marks; the
[reboot ordering test](tests/bats/quality_setup.bats) follows the startup
message. Installer control flow is unchanged.

A shell cannot see the font, so a UTF-8 desktop terminal lacking a glyph still
shows a box; the override is the way out. The arrow is `→`, not `➤`: in kitty
over SSH to a Mark II `➤` was a square, and it is in almost no monospace font,
where `→` is in all of the common ones.

### Transparency Report

- **AI Model:** GPT-6 (Codex) first replaced the symbols with ASCII; Claude
  (Opus 5.5) brought them back behind the terminal check.
- **Oversight:** the user identified the rendering defect and asked to keep the
  emoji where possible. No physical-device installation was run.

## 2026-10-08 — PR 648 review fixes

- `first_working()` in [speech_setup.py](ansible/roles/ovos_config/files/speech_setup.py)
  now cleans newly created recognizer caches after timeout and unsuccessful
  probes, using the existing protection for caches present before the run.
- [Speech setup regressions](scripts/test_speech_setup.py) cover new/existing
  caches under both failure paths, public fallback and a same-model retry that
  succeeds. The new failure assertions were run against the old behavior first.
- Speech selection, summary and documentation now state that local speech has a
  public fallback. All 14 locale catalogs and their generated screens are updated.
- Added a [documentation index](docs/index.md) and the workspace-required
  maintenance references without changing runtime dependencies or installer pins.

### Verification

- Pytest: **28 passed, 4 subtests passed** for speech setup and bus checks.
- BATS: **99 passed, none skipped**, covering speech/Ansible integration,
  navigation, all 14 locales, real whiptail and dialog sizing.
- Real English and French speech screens checked at 80×24 and 90×32; disclosures,
  choices and navigation buttons remain visible.
- Repository-wide Ruff, ShellCheck on changed shell screens, offline contract
  checks, Markdown local links and diff whitespace checks pass.
- No real-device installer or model downloads were run locally.

### Transparency Report

- **AI Model:** GPT-6 (Codex).
- **Actions Taken:** reproduced review findings, changed cleanup and localized
  disclosure, added regression assertions, reviewed the diff, ran tests and wrote
  these maintenance notes.
- **Oversight:** user requested the fixes; automated and AI review were performed.
  No human translation sign-off or physical Raspberry Pi test is claimed.

## 2026-10-09 — Portable report fixture permissions

The mock `curl` in [error_report.bats](tests/bats/error_report.bats) now reads permissions with Python `os.stat()` and `stat.S_IMODE()` instead of GNU-only `stat -c`. Both macOS CI failures were empty fixture output, not changed production permissions. A regression disables shell `stat` and verifies both mode 0600 and 0644. All 25 focused report/error BATS tests and ten sanitizer pytest methods pass; ShellCheck and whitespace checks pass. Production files and installer pins are unchanged.

### Transparency Report

- AI model: GPT-6.
- Actions: inspected macOS CI logs, corrected the test fixture, added portable permission regression coverage and ran focused tests.
- Oversight: the coordinating agent authorized this scoped correction; no human code review or real upload was performed.

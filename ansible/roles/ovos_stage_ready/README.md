# ovos_stage_ready

Delays the `ready` boot stage of a hardware driver until OVOS or the HiveMind
satellite is ready. It writes the drop-in
`/etc/systemd/system/<unit>.d/ovos.conf` for each of `sj201-stage-ready.service`,
`mark1-stage-ready.service`, `aiy-stage-ready.service` and
`respeaker-stage-ready.service` that is installed. The uninstall removes the
drop-ins and the helper `/usr/local/sbin/ovos-wait-ready`.

## License

Apache 2

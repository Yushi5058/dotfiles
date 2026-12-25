# System maintenance

Automated upkeep, installed by chezmoi `run_onchange` scripts (system units
and `/usr/local/bin` helpers live under `scripts/`; `chezmoi apply` runs the
scripts with their own sudo prompt — `dot_etc` only stages `~/.etc`, see
AGENTS.md).

| Unit | Schedule | State |
|------|----------|-------|
| `weekly-upgrade.timer` | Fri 22:00 (±20 min) | system |
| `upgrade-remind.timer` | Fri 22:45, catch-up on next login | user |
| `pacman-cache-clean.timer` | daily (±1 h) | system |

## Weekly package upgrade

`weekly-upgrade.timer` runs `pacman -Syu` then AUR upgrades (`paru -Sua` as
the login user — makepkg refuses root). Design points:

- **`Persistent=false`**: a missed Friday (laptop off) is never run later at
  an arbitrary hour. Instead the user-level `upgrade-remind.timer`
  (`Persistent=true`) fires on the next session start with a critical
  `notify-send`: "update manually".
- **Suspend is different from power-off**: realtime timers elapse across
  suspend, so if the machine sleeps through 22:00, both the upgrade and the
  reminder fire on wake. The reminder waits up to 15 min for an in-flight
  run before judging, so a failure landing right after the check is still
  reported (success = journal line `all upgrades complete`).
- **DNS wait**: up to 300 s for 3 hosts before touching mirrors (avoids
  `core.db` failures right after wake).
- **`pacman-aur-install`**: sudoers-allowlisted root helper paru escalates
  through; only accepts `pacman -U` of locally built archives plus paru's
  keepalive probes (no-arg and `-v`).
- **Shutdown guard**: the service runs under
  `systemd-inhibit --what=shutdown --mode=block`, so a reboot/poweroff during
  an upgrade is refused instead of killing pacman mid-hook (2026-12-25: a
  reboot killed post-transaction hook 23/28, left a stale `db.lck`, and
  skipped the AUR half). Suspend is still allowed.
- **Stale lock recovery**: if `db.lck` exists with no `pacman` process and is
  older than 60 s, the script removes it and continues; otherwise it waits up
  to 15 min for an active transaction. Manual recovery after an interrupted
  upgrade: `sudo rm /var/lib/pacman/db.lck` only when no pacman is running,
  then `paru -Syu`.

```bash
journalctl -u weekly-upgrade.service          # last run
journalctl --user -u upgrade-remind.service   # reminder decisions
sudo systemctl start weekly-upgrade.service   # manual run
```

## Pacman download cache cleanup

pacman 7 unpacks downloads into `$cachedir/download-XXXXXX` as the alpm
sandbox user; an interrupted download strands the directory and
`pacman -Scc` cannot remove it (its sweep unlinks entries, `unlink(2)` on a
directory fails EISDIR). `pacman-cache-clean.timer` runs
`/usr/local/bin/pacman-cache-clean` daily:

- skips entirely while `/var/lib/pacman/db.lck` exists (transaction running);
- deletes empty leftovers older than 60 min;
- deletes any leftover older than 1 day (`rm -rf --`).

Both delete rules are mtime-guarded, so a fresh directory an active
transaction could own never matches even if the lock check races. The unit
runs sandboxed (`NoNewPrivileges`, `PrivateTmp`, `ProtectHome`).

## Bluetooth: manual connects only

`/etc/bluetooth/main.conf` (source `scripts/bluetooth/main.conf`) sets
`ReconnectAttempts=0`. BlueZ's default background service reconnect
(7 attempts × 1..64 s) raced manual connects: right after every suspend
resume the journal showed `reconnect_timeout() ... Device or resource
busy (16)` and bluetui surfaced `org.bluez.Error.Busy` for a device that
was not actually busy.

Tradeoff: earbuds do **not** auto-reconnect after link loss — connect them
in bluetui. Revert = restore `ReconnectAttempts=7` in the source and
`chezmoi apply` (the run_onchange script restarts bluetooth, dropping
active connections once).

## Wi-Fi autoconnect ownership

NetworkManager is the single autoconnect owner; iwd known-networks are set
`AutoConnect=false` — running both autoconnects raced each other (Dec 2026
retry storm, errors surfaced in impala). Details and the re-apply command
for networks added through impala directly:
[network.md — Autoconnect](network.md#autoconnect-nm-owns-it-iwd-does-not).
Manual impala connects are explicit and unaffected.

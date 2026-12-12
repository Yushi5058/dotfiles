# NextDNS — systemd-resolved (no client daemon)

DNS protection via **systemd-resolved** with NextDNS over TLS. No `nextdns` CLI/service installed.

## Configuration

`/etc/systemd/resolved.conf`:

```ini
[Resolve]
DNS=45.90.28.*#2f49ca.dns.nextdns.io
DNS=2a07:a8c0::*#2f49ca.dns.nextdns.io
DNS=45.90.30.*#2f49ca.dns.nextdns.io
DNS=2a07:a8c1::*#2f49ca.dns.nextdns.io
DNSOverTLS=yes
```

- Config ID: `2f49ca`
- IPv4: `45.90.28.*` / `45.90.30.*`
- IPv6: `2a07:a8c0::*` / `2a07:a8c1::*`
- Fallback: Quad9 (`9.9.9.9`) via systemd's built-in fallback list

## How it works

1. NetworkManager writes the stub resolver (`nameserver 127.0.0.53`) to `/etc/resolv.conf` (generated).
2. systemd-resolved forwards everything to the NextDNS DoT upstreams from `resolved.conf`.
3. `DNSOverTLS=yes` = opportunistic — plaintext only if the server refuses TLS.

Verify:

```bash
resolvectl status                     # Current DNS Server: 45.90.28.*#2f49ca.dns.nextdns.io
resolvectl query example.com
```

## Change config ID

Edit `DNS=` lines in `/etc/systemd/resolved.conf`, then:

```bash
sudo systemctl restart systemd-resolved
```


## Wi-Fi backend (NetworkManager + iwd)

Impala TUI requires NetworkManager to use `iwd` as the Wi-Fi backend:

`/etc/NetworkManager/conf.d/wifi_backend.conf`:

```ini
[device]
wifi.backend=iwd
```

Source lives at `dot_etc/NetworkManager/conf.d/wifi_backend.conf`. Chezmoi's
destination is `$HOME`, so that only stages `~/.etc/...` — the live file at
`/etc/NetworkManager/conf.d/wifi_backend.conf` was installed manually (content
identical). After editing the source, copy it over:

```bash
sudo install -Dm644 ~/.etc/NetworkManager/conf.d/wifi_backend.conf \
  /etc/NetworkManager/conf.d/wifi_backend.conf
sudo systemctl restart NetworkManager
```

### Autoconnect: NM owns it, iwd does not

If NetworkManager *and* iwd both autoconnect, they race each other (seen
Dec 2026: an `Activation: failed` retry storm interleaved with iwd
`connect-failed` events and aborted `connecting (auto)` attempts — both
TUIs surface the resulting errors). So NM profiles keep `autoconnect=yes`
while iwd known-networks are set `AutoConnect=false` (persisted by iwd in
its state dir `/var/lib/iwd/` as `.psk`/`.open`/`.8021x` — `AutoConnect` is
a documented `[Settings]` key there). Re-apply after adding a network
through impala directly — `<ssid-hex>` is the SSID hex-encoded and the
suffix is the network's security type (`_psk`, `_open`, `_8021x`), per
`iwd.network(5)`:

```bash
dbus-send --system --print-reply --dest=net.connman.iwd \
  /net/connman/iwd/<ssid-hex>_psk org.freedesktop.DBus.Properties.Set \
  string:net.connman.iwd.KnownNetwork string:AutoConnect variant:boolean:false
```

Revert with `variant:boolean:true`. Manual impala connects are explicit and
work either way.

## Notes

- NextDNS hostname (`#2f49ca.dns.nextdns.io`) is required for the TLS Server Name Indication (SNI) — without it DoT can't select the right NextDNS config.
- No per-connection DNS settings in NetworkManager — global `resolved.conf` covers all links.
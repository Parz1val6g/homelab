# Network redesign (planned)

## Problem

The ISP-provided cable router is the only network device, and the ISP periodically factory-resets
it remotely. Every reset wipes the configuration (DHCP reservations, port forwards, Wi-Fi settings),
and the router has **no configuration export/import**. It also has no NAT hairpin, no network-wide
ad-blocking, and no bridge mode in its UI.

## Goals

1. Network configuration lives on hardware I control and survives router resets.
2. Network-wide ad-blocking.
3. Automatic recovery after an ISP reset, and automatic failover if my gateway box goes down.
4. No changes required from the ISP.

## Design

```
Internet ─ ISP router (modem + Wi-Fi + phone line, DHCP off)
                │
        ┌───────┼──────────────┬──────────────┐
     Gateway PC (primary)   Raspberry Pi (backup)   Homelab server
     VIP 192.168.0.2        takes over the VIP       static IP, gw = router
```

| Role | Primary: gateway PC | Backup: Raspberry Pi |
|---|---|---|
| Virtual IP (keepalived/VRRP) | owns it | takes it over in ~3 s if the PC stops |
| Default gateway (IP forwarding + NAT) | ✅ | ✅ during failover |
| DNS + ad-blocking + split-horizon (AdGuard Home) | ✅ | ✅ (config synced) |
| DHCP with reservations (AdGuard Home) | ✅ | ✅ during failover |
| Router watchdog (re-applies settings after a reset) | ✅ | ✅ during failover |

- **Single-cable "router on a stick":** clients receive the virtual IP as their gateway and DNS server.
  Traffic goes client → router (Layer-2 switch/Wi-Fi) → gateway → router → internet. NAT on the gateway
  keeps the return path symmetric.
- **The homelab server keeps the ISP router as its gateway:** inbound port-forwarded traffic enters
  through the router, so replies must leave the same way (otherwise the router's connection tracking
  would break the flow). It uses the gateway only for DNS.
- **Router watchdog:** the router's web UI is driven by an XML API (`getter.xml`/`setter.xml` with
  numeric function IDs). I verified the IDs on this firmware: DHCP 105/106, port forwarding 121/122,
  Wi-Fi 300/301, WPS 309/310. The watchdog polls the DHCP state; if DHCP is back on, a reset happened,
  and it re-applies DHCP off, SSID and passphrase, port forwards 80/443, and WPS off.
- **Split-horizon DNS:** AdGuard rewrites `*.example.duckdns.org` to the server's LAN IP, which
  removes the need for per-device `hosts` entries (the router has no NAT hairpin).

## Failure modes

| Scenario | Outcome |
|---|---|
| Gateway PC down | Pi takes over the VIP in ~3 s, ad-blocking keeps working |
| ISP factory reset | Watchdog detects it and restores the settings automatically |
| Gateway PC + Pi down | Manual fallback: re-enable DHCP on the ISP router |
| Homelab down | Network unaffected |

## Constraints found during the survey

- 120 Mbps link → the gateway NIC must be gigabit. The Pi's NIC (100 Mbps on older models) is acceptable for failover only.
- No IPv6 from the ISP and DS-Lite disabled → no IPv6 bypass of the gateway.

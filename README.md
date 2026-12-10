# Homelab

Self-hosted server running my personal services — local AI, file storage, monitoring and
data-labelling tools — behind a single TLS reverse proxy with SSO and mandatory 2FA.
Everything is containerised, reachable from anywhere, and protected at the edge.

> Everything here mirrors the live server — except secrets, which are never committed (`.env.example` templates instead).
> Live at `https://jtmdev.duckdns.org` (login required).

## Highlights

- **Single entry point:** only ports 80/443 are forwarded; one reverse proxy terminates TLS for every subdomain.
- **SSO + 2FA everywhere:** [Authelia](https://www.authelia.com/) guards every app through nginx `auth_request` — apps with no auth of their own (file browser, LLM UI) are still protected.
- **Wildcard TLS** from Let's Encrypt via the DNS-01 challenge (acme.sh + DuckDNS API), auto-renewed by cron.
- **Defence in depth:** `DOCKER-USER` iptables policy (containers reachable only from LAN/VPN), CrowdSec IPS with community blocklists, brute-force limits in Authelia.
- **Remote admin without open ports:** SSH and internal UIs only over [Tailscale](https://tailscale.com/).
- **Reproducible stack:** one `docker-compose.yml`, fixed container IPs, `restart: always`.
- **Local AI on GPU:** Ollama + Open WebUI on an NVIDIA card; Meshroom photogrammetry web UI.
- **Low power:** the server is powered off when not needed and woken with Wake-on-LAN from an always-on Raspberry Pi.

## Architecture

```mermaid
flowchart LR
    U[User / Internet] -->|HTTPS 443| R[ISP router<br/>port-forward 80/443]
    R --> NPM

    subgraph Host[Ubuntu server · i7 · 16 GB · NVIDIA GPU]
        direction LR
        FW{{DOCKER-USER<br/>iptables + CrowdSec}}
        NPM[Nginx Proxy Manager<br/>TLS termination]
        AUTH[Authelia<br/>SSO + TOTP/WebAuthn]
        subgraph Apps[docker network 172.20.0.0/24]
            HP[Homepage]
            OW[Open WebUI]
            UK[Uptime Kuma]
            FB[File Browser]
            LS[Label Studio]
            ND[Netdata]
            MR[Meshroom Web]
            SMB[Samba]
        end
        OL[(Ollama · GPU)]
    end

    FW -.filters.- NPM
    NPM -->|auth_request| AUTH
    NPM --> Apps
    OW --> OL
    T[Tailscale clients] -->|SSH, admin UIs| Host
    PI[Raspberry Pi] -->|Wake-on-LAN| Host
    DD[DuckDNS] <-.IP update / DNS-01.- Host
```

**Request flow:** browser → router (80/443) → Nginx Proxy Manager → `auth_request` to Authelia →
if the session has passed 2FA, the request is proxied to the app's fixed container IP; otherwise
a 302 sends the user to the Authelia login.

## Services

| Service | Purpose | Notes |
|---|---|---|
| Nginx Proxy Manager | Reverse proxy, TLS | Only container exposed to the internet |
| Authelia | SSO, TOTP/WebAuthn 2FA | `default_policy: deny`, bcrypt passwords |
| Homepage | Dashboard | Static nginx page |
| Open WebUI + Ollama | Chat with local LLMs | Ollama runs on the host with the GPU |
| Uptime Kuma | Uptime checks & alerts | |
| File Browser + Samba | NAS: web + SMB access to the same folder | SMB is LAN/VPN only |
| Label Studio | Dataset annotation | |
| Netdata | Real-time host metrics | |
| Meshroom Web | Photogrammetry jobs on the GPU | Custom image (Flask) |

## Repository layout

```
compose/    docker-compose.yml + .env.example
authelia/   Authelia configuration (sanitised)
proxy/      nginx forward-auth snippet used on every proxy host
firewall/   DOCKER-USER iptables policy
scripts/    DDNS update, cert deploy, thermal alert, graceful shutdown
systemd/    Wake-on-LAN unit
docs/       system inventory, troubleshooting log, network redesign plan
CLAUDE.md   how this repo maps to the live server — guide for AI-assisted changes
```

The full inventory (hardware, host services, cron jobs, access, and where each file lives on the
server) is in [docs/system.md](docs/system.md).

## Security model

| Layer | Control |
|---|---|
| Network edge | Router forwards only 80/443; everything else (SSH, admin UIs, SMB) is LAN or Tailscale only |
| Container traffic | `DOCKER-USER` chain: inbound to containers only from LAN/Tailscale, plus 80/443 to the proxy; default DROP |
| Intrusion prevention | CrowdSec with the firewall bouncer and community blocklists (SSH, Linux, HTTP CVEs) |
| Application | Authelia `two_factor` policy on every subdomain, 3 attempts → 10 min ban |
| Transport | Wildcard + apex Let's Encrypt certificates, HTTP → HTTPS redirect |
| Secrets | Kept out of git: `.env`, `/etc/homelab.env` (root-only) |

## Problems I solved

Real incidents and design fixes are written up in [docs/troubleshooting.md](docs/troubleshooting.md):
symptom → root cause → fix. Examples:

- Authelia crashing with OOM → argon2id memory cost vs. a low-RAM host → switched to bcrypt.
- Reverse proxy pointing at the wrong containers after reboots → dynamic Docker IPs → compose with a fixed-IP network.
- Services silently down for two weeks → `restart: unless-stopped` + a shutdown script that runs `docker stop`.
- Containers with no internet → `DOCKER-USER` default DROP also caught container egress.
- Wildcard certificate issuance stuck in a loop → DuckDNS holds only one TXT record.

## Roadmap

- [ ] Network redesign: the server PC as DNS/DHCP gateway with ad-blocking, a Raspberry Pi as automatic
      failover (VRRP), and automatic re-application of ISP-router settings after factory resets —
      see [docs/network-plan.md](docs/network-plan.md).
- [ ] Split-horizon DNS so LAN clients reach services directly (the ISP router has no NAT hairpin).
- [ ] Wake-on-LAN endpoint behind Authelia to boot the server from outside.
- [ ] SMTP for Authelia notifications.

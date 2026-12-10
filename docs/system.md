# System inventory

The complete picture of the server and everything around it. All values are real except
secrets, which are never committed (see [Secrets](#secrets)).

## Hardware & OS

| Item | Value |
|---|---|
| CPU | Intel Core i7-11700K (8C/16T) |
| RAM | 16 GB |
| GPU | NVIDIA GeForce RTX 3060, 12 GB (Ollama, Meshroom) |
| Disk | Samsung 980 NVMe 1 TB, LVM (`ubuntu-vg/ubuntu-lv`) |
| OS | Ubuntu 24.04 LTS, kernel 6.8 |
| Container runtime | Docker 29 + Compose plugin, NVIDIA Container Toolkit |
| NIC | `enp4s0`, 1 Gbit, Wake-on-LAN enabled (`systemd/wol.service`) |

## Network

| Item | Value |
|---|---|
| ISP | Cable (DOCSIS 3.0), 120 Mbps, IPv4 only (no IPv6, DS-Lite off) |
| Router | ISP cable gateway, Compal/CBN CH7467 — LAN `192.168.0.0/24`, gateway `.1`; no NAT hairpin, no config export |
| Server LAN IP | `192.168.0.16` (DHCP reservation on the router) |
| Port forwards | TCP 80, 443 → server |
| Public name | `jtmdev.duckdns.org` + `*.jtmdev.duckdns.org` (DuckDNS, updated every 5 min) |
| VPN | Tailscale (server, laptop, phones, Raspberry Pi) |
| Raspberry Pi | `192.168.0.20`, always on, sends Wake-on-LAN to the server |
| Docker network | `homelab` bridge `172.20.0.0/24`, gateway/host `172.20.0.1` |

## Containers (`compose/docker-compose.yml`)

All use `restart: always` and a fixed IP.

| Container | IP | Port | Subdomain | Auth |
|---|---|---|---|---|
| nginx-proxy-manager | 172.20.0.2 | 80/443 (public), 81 (admin) | `npm.` | Authelia |
| authelia | 172.20.0.3 | 9091 | `auth.` | — (is the login) |
| homepage | 172.20.0.4 | 80 | apex | Authelia |
| open-webui | 172.20.0.5 | 8080 | `ai.` | Authelia |
| uptime-kuma | 172.20.0.6 | 3001 | `uptime.` | Authelia |
| label-studio | 172.20.0.7 | 8080 (proxied via host `172.20.0.1:8080`) | `labels.` | Authelia |
| file-manager | 172.20.0.8 | 80 | `files.` | Authelia |
| samba-server | 172.20.0.9 | 445 | — (LAN/VPN only) | SMB user |
| netdata | 172.20.0.10 | 19999 | `netdata.` | Authelia |
| meshroom-web | 172.20.0.11 | 8090 | `meshroom.` | Authelia |

Every proxy host uses the forward-auth snippet in `proxy/authelia-forward-auth.conf`.
TLS: custom certificates `npm-1` (wildcard) and `npm-2` (apex), issued by acme.sh.

## Host services (systemd, outside Docker)

| Service | Role |
|---|---|
| `ollama` | LLM runtime on the GPU, listens on the host (reached by Open WebUI at `172.20.0.1:11434`). Models: llama3.1 8B, llama3.2-vision, qwen2.5-coder 14B, llama3, nomic-embed-text |
| `crowdsec` + `crowdsec-firewall-bouncer` | IPS; collections: linux, sshd, nginx, http-cve, base-http-scenarios, whitelist-good-actors |
| `fail2ban` | SSH brute-force protection |
| `tailscaled` | VPN for remote admin |
| `netfilter-persistent` | Restores iptables rules (`/etc/iptables/rules.v4`) at boot |
| `nvidia-persistenced` | Keeps the GPU initialised |
| `smartmontools`, `thermald`, `vnstat` | Disk health, thermal control, traffic stats |
| `wol` | Re-enables Wake-on-LAN on every boot |

## Scheduled jobs

| Where | Schedule | Job |
|---|---|---|
| root crontab | every 5 min | `scripts/duckdns-update.sh` → `/usr/local/bin/duckdns-update.sh` |
| root crontab | every 5 min | `scripts/temp-alert.sh` (Telegram alert above 80 °C) |
| user crontab | 00:37, 06:37, 12:37, 18:37 | `acme.sh --cron` (certificate renewal; `deploy-cert-npm.sh` copies the certs into NPM) |

## Firewall

- `DOCKER-USER` chain: see `firewall/docker-user.rules` (persisted in `/etc/iptables/rules.v4`).
- UFW is **not installed**; leftover `ufw-*` chains still exist in the saved ruleset. `INPUT` policy is ACCEPT.
  Host-level exposure is limited by the router (only 80/443 forwarded, both to Docker), CrowdSec and fail2ban.

## Repo file → server path

| Repo | On the server |
|---|---|
| `compose/docker-compose.yml` | `~/docker-compose.yml` |
| `authelia/configuration.example.yml` | `~/authelia/config/configuration.yml` (+ `users_database.yml`, `db.sqlite3`) |
| `proxy/authelia-forward-auth.conf` | NPM UI → proxy host → Advanced; files in `~/nginx-proxy-manager/data/nginx/proxy_host/*.conf` |
| `firewall/docker-user.rules` | `/etc/iptables/rules.v4` (DOCKER-USER section) |
| `scripts/duckdns-update.sh` | `/usr/local/bin/duckdns-update.sh` |
| `scripts/off.sh` | `/usr/local/bin/off` (run as `sudo off`) |
| `scripts/temp-alert.sh` | `~/alerta_temp.sh` |
| `scripts/deploy-cert-npm.sh` | `~/deploy-cert-npm.sh` |
| `systemd/wol.service` | `/etc/systemd/system/wol.service` |
| — | Homepage files: `~/custom-homepage/` · NAS data: `~/nas-data/` · Meshroom image source: `~/meshroom-web/` |

**Known drift (pending):** on the server, `docker-compose.yml` still has the Samba password inline, the
DuckDNS and Telegram scripts still have their tokens inline, and the edge services still show
`restart: unless-stopped` in the compose file (the running containers were switched to `always` with
`docker update`). The versions in this repo are the target state; migrate the server to match.

## Operational gotchas

- **Power button:** a short press while the system is running = clean poweroff (logind). Press once to boot, then wait.
- **Shutdown script** stops all containers; that's safe only because everything is `restart: always`.
- **Open WebUI** takes several minutes to report healthy after boot.
- **Authelia** must stay on bcrypt (argon2id OOM'd it in the past) and on the legacy `/api/verify` endpoint.
- **DuckDNS** holds one TXT record: issue the wildcard and apex certificates separately.
- **No NAT hairpin** on the router: from the LAN, the public names only work with local DNS overrides
  (currently `hosts` entries; split-horizon DNS is planned in `docs/network-plan.md`).
- **The server is often powered off.** Check that it's reachable before debugging a "broken" service.

## Access

| Item | Value |
|---|---|
| Admin user | `joeltm` (passwordless `sudo -n`) — `~` in this doc means `/home/joeltm` |
| SSH (LAN) | `ssh -i ~/.ssh/homelab_key joeltm@192.168.0.16` |
| SSH (remote) | same key via Tailscale: `joeltm@100.118.62.128` |
| Admin UIs | NPM `https://npm.jtmdev.duckdns.org`, Authelia `https://auth.jtmdev.duckdns.org` |
| Reading Authelia one-time codes (no SMTP yet) | `sudo tail -20 ~/authelia/config/notifications.txt` |

SSH is not exposed to the internet; it is reachable only from the LAN or Tailscale and requires the private key.

## Secrets

Never in git. They live in:

| Secret | Where |
|---|---|
| Samba password | `.env` next to `~/docker-compose.yml` (template: `compose/.env.example`) |
| DuckDNS token, Telegram bot token/chat id | `/etc/homelab.env`, root-only (template: `scripts/homelab.env.example`) |
| Authelia JWT/session/storage keys, users DB | `~/authelia/config/` on the server |
| Admin's local copy of all of the above | `secrets.md` on the admin's workstation (gitignored) |

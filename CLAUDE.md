# CLAUDE.md

Guide for AI assistants (Claude Code) working on this homelab. This repo is the **single source of
truth** for the whole system and mirrors the live server, except secrets.

## Read first

| Need | File |
|---|---|
| Full inventory: hardware, network, containers, host services, cron, access, repo file → server path map | `docs/system.md` |
| Architecture and security model | `README.md` |
| Past incidents and root causes (check before diagnosing) | `docs/troubleshooting.md` |
| Planned network redesign (gateway PC, Pi failover, ISP-router watchdog) | `docs/network-plan.md` |
| Containers | `compose/docker-compose.yml` |

## Working on the server

- SSH: `ssh -i ~/.ssh/homelab_key joeltm@192.168.0.16` (LAN) or `joeltm@100.118.62.128` (Tailscale).
  Run remote commands inline: `ssh -i ~/.ssh/homelab_key joeltm@192.168.0.16 "docker ps"`.
- The server is **often powered off**. Ping first; if unreachable, ask the user to power it on.
  Unreachable ≠ broken.
- Passwordless `sudo -n` works for `joeltm`.
- Inspect read-only first: `docker ps`, `docker inspect`, `journalctl -b -1`, `sudo iptables -L DOCKER-USER -v -n`.
- Secrets are not in this repo. If a task needs one, read it on the server (see "Secrets" in
  `docs/system.md`) or ask the user. Never print secrets in chat or commit them.

## Rules for changes

1. **Repo and server must match.** Any change on the server → update the matching file here
   (table "Repo file → server path" in `docs/system.md`), and vice versa. Commit and push.
2. **Never commit secrets.** Use `${VARS}` + `.env.example` / `scripts/homelab.env.example`.
   Before committing, grep the diff for tokens, passwords and keys.
3. **Back up and validate before applying system config:**
   `cp file file.bak-YYYYMMDD`, then `iptables-restore --test`, `docker compose config`, `nginx -t`.
4. **New container:** fixed IP in `172.20.0.0/24`, `restart: always`, NPM proxy host with the forward-auth
   snippet from `proxy/authelia-forward-auth.conf`, then update the tables in `docs/system.md` and `README.md`.
5. **Public exposure only through the reverse proxy.** Never add router port forwards; containers are
   DROP-by-default in `DOCKER-USER`.
6. **Real incident fixed → add it to `docs/troubleshooting.md`** (symptom → root cause → fix → lesson).
7. **Ask before disruptive actions:** restarting NPM/Authelia, firewall changes, rotating secrets, rebooting,
   touching the ISP router.

## Conventions

- Bash scripts: `set -euo pipefail`; cron scripts read secrets from `/etc/homelab.env` (root, chmod 600).
- LF line endings (`.gitattributes`).
- Docs and commits in English; commit messages explain *why*.

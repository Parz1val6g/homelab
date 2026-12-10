# Troubleshooting log

Incidents on this server, written as symptom → root cause → fix → lesson.

---

## 1. Authelia container keeps crashing

**Symptom:** Authelia restarted in a loop right after a login attempt.

**Root cause:** the default password hash, argon2id, is configured to use 64 MB of memory per hash.
The host had only ~240 MB free at the time, so the process was OOM-killed.

**Fix:** switched to `bcrypt` with cost 12 (≈1 MB per hash) and re-hashed the user's password.

**Lesson:** a password hash's memory cost is a capacity-planning input, not just a security setting.

---

## 2. Forward-auth returns "url lookup failed"

**Symptom:** with Authelia's newer `/api/authz/forward-auth` endpoint, every protected subdomain failed.

**Root cause:** the new endpoint could not resolve the original request URL from the headers this
Nginx Proxy Manager setup sends.

**Fix:** used the legacy `/api/verify` endpoint, which reads `X-Original-URL`
(see [proxy/authelia-forward-auth.conf](../proxy/authelia-forward-auth.conf)).

---

## 3. Reverse proxy sends traffic to the wrong app after a reboot

**Symptom:** after reboots, subdomains sometimes showed a different service or a 502.

**Root cause:** containers were on Docker's default bridge, where IPs are assigned in start order.
Proxy hosts pointed at hard-coded IPs, which changed whenever containers started in a different order.

**Fix:** migrated everything to [docker-compose](../compose/docker-compose.yml) with a dedicated
`172.20.0.0/24` network and a fixed `ipv4_address` per service, then rewrote the proxy configs
with a one-off migration script.

---

## 4. Wildcard certificate issuance loops forever

**Symptom:** `acme.sh` requesting `example.duckdns.org` and `*.example.duckdns.org` together never finished.

**Root cause:** both names need a `_acme-challenge` TXT record at the same time,
but DuckDNS stores only **one** TXT record per domain — each one overwrote the other.

**Fix:** issued the wildcard and the apex certificates as two separate orders, each deployed to its
own custom SSL slot in the proxy ([scripts/deploy-cert-npm.sh](../scripts/deploy-cert-npm.sh)).

---

## 5. Public sites down for two weeks without anyone noticing

**Symptom:** the dashboard, SSO and reverse proxy were all stopped; other containers were running.

**Root cause:** the shutdown script runs `docker stop` on every container before powering off.
The edge services had `restart: unless-stopped`, which means *"don't restart if someone stopped me"* —
so they stayed down after the next boot. Services with `restart: always` came back.

**Fix:** set `restart: always` on everything. The script stops containers cleanly, and Docker
brings them all back on boot.

**Lesson:** `unless-stopped` and "stop everything, then shut down" don't mix. Also: external
uptime monitoring would have caught this in minutes (Uptime Kuma runs on the same host, so it went down too).

---

## 6. Containers have no internet access

**Symptom:** containers could not reach any external host (`curl` returned `000`), and the
`DOCKER-USER` DROP counter kept growing.

**Root cause:** the `DOCKER-USER` chain allowed established traffic, the LAN and Tailscale, then dropped
everything else. Connections **started by containers** (source `172.20.0.x`) are new, not established,
and didn't match the LAN rule, so they were dropped. The same policy would also have dropped new
inbound connections from the internet to the reverse proxy.

**Fix:** added two explicit rules before the DROP
([firewall/docker-user.rules](../firewall/docker-user.rules)):
container egress (`-s 172.16.0.0/12 -o enp4s0`) and internet → proxy on 80/443
(`-d 172.20.0.2 --dports 80,443`, matched after DNAT). Persisted with `netfilter-persistent`.

**Lesson:** when writing a default-deny policy for Docker, list both directions explicitly, and watch
the rule's packet counters to confirm what is actually being dropped.

---

## 7. "The server turns itself off right after booting"

**Symptom:** after a planned shutdown, the server seemed to switch itself off a few seconds after being powered on.

**Root cause:** the journal showed `systemd-logind: Power key pressed short → Powering off`
22 seconds after boot. The power button had been pressed a second time while the system was
already booting, and logind's default `HandlePowerKey=poweroff` did a clean shutdown.

**Fix:** none needed. Logs first, hardware theories later.

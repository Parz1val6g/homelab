#!/bin/bash
# Dynamic DNS: push the current public IP to DuckDNS. Runs from root's cron every 5 min:
#   */5 * * * * /usr/local/bin/duckdns-update.sh
# Reads DUCKDNS_DOMAIN and DUCKDNS_TOKEN from /etc/homelab.env (chmod 600).
set -euo pipefail
source /etc/homelab.env

IP=$(curl -s https://api.ipify.org)
RESULT=$(curl -s "https://www.duckdns.org/update?domains=${DUCKDNS_DOMAIN}&token=${DUCKDNS_TOKEN}&ip=${IP}")
echo "$(date '+%Y-%m-%d %H:%M:%S') IP=$IP RESULT=$RESULT" >> /var/log/duckdns-update.log

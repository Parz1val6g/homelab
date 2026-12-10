#!/bin/bash
# CPU thermal alert via Telegram. Cron: */5 * * * * /path/to/temp-alert.sh
# Reads TELEGRAM_TOKEN and TELEGRAM_CHAT_ID from /etc/homelab.env (chmod 600).
set -euo pipefail
source /etc/homelab.env
LIMIT=80   # °C

TEMP=$(sensors | grep "Package id 0" | awk '{print $4}' | tr -d '+°C' | cut -d. -f1)

if [ "$TEMP" -gt "$LIMIT" ]; then
    MSG="🔥 THERMAL ALERT [$(date +%H:%M:%S)] | homelab CPU at ${TEMP}ºC"
    curl -s -X POST "https://api.telegram.org/bot${TELEGRAM_TOKEN}/sendMessage" \
        -d chat_id="$TELEGRAM_CHAT_ID" -d text="$MSG"
fi

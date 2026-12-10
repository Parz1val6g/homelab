#!/bin/bash
# Copy acme.sh certificates into Nginx Proxy Manager's custom SSL slots and reload.
# Certs are issued by acme.sh with the DuckDNS DNS-01 challenge:
#   npm-1 = wildcard *.DOMAIN, npm-2 = apex DOMAIN
# (DuckDNS only holds one TXT record at a time, so they're issued separately.)
set -euo pipefail
DOMAIN="${DOMAIN:?set DOMAIN, e.g. example.duckdns.org}"
ACME="$HOME/.acme.sh"

docker cp "$ACME/*.${DOMAIN}_ecc/fullchain.cer"      nginx-proxy-manager:/data/custom_ssl/npm-1/fullchain.pem
docker cp "$ACME/*.${DOMAIN}_ecc/*.${DOMAIN}.key"    nginx-proxy-manager:/data/custom_ssl/npm-1/privkey.pem
docker cp "$ACME/${DOMAIN}_ecc/fullchain.cer"        nginx-proxy-manager:/data/custom_ssl/npm-2/fullchain.pem
docker cp "$ACME/${DOMAIN}_ecc/${DOMAIN}.key"        nginx-proxy-manager:/data/custom_ssl/npm-2/privkey.pem
docker exec nginx-proxy-manager nginx -s reload
echo "$(date) certs deployed to NPM" >> "$HOME/cert-deploy.log"

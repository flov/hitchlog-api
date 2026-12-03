#!/bin/sh
# Append the api.hitchlog.com site to the host Caddyfile and reload.
# Run as root: sudo sh deploy/install-caddy-site.sh
set -eu
snippet=$(CDPATH= cd -- "$(dirname "$0")" && pwd)/api.hitchlog.com.caddy
caddyfile=/etc/caddy/Caddyfile
if grep -q '^api\.hitchlog\.com {' "$caddyfile"; then
  echo "api.hitchlog.com already in $caddyfile"
else
  printf '\n' >> "$caddyfile"
  cat "$snippet" >> "$caddyfile"
fi
caddy validate --config "$caddyfile"
systemctl reload caddy
echo "caddy reloaded"

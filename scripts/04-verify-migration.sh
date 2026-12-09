#!/usr/bin/env bash
set -euo pipefail

# Phase 4: Read-only post-cutover verification for mediaserver (192.168.0.71).
# Checks container health, `arrstack` DNS, Surfshark VPN egress, hardlink capability,
# and verifies no legacy /mnt/DATA/Media or /path/to/data mounts remain.

echo "==> 1. Container status check"
docker ps -a --format 'table {{.Names}}\t{{.Status}}\t{{.Networks}}'

echo ""
echo "==> 2. Checking for non-running containers in stacks"
NON_RUNNING="$(docker ps -a --filter 'status=exited' --filter 'status=created' --filter 'status=restarting' --format '{{.Names}} ({{.Status}})')"
if [[ -n "$NON_RUNNING" ]]; then
  echo "WARNING: Non-running containers detected:"
  echo "$NON_RUNNING"
else
  echo "OK: All containers are running."
fi

echo ""
echo "==> 3. Checking internal DNS on 'arrstack' network"
if docker inspect radarr >/dev/null 2>&1; then
  for target in prowlarr sonarr lidarr jellyfin qbittorrent gluetun; do
    if docker exec radarr getent hosts "$target" >/dev/null 2>&1; then
      echo "    OK: radarr resolves '$target'"
    else
      echo "    FAIL: radarr cannot resolve '$target'"
    fi
  done
else
  echo "    SKIP: radarr container not running"
fi

echo ""
echo "==> 4. Checking Surfshark VPN egress IP (gluetun vs host)"
HOST_IP="$(curl -fsS --max-time 5 https://ipinfo.io/ip || echo 'unknown')"
if docker inspect gluetun >/dev/null 2>&1; then
  VPN_IP="$(docker exec gluetun wget -qO- https://ipinfo.io/ip 2>/dev/null || echo 'unknown')"
  echo "    Host WAN IP : $HOST_IP"
  echo "    Gluetun IP  : $VPN_IP"
  if [[ "$VPN_IP" != "unknown" && "$VPN_IP" != "$HOST_IP" ]]; then
    echo "    OK: Gluetun egress differs from host WAN IP."
  else
    echo "    WARNING: Verify Gluetun Surfshark tunnel status (docker logs gluetun)."
  fi
else
  echo "    SKIP: gluetun not running"
fi

echo ""
echo "==> 5. Checking hardlink / same-filesystem alignment (/DATA/Downloads vs /DATA/Media)"
if [[ -d /DATA/Downloads && -d /DATA/Media ]]; then
  DEV_DL="$(stat -c '%d' /DATA/Downloads)"
  DEV_MEDIA="$(stat -c '%d' /DATA/Media)"
  echo "    /DATA/Downloads device ID : $DEV_DL"
  echo "    /DATA/Media device ID     : $DEV_MEDIA"
  if [[ "$DEV_DL" == "$DEV_MEDIA" ]]; then
    echo "    OK: Same filesystem — hardlinks and atomic moves will work."
  else
    echo "    WARNING: Different device IDs — hardlinks will not work across these paths."
  fi
fi

echo ""
echo "==> 6. Checking for leftover legacy mounts (/mnt/DATA/Media or /path/to/)"
LEGACY_MOUNTS="$(docker inspect -f '{{.Name}}: {{range .Mounts}}{{.Source}} {{end}}' $(docker ps -q) 2>/dev/null | grep -E '/mnt/DATA/Media|/path/to/' || true)"
if [[ -n "$LEGACY_MOUNTS" ]]; then
  echo "WARNING: Containers still referencing legacy paths:"
  echo "$LEGACY_MOUNTS"
else
  echo "OK: Zero containers reference /mnt/DATA/Media or /path/to/*."
fi

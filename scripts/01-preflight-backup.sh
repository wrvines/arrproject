#!/usr/bin/env bash
set -euo pipefail

# Phase 1: Snapshot existing configs, CasaOS definitions, placeholder paths, and
# anonymous Docker volumes before migrating containers to /opt/stacks.

STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP_ROOT="${BACKUP_ROOT:-/DATA/backup/casaos-migration-$STAMP}"

echo "==> Creating backup directory: $BACKUP_ROOT"
mkdir -p "$BACKUP_ROOT/volumes"

if [[ -d /DATA/AppData ]]; then
  echo "==> Backing up /DATA/AppData..."
  tar -czf "$BACKUP_ROOT/appdata.tar.gz" -C /DATA AppData
fi

if [[ -d /var/lib/casaos/apps ]]; then
  echo "==> Backing up /var/lib/casaos/apps..."
  tar -czf "$BACKUP_ROOT/casaos-apps.tar.gz" -C /var/lib/casaos apps
fi

if [[ -d /path/to/data ]]; then
  echo "==> Backing up /path/to/data (Navidrome)..."
  tar -czf "$BACKUP_ROOT/navidrome-path-to-data.tar.gz" -C /path/to data
fi

echo "==> Exporting anonymous volumes from flaresolverr, cloudflared, immich-server, immich-redis (if present)..."
for cname in flaresolverr cloudflared immich-server immich-redis; do
  if docker inspect "$cname" >/dev/null 2>&1; then
    vols="$(docker inspect -f '{{range .Mounts}}{{if eq .Type "volume"}}{{.Name}}:{{.Destination}} {{end}}{{end}}' "$cname")"
    for entry in $vols; do
      vname="${entry%%:*}"
      vdest="${entry#*:}"
      safe_dest="$(echo "$vdest" | tr '/' '_')"
      echo "    - $cname ($vdest -> volume $vname)"
      docker run --rm -v "$vname:/src:ro" -v "$BACKUP_ROOT/volumes:/dst" alpine:3.20 \
        tar -czf "/dst/${cname}${safe_dest}.tar.gz" -C /src .
    done
  fi
done

echo "==> Backup complete: $BACKUP_ROOT"

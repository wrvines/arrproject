#!/usr/bin/env bash
set -euo pipefail

# Phase 3: Validate Compose configs, ensure shared `arrstack` network exists,
# and deploy infra-stack -> apps-stack -> arr-stack from /opt/stacks.

STACKS_DIR="${STACKS_DIR:-/opt/stacks}"
STACKS=(infra-stack apps-stack arr-stack)

echo "==> Checking Docker network 'arrstack'"
if ! docker network inspect arrstack >/dev/null 2>&1; then
  docker network create arrstack
  echo "    Created Docker network 'arrstack'"
fi

echo "==> Validating .env and compose.yml for all stacks in $STACKS_DIR"
for stack in "${STACKS[@]}"; do
  dir="$STACKS_DIR/$stack"
  if [[ ! -f "$dir/.env" ]]; then
    echo "ERROR: Missing $dir/.env (copy from $dir/.env.example and fill in secrets)" >&2
    exit 1
  fi
  docker compose -f "$dir/compose.yml" --env-file "$dir/.env" config -q
  echo "    OK: $stack"
done

if [[ ! -f /DATA/AppData/slusk/config/config.toml ]]; then
  echo "WARNING: /DATA/AppData/slusk/config/config.toml not found."
  echo "         Copy $STACKS_DIR/arr-stack/slusk/config.toml.example there before starting slusk."
fi

echo "==> Deploying stacks..."
for stack in "${STACKS[@]}"; do
  dir="$STACKS_DIR/$stack"
  echo "--> Starting $stack"
  docker compose -f "$dir/compose.yml" --env-file "$dir/.env" up -d
done

echo "==> Removing dead CasaOS-era containers (if present)"
for dead in Lazylibrarian dispatcharr dispatcharr-old threadfin; do
  if docker inspect "$dead" >/dev/null 2>&1; then
    docker rm "$dead" && echo "    Removed $dead"
  fi
done

echo "==> Done. Check status with: docker ps --format 'table {{.Names}}\t{{.Status}}\t{{.Networks}}'"

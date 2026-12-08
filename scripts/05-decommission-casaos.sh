#!/usr/bin/env bash
set -euo pipefail

# Phase 5: Stop and disable CasaOS systemd services once all stacks in /opt/stacks
# are verified and running cleanly. Does NOT touch /DATA.
#
# Usage:
#   ./scripts/05-decommission-casaos.sh            # Dry-run preview
#   ./scripts/05-decommission-casaos.sh --confirm  # Stop & disable CasaOS services

CONFIRM=0
if [[ "${1:-}" == "--confirm" ]]; then
  CONFIRM=1
fi

CASAOS_SERVICES=(
  casaos
  casaos-gateway
  casaos-app-management
  casaos-local-storage
  casaos-message-bus
  casaos-user-service
)

if [[ "$CONFIRM" -eq 0 ]]; then
  echo "==> DRY-RUN: Pass --confirm to stop and disable these systemd units:"
  printf '    - %s\n' "${CASAOS_SERVICES[@]}"
  echo ""
  echo "Run ./scripts/04-verify-migration.sh first to confirm all Compose stacks are healthy."
  exit 0
fi

echo "==> Checking that Compose stacks are active before disabling CasaOS..."
for stack in infra-stack apps-stack arr-stack; do
  if ! docker compose -f "/opt/stacks/$stack/compose.yml" --env-file "/opt/stacks/$stack/.env" ps --status running -q | grep -q .; then
    echo "ERROR: $stack has no running containers. Aborting CasaOS decommission." >&2
    exit 1
  fi
done

echo "==> Stopping and disabling CasaOS systemd services..."
for svc in "${CASAOS_SERVICES[@]}"; do
  if systemctl list-unit-files | grep -q "^${svc}\.service"; then
    sudo systemctl stop "$svc" || true
    sudo systemctl disable "$svc" || true
    echo "    Disabled $svc"
  fi
done

echo "==> CasaOS services stopped and disabled."
echo "    Optional manual uninstall (only after verifying a reboot):"
echo "      casaos-uninstall"

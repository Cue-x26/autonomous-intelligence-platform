#!/usr/bin/env bash
# External VPS Healthcheck Script (suitable for cron / Uptime Kuma / systemd timer)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/.env"

# 1. Check n8n healthz endpoint
curl -fsS --max-time 10 http://127.0.0.1:5678/healthz >/dev/null

# 2. Check PostgreSQL readiness & latest fresh health snapshot (must be <= 30m old)
ROW=$(docker exec aip_postgres psql -U "${POSTGRES_ADMIN_USER:-aip_admin}" -d "${POSTGRES_DB:-aip_intelligence}" -tAc \
  "SELECT COALESCE((SELECT overall_status || '|' || CASE WHEN checked_at >= NOW() - INTERVAL '30 minutes' THEN 'fresh' ELSE 'stale' END FROM system_health ORDER BY checked_at DESC LIMIT 1), 'no_snapshot|stale');")

STATUS="${ROW%%|*}"
FRESHNESS="${ROW##*|}"

echo "n8n=UP postgres=UP platform_health=${STATUS} snapshot=${FRESHNESS}"
if [ "${STATUS}" = "critical" ]; then
  exit 2
elif [ "${STATUS}" = "degraded" ] || [ "${FRESHNESS}" != "fresh" ]; then
  exit 1
fi

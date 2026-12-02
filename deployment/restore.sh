#!/usr/bin/env bash
# Safe PostgreSQL Restore Script for Autonomous AI Intelligence Platform
# Validates dump archive BEFORE stopping n8n or touching the live database.
set -euo pipefail

if [ "$#" -lt 1 ]; then
  echo "Usage: $0 /path/to/aip_db_YYYYMMDDTHHMMSSZ.dump"
  exit 1
fi

DUMP_FILE="$1"
if [ ! -s "${DUMP_FILE}" ]; then
  echo "ERROR: Dump file missing or empty: ${DUMP_FILE}" >&2
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/.env"

echo "[$(date -Is)] Verifying dump archive integrity before stopping n8n..."
docker exec -i aip_postgres pg_restore --list < "${DUMP_FILE}" >/dev/null

echo "[$(date -Is)] Stopping n8n to prevent concurrent writes during restore..."
docker compose -f "${SCRIPT_DIR}/docker-compose.yml" stop n8n

echo "[$(date -Is)] Restoring ${DUMP_FILE} into ${POSTGRES_DB:-aip_intelligence}..."
docker exec -i aip_postgres pg_restore \
  -U "${POSTGRES_ADMIN_USER:-aip_admin}" \
  -d "${POSTGRES_DB:-aip_intelligence}" \
  --clean --if-exists --no-owner \
  < "${DUMP_FILE}"

echo "[$(date -Is)] Ensuring least-privilege role (${POSTGRES_APP_USER:-aip_app_user}) & grants..."
docker exec -i aip_postgres psql -U "${POSTGRES_ADMIN_USER:-aip_admin}" -d "${POSTGRES_DB:-aip_intelligence}" <<EOF
CREATE SCHEMA IF NOT EXISTS n8n_internal;
DO \$\$
BEGIN
  IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = '${POSTGRES_APP_USER:-aip_app_user}') THEN
    CREATE ROLE ${POSTGRES_APP_USER:-aip_app_user} LOGIN PASSWORD '${POSTGRES_APP_PASSWORD:?POSTGRES_APP_PASSWORD is required in .env}';
  END IF;
END
\$\$;
GRANT USAGE ON SCHEMA public TO ${POSTGRES_APP_USER:-aip_app_user};
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO ${POSTGRES_APP_USER:-aip_app_user};
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO ${POSTGRES_APP_USER:-aip_app_user};
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO ${POSTGRES_APP_USER:-aip_app_user};
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT USAGE, SELECT ON SEQUENCES TO ${POSTGRES_APP_USER:-aip_app_user};
EOF

echo "[$(date -Is)] Running ANALYZE and restarting n8n..."
docker exec aip_postgres psql -U "${POSTGRES_ADMIN_USER:-aip_admin}" -d "${POSTGRES_DB:-aip_intelligence}" -c "ANALYZE;" >/dev/null
docker compose -f "${SCRIPT_DIR}/docker-compose.yml" start n8n
echo "[$(date -Is)] Restore complete."

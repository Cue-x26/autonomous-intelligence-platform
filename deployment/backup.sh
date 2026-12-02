#!/usr/bin/env bash
# Practical PostgreSQL, n8n Workflows & Encrypted Credentials Backup Script (14-day retention)
# Verifies backup integrity BEFORE pruning older backups. Never prints secret values.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/.env"

BACKUP_DIR="${BACKUP_DIR:-/var/backups/aip}"
TIMESTAMP="$(date -u +%Y%m%dT%H%M%SZ)"
mkdir -p "${BACKUP_DIR}"
chmod 700 "${BACKUP_DIR}"

# Guard against filling up a small VPS disk (require at least 512 MB free)
FREE_KB="$(df -Pk "${BACKUP_DIR}" | awk 'NR==2 {print $4}')"
if [ "${FREE_KB:-0}" -lt 524288 ]; then
  echo "[$(date -Is)] ERROR: Less than 512MB free in ${BACKUP_DIR}; aborting backup to protect disk." >&2
  exit 1
fi

DUMP_FILE="${BACKUP_DIR}/aip_db_${TIMESTAMP}.dump"
WF_FILE="${BACKUP_DIR}/n8n_workflows_${TIMESTAMP}.json"
CRED_FILE="${BACKUP_DIR}/n8n_credentials_encrypted_${TIMESTAMP}.json"

echo "[$(date -Is)] Starting PostgreSQL compressed backup..."
docker exec aip_postgres pg_dump -U "${POSTGRES_ADMIN_USER:-aip_admin}" -Fc -Z 6 "${POSTGRES_DB:-aip_intelligence}" > "${DUMP_FILE}"
chmod 600 "${DUMP_FILE}"

# Verify dump archive header is readable before trusting it
if [ ! -s "${DUMP_FILE}" ] || ! docker exec -i aip_postgres pg_restore --list < "${DUMP_FILE}" >/dev/null 2>&1; then
  echo "[$(date -Is)] ERROR: PostgreSQL dump verification failed; keeping previous backups intact." >&2
  rm -f "${DUMP_FILE}"
  exit 1
fi

echo "[$(date -Is)] Exporting n8n workflows and encrypted credentials..."
docker exec aip_n8n n8n export:workflow --all --output=/tmp/wf_export.json >/dev/null
docker cp aip_n8n:/tmp/wf_export.json "${WF_FILE}"
docker exec aip_n8n rm -f /tmp/wf_export.json
chmod 600 "${WF_FILE}"

docker exec aip_n8n n8n export:credentials --all --output=/tmp/creds_export.json >/dev/null
docker cp aip_n8n:/tmp/creds_export.json "${CRED_FILE}"
docker exec aip_n8n rm -f /tmp/creds_export.json
chmod 600 "${CRED_FILE}"

# Prune backups older than 14 days ONLY after new verified backup succeeds
find "${BACKUP_DIR}" -maxdepth 1 -type f \( -name 'aip_db_*.dump' -o -name 'n8n_workflows_*.json' -o -name 'n8n_credentials_encrypted_*.json' \) -mtime +14 -delete

echo "[$(date -Is)] Verified backup complete: ${DUMP_FILE}"
echo "REMINDER: Keep N8N_ENCRYPTION_KEY backed up offline in a password manager (never inside ${BACKUP_DIR})."

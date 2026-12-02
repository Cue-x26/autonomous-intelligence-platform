# Production Implementation & Deployment Guide (19-Step Runbook)

## Recommended Single-VPS Sizing
- **Minimum:** 2 vCPU, 4 GB RAM, 40 GB NVMe SSD (Ubuntu 24.04 LTS).
- **Recommended:** 4 vCPU, 8 GB RAM, 80 GB NVMe SSD (comfortable headroom for pgvector HNSW indexes + parallel sub-workflows).
- **Scaling Note:** Queue mode + Redis is unnecessary on a single VPS at default rates (3 research jobs / 30 min, daily $2.00 default LLM cap). Migrate to n8n Queue Mode (`EXECUTIONS_MODE=queue` + Redis + dedicated worker containers) only when exceeding ~200 deep research jobs/day.

## Exact 19-Step Deployment Sequence

### Step 1: Prepare VPS
```bash
sudo apt update && sudo apt upgrade -y
sudo apt install -y ufw fail2ban curl git openssl ca-certificates gnupg
sudo ufw allow OpenSSH
sudo ufw allow 80/tcp
sudo ufw allow 443/tcp
sudo ufw --force enable
```

### Step 2: Install Docker & Docker Compose Plugin
```bash
curl -fsSL https://get.docker.com | sudo sh
sudo usermod -aG docker $USER
newgrp docker
docker --version && docker compose version
```

### Step 3: Configure DNS
Create an `A` record pointing `intel.yourdomain.com` to your VPS public IPv4 address. Wait for propagation (`dig +short intel.yourdomain.com`).

### Step 4: Configure HTTPS Reverse Proxy
Caddy is bundled in `deployment/docker-compose.yml` and automatically provisions Let's Encrypt TLS certificates for `${N8N_HOST}`. If you already run Nginx on the host, remove the `caddy` service from `docker-compose.yml` and install `deployment/reverse-proxy/nginx-aip.conf` with Certbot.

### Step 5: Create Environment File
```bash
cd autonomous-intelligence-platform/deployment
cp .env.example .env
chmod 600 .env
# Generate a strong 64-hex n8n encryption key:
openssl rand -hex 32
```
Edit `.env` to set `N8N_HOST`, `ACME_EMAIL`, `N8N_ENCRYPTION_KEY`, `POSTGRES_ADMIN_PASSWORD`, `POSTGRES_APP_PASSWORD`, `SMTP_FROM_EMAIL`, and `SMTP_TO_EMAIL`. Back up `N8N_ENCRYPTION_KEY` offline immediately.

### Step 6: Deploy PostgreSQL and n8n
```bash
docker compose up -d
docker compose ps
docker compose logs -f n8n
```
Verify `aip_postgres` and `aip_n8n` both report `healthy`.

### Step 7: Apply Database Migrations, Least-Privilege Role & Seed Data
Migrations `001`–`005` (including `CREATE SCHEMA IF NOT EXISTS n8n_internal;`) auto-run on fresh volume init via `/docker-entrypoint-initdb.d` before `n8n` boots. Next, create the least-privilege app role and load seed data:
```bash
source .env
docker exec -i aip_postgres psql -U "${POSTGRES_ADMIN_USER}" -d "${POSTGRES_DB}" <<EOF
CREATE SCHEMA IF NOT EXISTS n8n_internal;
DO \$\$
BEGIN
  IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = '${POSTGRES_APP_USER}') THEN
    CREATE ROLE ${POSTGRES_APP_USER} LOGIN PASSWORD '${POSTGRES_APP_PASSWORD}';
  END IF;
END
\$\$;
GRANT USAGE ON SCHEMA public TO ${POSTGRES_APP_USER};
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO ${POSTGRES_APP_USER};
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO ${POSTGRES_APP_USER};
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO ${POSTGRES_APP_USER};
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT USAGE, SELECT ON SEQUENCES TO ${POSTGRES_APP_USER};
EOF

docker exec -i aip_postgres psql -U "${POSTGRES_ADMIN_USER}" -d "${POSTGRES_DB}" < ../database/schema.sql
docker exec -i aip_postgres psql -U "${POSTGRES_ADMIN_USER}" -d "${POSTGRES_DB}" < ../database/seed_data.sql

# Set your recipient email in configuration table
docker exec -i aip_postgres psql -U "${POSTGRES_ADMIN_USER}" -d "${POSTGRES_DB}" -c   "UPDATE configuration SET config_value = jsonb_build_object('primary', '${SMTP_TO_EMAIL}', 'alerts', '${SMTP_TO_EMAIL}') WHERE config_key = 'email_recipients';"
```

### Step 8: Create Required n8n Credentials (6 Credentials)
Open `https://${N8N_HOST}`, complete initial owner setup, and create these exact credentials (see `documentation/API_CONFIGURATION.md`):
1. **`AIP PostgreSQL`** (Postgres): Host `postgres`, Port `5432`, DB `aip_intelligence`, User `${POSTGRES_APP_USER}`, Password `${POSTGRES_APP_PASSWORD}`, SSL `disable` (internal Docker network).
2. **`Gemini API Header Auth`** (Header Auth): Header Name `x-goog-api-key`, Value `<YOUR_GEMINI_API_KEY>`.
3. **`Brave Search API Header Auth`** (Header Auth): Header Name `X-Subscription-Token`, Value `<YOUR_BRAVE_API_KEY>`.
4. **`GitHub API Header Auth`** (Header Auth): Header Name `Authorization`, Value `Bearer <YOUR_GITHUB_FINE_GRAINED_PAT>`.
5. **`AIP SMTP`** (SMTP): Host, Port (587 STARTTLS or 465 SSL), User, Password.
6. **`Admin Webhook Header Auth`** (Header Auth): Header Name `X-AIP-Admin-Token`, Value `<RANDOM_64_CHAR_TOKEN>`.

### Step 9: Import Workflows in Dependency Order
Import leaf/sub-workflows FIRST so their n8n database IDs exist before parent workflows reference them:
1. `21_error_recovery_engine.json`
2. `18_email_delivery_engine.json`
3. `03_deduplication_engine.json`
4. `02_source_normalizer.json`
5. `13_historical_memory_engine.json`
6. `06_source_discovery_agent.json`
7. `07_research_analyst_agent.json`
8. `08_fact_verification_agent.json`
9. `09_technical_analysis_agent.json`
10. `10_business_strategy_agent.json`
11. `11_opportunity_discovery_agent.json`
12. `14_executive_synthesis_engine.json`
13. `01_intelligence_collector.json`
14. `04_ai_triage_engine.json`
15. `05_research_orchestrator.json`
16. `12_trend_detection_engine.json`
17. `15_daily_intelligence_digest.json`
18. `16_weekly_intelligence_report.json`
19. `17_monthly_intelligence_report.json`
20. `19_feedback_learning_engine.json`
21. `20_system_health_monitor.json`
22. `22_admin_configuration.json`
23. `23_github_intelligence.json`
24. `24_research_paper_monitor.json`

Re-select your created n8n credentials on each workflow's Postgres/HTTP/SMTP/Webhook nodes during import.

### Step 10: Manually Connect Sub-Workflow IDs (CRITICAL)
n8n assigns random alphanumeric workflow IDs upon import. Open each parent workflow below and select the real imported sub-workflow in its **Execute Sub-workflow** nodes (replacing `REPLACE_WITH_WORKFLOW_ID_XX`):
- `01_intelligence_collector` -> `02_source_normalizer`
- `23_github_intelligence` -> `02_source_normalizer`
- `24_research_paper_monitor` -> `02_source_normalizer`
- `02_source_normalizer` -> `03_deduplication_engine`
- `05_research_orchestrator` -> `13`, `06`, `07`, `08`, `09`, `10`, `11`, `14`
- `15_daily_intelligence_digest` -> `18_email_delivery_engine`
- `16_weekly_intelligence_report` -> `18_email_delivery_engine`
- `17_monthly_intelligence_report` -> `18_email_delivery_engine`
- `22_admin_configuration` -> `05_research_orchestrator` and `15_daily_intelligence_digest`

**Optional Automated Relinking:** Instead of manually clicking through all 17 sub-workflow nodes and 23 Error Workflow settings, you can generate an n8n Public API key in Settings -> n8n API and run:
```bash
export N8N_BASE_URL="https://${N8N_HOST}"
export N8N_API_KEY="<YOUR_N8N_API_KEY>"
python3 ../deployment/link_workflows.py --dry-run
python3 ../deployment/link_workflows.py
```

### Step 11: Configure Global Error Workflow
In workflows `01` through `20` and `22` through `24`, open **Workflow Settings -> Error Workflow** and select **`21_error_recovery_engine`**.

### Step 12–16: Staged Verification Tests
12. **Source ingestion:** Manually trigger `01_intelligence_collector` -> verify rows in `source_fetch_logs`, `articles`, and `intelligence_events`.
13. **Gemini triage:** Manually trigger `04_ai_triage_engine` -> verify rows in `agent_runs` and `research_jobs`.
14. **Brave + Multi-Agent Research:** Manually trigger `05_research_orchestrator` -> verify `research_evidence`, `research_claims`, `research_results`, `opportunities`, and `historical_predictions`.
15. **Trends:** Manually trigger `12_trend_detection_engine` -> verify `trend_snapshots`.
16. **Email:** Manually trigger `15_daily_intelligence_digest` -> verify `report_outbox.status = 'sent'` and inspect mobile HTML rendering in your inbox.

### Step 17: Activate Schedules
Toggle **Active** ON for scheduled and webhook workflows: `01`, `04`, `05`, `12`, `15`, `16`, `17`, `18`, `19`, `20`, `21`, `22`, `23`, `24`. (Pure sub-workflows `02`, `03`, `06`–`11`, `13`, `14` can remain inactive or active as n8n executes sub-workflows either way.)

### Step 18: Verify Monitoring
Manually trigger `20_system_health_monitor` and inspect `SELECT * FROM system_health ORDER BY checked_at DESC LIMIT 1;`.

### Step 19: Configure Automated Backups
```bash
chmod +x deployment/backup.sh deployment/restore.sh deployment/healthcheck.sh
(crontab -l 2>/dev/null; echo "0 2 * * * /path/to/autonomous-intelligence-platform/deployment/backup.sh >> /var/log/aip-backup.log 2>&1") | crontab -
(crontab -l 2>/dev/null; echo "*/15 * * * * /path/to/autonomous-intelligence-platform/deployment/healthcheck.sh >> /var/log/aip-health.log 2>&1") | crontab -
```

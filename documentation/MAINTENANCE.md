# Operations & Maintenance Runbook

## Updating n8n Safely
1. Run `deployment/backup.sh` first.
2. Check n8n release notes for breaking changes to Postgres, HTTP Request, or Execute Sub-workflow nodes.
3. Update the pinned tag in `deployment/docker-compose.yml` (e.g., `n8nio/n8n:2.45.4` -> `n8nio/n8n:1.xx.x`). Never use `:latest` in production.
4. Run `docker compose pull n8n && docker compose up -d n8n`.
5. Run `deployment/healthcheck.sh` and inspect one execution of `01` and `04`.

## Rotating API Keys & Credentials
- **Gemini / Brave / GitHub / SMTP:** Update directly inside n8n UI -> Credentials. No workflow edits or restarts required.
- **Admin Webhook Token:** Generate a new token (`openssl rand -hex 32`), update `Admin Webhook Header Auth` credential in n8n, and update client scripts.
- **PostgreSQL Password:** Run `ALTER ROLE aip_app_user WITH PASSWORD 'new_secret';`, update `.env`, and update the `AIP PostgreSQL` credential in n8n.

## Updating Workflow JSONs
Export current workflows via `deployment/backup.sh` before importing modified JSON files. After re-importing a modified workflow, verify its sub-workflow links and Error Workflow setting.

## Weekly Maintenance Checks
- Review pending configuration approvals: `SELECT * FROM audit_logs WHERE approval_status = 'pending';` (apply via `22_admin_configuration` `approve_config_change` with `audit_id`)
- Review dead-letter jobs: `SELECT * FROM research_jobs WHERE status = 'dead_letter';`
- Review estimated 7-day LLM token usage: `SELECT agent_name, model_name, COUNT(*), SUM(input_tokens) AS in_tok, SUM(output_tokens) AS out_tok, SUM(estimated_cost_usd) AS est_usd FROM agent_runs WHERE created_at >= NOW() - INTERVAL '7 days' GROUP BY 1, 2 ORDER BY est_usd DESC;`

## Single-VPS Resource & API Cost Controls
- **No Redis Required:** `deployment/docker-compose.yml` caps concurrency via `N8N_CONCURRENCY_PRODUCTION_LIMIT=5`, bounds executions with `EXECUTIONS_TIMEOUT=1800` (and per-workflow `executionTimeout`), and prunes n8n execution logs after 7 days / 5,000 rows. High-frequency polling workflows (`18`, `20`, `21`) save error executions only (`saveDataSuccessExecution: "none"`).
- **Daily Automatic Storage Pruning (`03:00–03:14 IST`):** `21_error_recovery_engine` automatically deletes >30-day `source_fetch_logs`, `system_health`, and resolved `workflow_errors`, trims `agent_runs.output_json` >30 days (preserving token/cost stats), prunes >90-day sent `report_outbox`, and nulls `articles.content` on >90-day `triaged_low`/`deduplicated` rows.
- **Controlled Gemini Budget:** `configuration.operational_limits.max_daily_llm_cost_usd` (default `$2.00`) halts new triage (`04`) and research (`05`) claims once rolling 24h `agent_runs.estimated_cost_usd` hits the cap. Adjust via `22_admin_configuration` (`update_config`).

# Troubleshooting Guide

## 1. Sub-Workflow Execution Error (`Workflow does not exist`)
- **Cause:** Imported workflow IDs differ per n8n instance.
- **Fix:** Check `manifest.json` -> `manual_connections_required_after_import` and re-select each target sub-workflow in the parent's `Execute Sub-workflow` node.

## 2. Gemini Returns HTTP 429 (Quota / Rate Limit)
- **Cause:** Free-tier RPM/RPD limit hit during a large triage or research batch.
- **Behavior:** Nodes retry 3 times with backoff; persistent 429 marks `agent_runs.status = 'rate_limited'` and reschedules `research_jobs` with backoff.
- **Fix:** Reduce `operational_limits.max_research_jobs_per_run` (e.g., from `5` to `2`) and `max_triage_batch` (from `25` to `10`) via `22_admin_configuration`, or set `GEMINI_SYNTHESIS_MODEL=gemini-2.5-flash`.

## 3. Gemini Embedding Model 404 or Unavailable
- **Behavior:** `03_deduplication_engine` and `13_historical_memory_engine` catch embedding failures on their error branch and automatically fall back to PostgreSQL `pg_trgm` trigram similarity + `tsvector` full-text search without dropping records.
- **Fix:** Update `GEMINI_EMBEDDING_MODEL` in `.env` (e.g., `gemini-embedding-001`) or set `ENABLE_VECTOR_EMBEDDINGS=false` to bypass embedding HTTP calls entirely.

## 4. Stuck Research Jobs (`status = 'processing'`)
- **Behavior:** Every job holds a 25-minute lease (`locked_until`). `21_error_recovery_engine` runs every 15 minutes to release expired leases back to `retry_scheduled` (or `dead_letter` after `max_attempts`).
- **Manual Inspection:**
```sql
SELECT job_id, article_id, status, attempt_count, locked_until, error_category, last_error
FROM research_jobs WHERE status IN ('processing', 'retry_scheduled', 'dead_letter')
ORDER BY updated_at DESC LIMIT 20;
```

## 5. Email Delivery Failures
- **Behavior:** Reports stay safely persisted in `report_outbox`. `18_email_delivery_engine` retries with exponential backoff (5m -> 15m -> 45m -> 2h) and never duplicates already-sent reports.
- **Check:** `SELECT report_id, report_type, status, attempt_count, last_error FROM report_outbox ORDER BY created_at DESC LIMIT 10;`

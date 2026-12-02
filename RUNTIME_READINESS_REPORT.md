# Runtime-Readiness Audit Report — Autonomous AI Intelligence & Research Platform

**Final Re-Audit Date:** 2026-12-02 03:22 UTC
**Reproducible Local Harness:** `tests/runtime_readiness_audit.py` -> `tests/runtime_readiness_results.json`
**Sandbox Capabilities Available:** `python3`, `bash`, `jsonschema`, `lxml`.
**Sandbox Infrastructure Unavailable:** No live `n8n` server, no live `PostgreSQL 16 + pgvector`, no `Docker` daemon, no `Node.js` binary (`node --check` unavailable), and no live Gemini / Brave / GitHub / SMTP credentials.

### Executive Verdict: **READY FOR STAGED VPS DEPLOYMENT & LIVE GATE TESTING**
- **Initial Runtime Audit:** 13 passed, 14 failed (4 Critical, 4 High, 6 Medium).
- **Post-Optimization Re-Audit:** **30 / 30 passed**, **0 failed** (all 14 runtime findings fixed + 3 single-VPS reliability/cost checks added and passing).

> **Strict Honesty Guarantee:** Zero live runtime tests were executed or claimed. Every `PASS` below is a deterministic local contract check or Python mock simulation executed by `tests/runtime_readiness_audit.py`. Live VPS infrastructure, database, and external API verification remains mandatory (Section 4).

---

## 1. Passed Tests (Local Contract & Mock Simulations — 30 / 30)

| Test ID | Domain | Check | Local Evidence |
| :--- | :--- | :--- | :--- |
| **T1.1** | n8n Node Compatibility | WF 06 SplitInBatches loop aggregation | Uses runIndex iteration across all loop runs. |
| **T1.2** | n8n Node Compatibility | HTTP Request v4.2 HTML/XML responseFormat | Explicit text responseFormat configured. |
| **T1.3** | n8n Node Compatibility | WF 24 disabled source guard | Guards missing source_id. |
| **T1.4** | n8n Node Compatibility | emailSend v2.1 & respondToWebhook v1.1 parameter schema contract | emailSend v2.1 keys verified (['emailFormat', 'fromEmail', 'html', 'options', 'subject', 'toEmail']); respondToWebhook v1.1 uses respondWith='json' with JSON.stringify() body and dynamic options.responseCode expression. |
| **T2.1** | Gemini API | Embedding model lifecycle check | Uses current gemini-embedding-001. |
| **T2.2** | Gemini API | Gemini 2.5 thinking budget & maxOutputTokens | All Gemini calls configure thinkingConfig or ample maxOutputTokens. |
| **T2.3** | Gemini API | Gemini thoughtsTokenCount cost tracking | Includes thoughtsTokenCount. |
| **T2.4** | Gemini API | Mock Gemini JSON extraction & failure-classification simulation (6 edge cases) | All 6 mock Gemini payload shapes (clean, markdown-fenced, prose-wrapped, truncated MAX_TOKENS, empty content, safety-blocked) behaved as expected. |
| **T3.1** | Brave Search API | Brave Search API v1 endpoint, X-Subscription-Token Header Auth & query params contract | Both 01 and 06 target GET https://api.search.brave.com/res/v1/web/search with httpHeaderAuth ('Brave Search API Header Auth' -> X-Subscription-Token), count<=10 (max 20), offset<=2 (max 9), freshness, text_decorations=false, extra_snippets=true (ignored gracefully on Free plans). |
| **T3.2** | Brave Search API | Mock Brave API response unpacking (paid extra_snippets, free plan, empty results) | Paid unpack count=1, free unpack count=1, empty unpack count=0. |
| **T4.1** | PostgreSQL | Pinned n8nio/n8n:2.45.4 Postgres v2.5 queryReplacement comma-splitting fix (n8n #40022) | Pinned n8nio/n8n:2.45.4 (>= 2.45.4, which includes the fix for n8n-io/n8n#40022 preserving comma-containing strings in Postgres v2.5 queryReplacement across 55 parameterized nodes). Still requires Gate B live comma smoke test on VPS. |
| **T4.2** | PostgreSQL | WF 13 COALESCE NULLIF check | Uses NULLIF($2, ''). |
| **T4.3** | PostgreSQL | WF 22 Postgres alwaysOutputData check | All WF 22 Postgres nodes set alwaysOutputData. |
| **T4.4** | PostgreSQL | Seed data configuration keys parity vs all workflow SQL lookups | All 9 config_key values queried by workflows (alert_thresholds, dedup_thresholds, email_recipients, feedback_learning_bounds, intelligence_score_weights, llm_pricing_usd_per_1m, operational_limits, triage_research_threshold, triage_weights) exist in database/seed_data.sql. |
| **T4.5** | PostgreSQL | node-postgres NUMERIC/BIGINT string-to-Number coercion safety | No raw .toFixed() calls on uncoerced PostgreSQL NUMERIC/BIGINT fields detected; numeric arithmetic wraps DB values in Number(...). |
| **T5.1** | Execute Sub-workflow | All 17 executeWorkflow v1.2 callers & all sub-workflow triggers match passthrough contract | Verified 17/17 executeWorkflow nodes use mappingMode='autoMapInputData' and all executeWorkflowTrigger v1.1 nodes use inputSource='passthrough'; 02->03 uses mode='each'. |
| **T5.2** | Execute Sub-workflow | WF 02 single-exit return contract | Single convergence path. |
| **T6.1** | Schedule & Timezone | All 11 scheduleTrigger v1.2 cron/interval rules & Asia/Kolkata timezone settings | Verified 13 Schedule Trigger nodes across 24 workflows (all 5-field cron or integer intervals, timezone='Asia/Kolkata', matching docker-compose GENERIC_TIMEZONE & TZ). |
| **T6.2** | Schedule & Timezone | WF 12 IST snapshot_date alignment | Uses Asia/Kolkata date. |
| **T7.1** | Error Handling & Recovery | WF 05 lease safety | Per-job lease renewal present. |
| **T7.2** | Error Handling & Recovery | WF 19 requeue logic | Resets attempt_count and resolves all target types. |
| **T7.3** | Error Handling & Recovery | WF 18/21 transactional outbox sending_started_at lease & exponential backoff math | Verified sending_started_at stamp/clear in WF 18, reaper check in WF 21, and backoff schedule across attempts 1..5: [5, 15, 45, 135, 405] minutes. |
| **T8.1** | Email Formatting & Delivery | Mock XSS & javascript: href sanitization test across all 6 HTML email builders | Mock XSS payload escaped cleanly (no raw <script>, javascript: -> '#', https query ampersands escaped). Note:  omit single-quote (&#39;) escaping (low risk since HTML attributes use double quotes). |
| **T8.2** | Email Formatting & Delivery | WF 15 Daily Digest 10-section HTML structure & Agent 9 persisted fields | Verified 10/10 numbered HTML sections and end-to-end SQL -> HTML wiring for technical_implications, business_implications, and watchlist_items_json. |
| **T9.1** | Docker & Deployment | Deployment files completeness check | All 8 deployment files exist on disk. |
| **T9.2** | Docker & Deployment | Docker Compose networking, volume persistence, healthchecks & initdb schema order | Verified 7/7 compose/init invariants: pg_unexposed, n8n_localhost_only, crypto_allowlist, named_volumes_4, initdb_migrations_mount, n8n_depends_pg_healthy, n8n_internal_created_in_mig001 |
| **T9.3** | Docker & Deployment | Shell (bash -n) and Python (py_compile) syntax verification on ops scripts | Passed bash -n on backup.sh, restore.sh, healthcheck.sh and python3 -m py_compile on link_workflows.py & validate_platform.py. |
| **T10.1** | VPS Reliability & Cost | Duplicate-event research prevention (DB partial unique index + WF 04 pre-triage skip) | Verified uq_research_jobs_active_event in schema.sql/005_vps_optimization.sql and skip_dup_events CTE in WF 04 preventing redundant Gemini triage/research on clustered events. |
| **T10.2** | VPS Reliability & Cost | Daily LLM spend cap, Agent 1 short-circuit & Retry-After backoff integration | Verified rolling 24h max_daily_llm_cost_usd guard in WF 04 & WF 05, Agent 1 short-circuit in WF 05 (avoids 5 wasted Gemini calls), and Retry-After seconds respected in backoff SQL. |
| **T10.3** | VPS Reliability & Cost | Single-VPS resource bounds (timeouts, quiet polling, daily DB pruning, PG tuning, zero Redis) | Verified executionTimeout on 24/24 workflows, saveDataSuccessExecution='none' on 18/20/21, 03:00 IST daily storage pruning in WF 21, PG 256MB shared_buffers + N8N_CONCURRENCY_PRODUCTION_LIMIT=5, zero Redis. |

---

## 2. Failed Tests (0 / 30)

All 14 failures identified in the initial runtime-readiness audit (`T1.1`, `T1.2`, `T1.3`, `T2.1`, `T2.2`, `T2.3`, `T4.1`, `T4.2`, `T4.3`, `T5.2`, `T6.2`, `T7.1`, `T7.2`, `T9.1`) have been resolved in the project files and verified by re-running `tests/runtime_readiness_audit.py` and `tests/validate_platform.py`.

---

## 3. Untested Components (Unavailable in Build Sandbox)

1. **JavaScript V8 / `node --check` Execution of n8n Code Nodes:** `node` is not installed in the sandbox (`js_syntax_issues: null`).
2. **Live `n8nio/n8n:2.45.4` Import & UI Hydration:** Exact rendering of node `typeVersion` parameters and `link_workflows.py` REST API patching against a running n8n instance.
3. **Live PostgreSQL 16 + `pgvector` Execution:** Applying `001`–`005` migrations, `seed_data.sql`, HNSW cosine index search, `FOR UPDATE SKIP LOCKED` concurrency, `uq_research_jobs_active_event` conflict handling, and real comma-containing string binds.
4. **Live External APIs:** Gemini 2.5 (`gemini-2.5-flash`, `gemini-2.5-pro`, `gemini-embedding-001` with `thinkingConfig`), Brave Search (`X-Subscription-Token`), GitHub API, arXiv Atom XML, Hacker News Algolia, Hugging Face Daily Papers, and RSS feeds.
5. **Live SMTP & Mobile Email Rendering:** STARTTLS/SSL delivery, SPF/DKIM/DMARC acceptance, and inbox HTML rendering.
6. **Live Docker Compose, Caddy TLS & Ops Scripts:** Container boot order, Let's Encrypt ACME issuance, `backup.sh` archive verification, `restore.sh` end-to-end recovery, and `healthcheck.sh`.

---

## 4. Required Manual VPS Tests (Pre-Activation Gate Checklist)

1. **Deploy & Boot:** Copy `deployment/.env.example` -> `deployment/.env` (`chmod 600`), populate secrets, run `docker compose up -d`, verify `aip_postgres` (`healthy`), `aip_n8n` (`healthy` on `2.45.4`), and `aip_caddy` (`running`) with zero crash-loops.
2. **Least-Privilege DB Check:** Run Step 7 (`aip_app_user` + `seed_data.sql`); verify `aip_app_user` can `SELECT` from `configuration` (`10` rows) and `sources` (`12` rows) and is blocked from `CREATE TABLE`.
3. **Network Isolation & TLS:** Verify port `5432` is unexposed on host, port `5678` binds only to `127.0.0.1`, and `https://${N8N_HOST}/healthz` returns `200`.
4. **Import & Auto-Link:** Import all 24 workflows, create the 6 credentials, run `python3 deployment/link_workflows.py --dry-run` and then apply.
5. **Postgres Comma-Binding & Dedup Test:** Run `02_source_normalizer` with a comma-heavy title (`"OpenAI, Anthropic, and Google launch MCP tools"`), a duplicate URL, and an SSRF URL (`http://169.254.169.254/`). Verify 1 insert, 1 provenance row, 1 SSRF rejection, zero bind errors.
6. **Gemini Embedding & Thinking Budget Test:** Verify `03` populates `articles.semantic_embedding` via `gemini-embedding-001`, and `04` + `05` complete with `agent_runs.status = 'success'` (no `MAX_TOKENS` truncation) and `thoughtsTokenCount` reflected in `output_tokens`.
7. **WF 06 Corroboration Count Test:** Verify `06_source_discovery_agent` returns all fetched sources (up to 6, not 1) across `Loop Candidate URLs`.
8. **Duplicate-Event Skip & Budget Cap Test:** Insert two articles in the same `event_id` and confirm `04` skips the second without spending Gemini tokens.
9. **Daily Digest & Outbox Delivery:** Trigger `15_daily_intelligence_digest`, verify `report_outbox.status = 'sent'`, and inspect rendered HTML on mobile.
10. **Admin Approval & Feedback Requeue:** Test unauthenticated `401`/`403` on `/webhook/aip-admin`, approval-gated `update_config` (`202`) + `approve_config_change` (`200`), and `needs_more_research` via `/webhook/aip-feedback`.
11. **Backup, Restore & Healthcheck Drill:** Run `deployment/backup.sh` (verify `.dump` + workflow/credential exports mode `600`), trigger `20_system_health_monitor`, and confirm `deployment/healthcheck.sh` exits `0` (`snapshot=fresh`).

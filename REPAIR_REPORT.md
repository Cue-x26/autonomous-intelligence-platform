# Repair Report — Autonomous AI Intelligence & Research Platform

**Repair Date:** 2026-12-02 03:06 UTC
**Basis:** `AUDIT_REPORT.md` (all 5 Critical, 8 High, and 9 Medium issues, plus 3 Low doc/script cleanups: L-01, L-02, L-04)
**Final Static Auditor Result (`tests/validate_platform.py`):** 24/24 workflows passed, 322 nodes, 433 edges, 27 database tables (all 27 written by workflows), 1 view, 0 errors, 0 warnings, 0 SQL issues.

> **Verification Honesty Statement:** Every fix below was validated **statically** (JSON parsing, Python `validate_platform.py`, SQL table/column/placeholder verification, `bash -n`, `python3 -m py_compile`). **None** of these fixes have been live-imported into an n8n runtime, executed against PostgreSQL 16 + pgvector, syntax-checked with Node.js (`js_syntax_issues: null`), or tested against live Gemini/Brave/GitHub/arXiv/SMTP APIs. Live runtime verification on your VPS using `tests/test_cases.md` is still required.

---

## 1. Critical Issues Repaired (5 / 5)

| ID | Issue | Files Changed | Fix Applied | Static Validation Performed |
| :--- | :--- | :--- | :--- | :--- |
| **C-01** | `require('crypto')` blocked by default in n8n | `deployment/docker-compose.yml`, `documentation/SECURITY.md` | Added `NODE_FUNCTION_ALLOW_BUILTIN: "crypto"` to `services.n8n.environment` and documented the scoped allowlist. | Verified by `validate_platform.py` cross-check of all Code node `require()` calls against `docker-compose.yml`. Not runtime-tested in n8n. |
| **C-02** | All 17 `executeWorkflow` v1.2 nodes used empty `defineBelow` stripping payloads | `workflows/01`, `02`, `05`, `15`, `16`, `17`, `22`, `23`, `24` | Changed `workflowInputs` on all 17 nodes to `{"mappingMode": "autoMapInputData", "value": {}}`. | Verified programmatically across all 17 nodes by `validate_platform.py` (0 empty `defineBelow` remaining). Not live-tested in n8n v1.85.4. |
| **C-03** | Missing `alwaysOutputData: true` halted `03` on new articles & broke `18` retry loop | `workflows/01`, `03`, `04`, `05`, `06`, `08`, `11`, `12`, `17`, `18`, `23`, `24` | Enabled `"alwaysOutputData": true` on all 0-row-capable Postgres lookup, queue-claim, conditional-insert, and loop nodes. | Verified programmatically by `validate_platform.py` against all required nodes. Not runtime-tested against Postgres. |
| **C-04** | `03_deduplication_engine` dropped articles 2..N in multi-item batches | `workflows/02_source_normalizer.json` | Set `"mode": "each"` on `Call 03 Deduplication Engine` so each newly inserted article invokes `03` individually. | Verified parameter presence and JSON validity in `02_source_normalizer.json`. Not runtime-tested with multi-item batch. |
| **C-05** | Fresh VPS boot deadlock (`SCHEMA n8n_internal` missing during Step 6) | `database/migrations/001_initial_schema.sql`, `database/migrations/004_audit_repairs.sql`, `database/schema.sql`, `documentation/IMPLEMENTATION_GUIDE.md` | Added `CREATE SCHEMA IF NOT EXISTS n8n_internal;` to Migration `001`, Migration `004`, and consolidated `schema.sql`; updated Step 7 docs. | Verified by `validate_platform.py` migration scan. Not tested on a live fresh Postgres Docker volume. |

---

## 2. High Issues Repaired (8 / 8)

| ID | Issue | Files Changed | Fix Applied | Static Validation Performed |
| :--- | :--- | :--- | :--- | :--- |
| **H-01** | Unexecuted-node `$('NodeName').all()` threw runtime errors (breaking manual tests & non-vector fallback) | `workflows/03_deduplication_engine.json`, `workflows/06_source_discovery_agent.json`, `workflows/14_executive_synthesis_engine.json`, `workflows/23_github_intelligence.json` | Replaced direct optional trigger and conditional branch `$('...').all()` calls with a `try/catch` `safeAll()` helper. | Static inspection of JS strings & node reference validation in `validate_platform.py`. Not runtime-tested in n8n or Node.js. |
| **H-02** | `06_source_discovery_agent` misaligned candidate URLs with fetched text on partial failures | `workflows/06_source_discovery_agent.json` | Added `Loop Candidate URLs` (`SplitInBatches`, `batchSize: 1`) so each candidate URL is fetched, extracted against `$('Loop Candidate URLs').first().json`, and persisted 1-by-1 before aggregating. | Graph edge, dual-branch loop, and expression validation passed in `validate_platform.py`. Not runtime-tested with partial fetch errors. |
| **H-03** | `19` wiped unapplied feedback below 5 samples; `04` ignored topic weights in math | `workflows/19_feedback_learning_engine.json`, `workflows/04_ai_triage_engine.json` | Resolved `article`/`research_result`/`event` feedback to topic in `19` and restricted `mark_used` to `consumed_ids` from topics meeting `min_feedback_samples`; added bounded topic-weight multiplier (`0.80x`–`1.25x`) to `04`'s deterministic score formula. | SQL schema/column check & JSON check passed in `validate_platform.py`. Not runtime-tested against live feedback data. |
| **H-04** | `21` reaped active `report_outbox` retries prematurely via `created_at` | `database/migrations/004_audit_repairs.sql`, `database/schema.sql`, `workflows/18_email_delivery_engine.json`, `workflows/21_error_recovery_engine.json` | Added `report_outbox.sending_started_at` column + index; stamped `NOW()` on claim and cleared on sent/fail in `18`; updated `21` reaper to check `COALESCE(sending_started_at, created_at) < NOW() - INTERVAL '20 minutes'`. | Schema column presence and SQL query checks passed in `validate_platform.py`. Not runtime-tested. |
| **H-05** | Unescaped untrusted strings interpolated into alert email HTML | `workflows/14_executive_synthesis_engine.json`, `workflows/20_system_health_monitor.json`, `workflows/21_error_recovery_engine.json`, `documentation/SECURITY.md` | Added strict HTML entity escaping (`&`, `<`, `>`, `"`, `'`) and `https?://` `safeHref()` checks in upstream Code nodes of `14`, `20`, and `21` before outbox insertion. | Static inspection & SQL `$1..$N` parity check passed. Not tested against live XSS payloads in email clients. |
| **H-06** | `22_admin_configuration` bypassed `requires_approval` and lacked Postgres error handling | `workflows/22_admin_configuration.json`, `documentation/SECURITY.md`, `documentation/MAINTENANCE.md` | Enforced `requires_approval = TRUE` (logs `pending` in `audit_logs`, returns `202`), added `approve_config_change` action, added strict payload validation, and wired `continueErrorOutput` on all 9 Postgres nodes to `Format Admin DB Error` (`500`). | Graph edges, switch routes, SQL `$1..$N` parity, and JSON checks passed in `validate_platform.py`. Not live-tested via webhook. |
| **H-07** | Fragile `Merge` (v3, `append`) across mutually exclusive `IF` branches | `workflows/07`–`11` | Removed `Merge Valid Output` from all 5 agent workflows and wired `Is Valid JSON?` (out 0) and `Repair Succeeded?` (out 0) directly into `Format Agent Output` (in 0). | Graph reachability and dual-branch `IF` validation passed in `validate_platform.py`. Not runtime-tested. |
| **H-08** | Unresolved `REPLACE_WITH_WORKFLOW_ID_XX` placeholders required tedious manual relinking | `deployment/link_workflows.py`, `documentation/IMPLEMENTATION_GUIDE.md`, `manifest.json` | Added optional `deployment/link_workflows.py` (n8n Public API v1, `--dry-run` supported, zero hardcoded secrets) to auto-patch all 17 sub-workflow calls and 23 `errorWorkflow` references after import. | Verified Python syntax via `python3 -m py_compile`. Not tested against a live n8n REST API. |

---

## 3. Medium Issues Repaired (9 / 9)

| ID | Issue | Files Changed | Fix Applied | Static Validation Performed |
| :--- | :--- | :--- | :--- | :--- |
| **M-01** | `validation_report.json` non-reproducible from `validate_platform.py` & overstated checks | `tests/validate_platform.py`, `tests/validation_report.json` | Implemented SQL placeholder/column, `workflowInputs`, `alwaysOutputData`, `NODE_FUNCTION_ALLOW_BUILTIN`, `n8n_internal`, rollback, manifest, and prompt-sync checks directly in `validate_platform.py`; renamed schema flag honestly; set `js_syntax_issues: null` when Node.js is absent; regenerated `validation_report.json` cleanly. | Executed `python3 tests/validate_platform.py` (exit code `0`, 0 errors, 0 warnings). |
| **M-02** | Prompt/workflow drift (`04`, `12`) and 3 discarded Agent 9 fields (`14`) | `workflows/04`, `12`, `14`, `15`, `database/migrations/004_audit_repairs.sql`, `database/schema.sql` | Embedded full `prompts/triage.md` in `04` (storing `entities_detected`) and `prompts/trend_analyst.md` in `12` (storing `caveat`, `cross_cutting_themes`, `overlooked_weak_signals`); added `technical_implications`, `business_implications`, `watchlist_items_json` to `research_results`, persisted them in `14`, and rendered them in `15`. | Prompt synchronization and SQL column checks passed in `validate_platform.py`. Not runtime-tested with Gemini. |
| **M-03** | 3 DB tables never written (`opportunity_evidence`, `prediction_outcomes`, `research_keywords`) | `workflows/11`, `17`, `22`, `manifest.json` | Added `opportunity_evidence` insert CTE in `11`; added due-prediction Gemini evaluation & `prediction_outcomes` persistence pipeline in `17`; added `add_keyword` & `remove_keyword` actions in `22`. | Verified all 27/27 schema tables now have SQL writers across workflows; SQL column & placeholder checks passed. Not runtime-tested. |
| **M-04** | Agents 7 & 8 missing from `agent_runs`, `14` lacked JSON repair, hardcoded LLM pricing | `workflows/04`, `07`–`11`, `12`, `14`, `05` | Added `agent_runs` logging for Agent 7 (`12`) and Agent 8 (`14`), added controlled JSON-repair loop for Agent 9 in `14`, and switched `04`, `07`–`11`, `12`, `14` to dynamic pricing lookup from `configuration.llm_pricing_usd_per_1m`. | Graph edges, SQL `$1..$N` parity (44 params in `14`), and JSON checks passed. Not runtime-tested. |
| **M-05** | `12_trend_detection_engine` only computed `dimension_type = 'topic'` | `workflows/12_trend_detection_engine.json`, `manifest.json` | Expanded `12` SQL with `UNION ALL` CTEs aggregating `topic`, `entity`, and `technology` dimensions across all 5 windows (`1`, `7`, `30`, `90`, `180` days). | SQL syntax/table inspection and `validate_platform.py` passed. Not runtime-tested against Postgres. |
| **M-06** | `24` double-escaped `\n`; `23`/`24` skipped `sources` updates & `23` lacked commits | `workflows/23_github_intelligence.json`, `workflows/24_research_paper_monitor.json`, `manifest.json` | Fixed `\n` -> `
` in `24`, added `sources` status updates in `23` and `24`, and added `Fetch Recent GitHub Commits` (7d) in `23` populating `recent_commits_count` + `source_fetch_logs`. | Static JS string check and `validate_platform.py` passed. Not runtime-tested against GitHub/arXiv APIs. |
| **M-07** | `deployment/backup.sh` claimed credentials export without running it | `deployment/backup.sh` | Added `n8n export:credentials --all` export with `chmod 600` alongside workflows and Postgres dump. | Passed `bash -n deployment/backup.sh`. Not executed against live containers. |
| **M-08** | Unused `AIP_BASE_URL`, ambiguous host-only `.env` vars, `restore.sh` role/grant gap | `deployment/docker-compose.yml`, `deployment/.env.example`, `deployment/restore.sh` | Removed unused `AIP_BASE_URL`, clearly labeled `POSTGRES_APP_*` as host-only vars in `.env.example`, and added idempotent `aip_app_user` role & DML grant setup in `restore.sh`. | Verified env var parity between compose & `.env.example`; passed `bash -n deployment/restore.sh`. Not live-tested. |
| **M-09** | No pagination in `01`; dead `existing_url` CTE in `02` | `workflows/01_intelligence_collector.json`, `workflows/02_source_normalizer.json` | Added bounded pagination (`max_pages`, default 2, capped at 3) for Brave (`offset`) and HN (`page`) in `01`; removed dead `existing_url` CTE from `02`. | Passed `validate_platform.py`. Not live-tested against Brave/HN APIs. |

---

## 4. Low Issues Also Cleaned Up (3 / 4)
- **L-01 (`documentation/TROUBLESHOOTING.md`):** Fixed `manual_connections_required` -> `manual_connections_required_after_import`.
- **L-02 (`deployment/reverse-proxy/nginx-aip.conf`):** Added replacement banner comment for `intel.yourdomain.com`.
- **L-04 (`deployment/healthcheck.sh`):** Added 30-minute snapshot freshness check (`checked_at >= NOW() - INTERVAL '30 minutes'`) and non-zero exits on stale/degraded (`1`) and critical (`2`) states; verified with `bash -n`.
- **L-03 (Deferred by design):** Keeping `07`–`11` as self-contained per-agent sub-workflows preserves the existing modular architecture without introducing an extra sub-workflow hop.

---

## 5. Summary of Validation Actually Performed vs. Remaining Live Tests
- **Executed & Passed (Static):**
  - `python3 tests/validate_platform.py` -> Exit `0` (24/24 workflows passed, 322 nodes, 433 edges, 27 tables, 1 view, 0 SQL issues, 0 platform errors, 0 warnings).
  - `bash -n` on `backup.sh`, `restore.sh`, `healthcheck.sh` -> Exit `0`.
  - `python3 -m py_compile` on `tests/validate_platform.py` and `deployment/link_workflows.py` -> Exit `0`.
  - Verified all 27/27 schema tables have SQL write paths in workflows.
- **Not Executed (Requires Target VPS):**
  - `node --check` on Code nodes (`Node.js` unavailable in sandbox -> recorded as `js_syntax_issues: null`).
  - Live Docker Compose boot, PostgreSQL 16 + pgvector migration execution, n8n workflow import, `link_workflows.py` API patching, and live execution of all 20 scenarios in `tests/test_cases.md`.

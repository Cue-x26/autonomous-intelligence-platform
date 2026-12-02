# Forensic Engineering Audit Report — `autonomous-intelligence-platform-complete.zip`

**Audit Target:** `autonomous-intelligence-platform-complete.zip` (60 packaged files: 24 n8n workflows, 27 PostgreSQL tables, 1 view, 9 prompts, 7 docs, 7 deployment files, 4 test/validation files, `manifest.json`, `PACKAGE_CONTENTS.md`, `KNOWN_LIMITATIONS.md`)
**Audit Date:** 2026-12-02 02:56 UTC
**Audit Method:** Static programmatic inspection of the actual files inside the ZIP archive (JSON syntax parsing, n8n node/parameter semantics, SQL schema-to-query cross-checking, Docker/env/script reconciliation, prompt-to-code schema alignment, and documentation verification).

> **Validation Honesty Notice:** No live n8n server, PostgreSQL 16 + pgvector container, Node.js runtime, or external Gemini/Brave/GitHub/SMTP APIs were executed during this audit. All findings below are proven from static inspection of the actual packaged files. Live import, JavaScript AST checking via Node.js, and end-to-end runtime testing remain unperformed (`live_n8n_import_tested: false`, `live_n8n_runtime_tested: false`, `live_external_api_integration_tested: false`).

---

## Executive Summary

| Severity | Count | Readiness Assessment |
| :--- | :---: | :--- |
| **CRITICAL** | 5 | **Will fail on fresh VPS boot or break core ingestion/dedup/sub-workflow execution on run #1** |
| **HIGH** | 8 | **Runtime errors on valid branches, data corruption/loss, security escaping gaps, broken learning loop** |
| **MEDIUM** | 9 | **Prompt/code schema drift, unpopulated tables, misleading validation report, script/config gaps** |
| **LOW** | 4 | **Doc key typo, hardcoded sample domain, duplicated JS boilerplate, weak healthcheck edge case** |
| **Total Issues** | **26** | **Not production-ready as packaged; fix Critical & High items before live deployment** |

### Verified Passing Checks (Static Only)
- **JSON Syntax:** All 27 JSON files (24 workflows, `manifest.json`, `tests/sample_articles.json`, `tests/validation_report.json`) parse cleanly with 0 syntax errors.
- **Graph Topology:** All 311 nodes have unique UUIDs; all 403 connection edges target existing nodes; all `IF`, `SplitInBatches`, and `onError: continueErrorOutput` nodes wire both outputs.
- **SQL Schema & Rollback Alignment:** `database/schema.sql` matches the concatenation of `migrations/001`–`003`; `rollback.sql` drops all 27 tables and `v_system_health_latest`; `seed_data.sql` and all workflow `INSERT` column lists match actual table columns with 0 unknown columns and 0 `$1..$N` placeholder-count mismatches.
- **Credentials, Timezone & Secrets:** All 6 credentials referenced across workflows match `manifest.json`; regex scanning found 0 hardcoded API keys or passwords; all 24 workflows set `timezone: "Asia/Kolkata"`.
- **Sub-Workflow Targets Exist:** All 17 `executeWorkflow` calls map to existing workflow JSON files in `workflows/` and are documented in `manifest.json`.

---

## CRITICAL Findings (Must Fix Before First Run)

### C-01: `require('crypto')` is blocked by default in n8n without `NODE_FUNCTION_ALLOW_BUILTIN`
- **File:** `deployment/docker-compose.yml` (`services.n8n.environment`, lines 41–82) & `workflows/02_source_normalizer.json` (`Normalize, Validate URL (SSRF) & Hash`, `parameters.jsCode` line 1)
- **Finding:** `02_source_normalizer.json` executes `const crypto = require('crypto');` to compute SHA-256 `content_hash` and `syndication_fingerprint`. However, `deployment/docker-compose.yml` never sets `NODE_FUNCTION_ALLOW_BUILTIN`. In n8n 1.x, Node.js built-in modules are blocked by default in Code nodes.
- **Impact:** Every run of `01`, `23`, or `24` that calls `02_source_normalizer` will immediately throw `Module 'crypto' is disallowed`, halting all ingestion.
- **Recommended Fix:** Add `NODE_FUNCTION_ALLOW_BUILTIN: "crypto"` to `services.n8n.environment` in `deployment/docker-compose.yml` (and document it in `deployment/.env.example` and `documentation/SECURITY.md`).

### C-02: All 17 `executeWorkflow` (v1.2) nodes use `workflowInputs: { mappingMode: "defineBelow", value: {} }`, stripping payloads passed to sub-workflows
- **Files & Locations:** Every `n8n-nodes-base.executeWorkflow` (v1.2) node across:
  - `workflows/01_intelligence_collector.json` -> `Call 02 Source Normalizer`
  - `workflows/02_source_normalizer.json` -> `Call 03 Deduplication Engine`
  - `workflows/05_research_orchestrator.json` -> all 8 sub-workflow calls (`1. Call 13 Historical Memory` through `8. Call 14 Red-Team & Synthesis`)
  - `workflows/15_daily_intelligence_digest.json`, `16_weekly_intelligence_report.json`, `17_monthly_intelligence_report.json` -> `Trigger 18 Email Delivery*`
  - `workflows/22_admin_configuration.json` -> `Trigger Manual Research (WF 05)`, `Trigger Manual Daily Report (WF 15)`
  - `workflows/23_github_intelligence.json` -> `Send to 02 Source Normalizer`
  - `workflows/24_research_paper_monitor.json` -> `Send Papers to 02 Normalizer`
- **Finding:** All 17 nodes set `"workflowInputs": {"mappingMode": "defineBelow", "value": {}}` while target sub-workflows use `executeWorkflowTrigger` v1.1 with `"inputSource": "passthrough"`. In `executeWorkflow` v1.2, `defineBelow` with an empty `value` object constructs an empty `{}` payload per item instead of forwarding incoming JSON fields.
- **Impact:** Downstream sub-workflows (`02`, `03`, `06`–`11`, `13`, `14`) receive empty objects instead of article/dossier data, breaking normalization, deduplication, and the entire multi-agent research pipeline.
- **Recommended Fix:** Change `workflowInputs` to `"mappingMode": "autoMapInputData"` (or omit `workflowInputs` / explicitly map expected fields) on all 17 nodes and verify payload passthrough on a live n8n v1.85.4 instance.

### C-03: Missing `alwaysOutputData: true` on Postgres queries halts `03_deduplication_engine` on every new article and breaks `18_email_delivery_engine`'s retry loop
- **Files & Locations:**
  - `workflows/03_deduplication_engine.json` -> `Layer 2: Check Content Hash & Syndication`, `Layer 3 & 4: pgvector Cluster Match`, `Fallback: Trigram Event Cluster Match`
  - `workflows/18_email_delivery_engine.json` -> `Log Retry Exhaustion to Workflow Errors` (`WHERE $2 = 'failed_exhausted'`)
  - Secondary dead `False`-branch nodes: `04` (`Atomically Claim Untriaged Articles`), `05` (`Claim Pending Research Jobs (Lease)`), `12` (`Calculate Multi-Window Quantitative Metrics`), `18` (`Atomically Claim Pending Outbox Emails`), `23` (`Load Monitored GitHub Repos`).
- **Finding:** None of the Postgres v2.5 nodes set `"alwaysOutputData": true`. In n8n, a Postgres `executeQuery` returning 0 rows halts branch execution unless `alwaysOutputData: true` is enabled.
- **Impact:**
  1. In `03_deduplication_engine`, every brand-new unique article returns 0 rows from Layer 2 and **stops dead**—never generating embeddings or creating `intelligence_events`. Even past Layer 2, the first article against an empty `intelligence_events` table returns 0 rows from `nearest` and halts again.
  2. In `18_email_delivery_engine`, `Log Retry Exhaustion` only inserts `WHERE $2 = 'failed_exhausted'`. On SMTP retry attempts 1–4 (`status = 'retry_scheduled'`), returning 0 rows **terminates `Loop Outbox Emails`**, leaving remaining outbox emails unprocessed in that sweep.
- **Recommended Fix:** Set `"alwaysOutputData": true` on all three lookup nodes in `03`, on `Log Retry Exhaustion to Workflow Errors` in `18`, and on queue-claim nodes feeding empty-check `IF` nodes (`04`, `05`, `12`, `18`, `23`).

### C-04: `03_deduplication_engine` only processes item index `0`, silently dropping articles 2..N of every batch
- **Files & Locations:** `workflows/02_source_normalizer.json` (`Call 03 Deduplication Engine`) & `workflows/03_deduplication_engine.json` (`Evaluate Layer 2 Result`, `Format Vector Literal`, `Decide Cluster or New Event`).
- **Finding:** `02_source_normalizer` forwards all newly inserted articles from a collector batch to `03_deduplication_engine` in a single sub-workflow invocation (`executeWorkflow` v1.2 default runs once with all items). Inside `03`, all three Code nodes read only `$input.first()` / `$('Sub-workflow Trigger').all()[0]`.
- **Impact:** When `01` or `24` ingests 20 new articles, only article #1 is embedded and clustered into `intelligence_events`; articles #2–#20 are silently dropped from deduplication and event clustering.
- **Recommended Fix:** Set `"mode": "each"` (run once for each item) on `Call 03 Deduplication Engine` in `02_source_normalizer.json` OR wrap `03_deduplication_engine.json` in a `SplitInBatches` (`batchSize: 1`) loop.

### C-05: Fresh VPS boot deadlock — `n8n` requires `SCHEMA n8n_internal` in Step 6 before Step 7 creates it
- **Files & Locations:** `deployment/docker-compose.yml` (line 16 volume mount, line 63 `DB_POSTGRESDB_SCHEMA: n8n_internal`), `database/migrations/001_initial_schema.sql`–`003_advanced_intelligence.sql`, and `documentation/IMPLEMENTATION_GUIDE.md` (Step 6 lines 44–50 vs Step 7 lines 52–75).
- **Finding:** `docker-compose.yml` starts `postgres` (auto-executing `001`–`003`, none of which create `SCHEMA n8n_internal`) and immediately boots `n8n` pointing at `DB_POSTGRESDB_SCHEMA: n8n_internal`. `IMPLEMENTATION_GUIDE.md` does not create `n8n_internal` until Step 7.
- **Impact:** On a fresh Docker volume, `aip_n8n` fails database startup before the operator reaches Step 7, never turns healthy, and blocks `aip_caddy` from starting.
- **Recommended Fix:** Add `CREATE SCHEMA IF NOT EXISTS n8n_internal;` to a `database/migrations/000_create_schemas.sql` (or top of `001_initial_schema.sql`) and align `IMPLEMENTATION_GUIDE.md` Steps 6–7.

---

## HIGH Findings (Runtime Errors, Data Corruption, Security & Logic Defects)

### H-01: Unexecuted-node `$('NodeName').all()` references throw runtime errors in n8n
- **Files & Locations:**
  - `workflows/03_deduplication_engine.json` -> `Evaluate Layer 2 Result` (`$('Sub-workflow Trigger').all()[0] || $('Manual Test Trigger').all()[0]`) and `Decide Cluster or New Event` (`$('Format Vector Literal').all()[0]`)
  - `workflows/06_source_discovery_agent.json` -> `Filter SSRF, Deduplicate Domains & Assign Tiers` (`$('Sub-workflow Trigger').all()[0] || $('Manual Test Trigger').all()[0]`)
  - `workflows/14_executive_synthesis_engine.json` -> `Prepare Agent 8 Red-Team Prompt` (`$('Sub-workflow Trigger').all()[0] || $('Manual Test Trigger').all()[0]`)
- **Finding:** In n8n Code nodes, calling `$('NodeName').all()` on a node that did not execute in the current run throws `Error: Node 'NodeName' hasn't been executed` rather than returning `[]`.
- **Impact:**
  1. Running `Manual Test Trigger` fails immediately in `03`, `06`, and `14`.
  2. In `03`, whenever `ENABLE_VECTOR_EMBEDDINGS=false` or Gemini embedding fails and routes to `Fallback: Trigram Event Cluster Match`, `Decide Cluster or New Event` crashes reading `$('Format Vector Literal').all()`—completely breaking the documented non-vector fallback.
- **Recommended Fix:** Use a `safeAll(name)` wrapper (`try { return $(name).all(); } catch { return []; }`) or introduce a single entry Code node after both triggers so downstream nodes read one guaranteed-executed node.

### H-02: `06_source_discovery_agent` corrupts candidate-to-content alignment on partial URL fetch failures
- **File:** `workflows/06_source_discovery_agent.json` (`Safe Fetch Source Page` -> `Extract Clean Text (Size-Capped)`)
- **Finding:** `Safe Fetch Source Page` uses `onError: "continueErrorOutput"` and wires **both** output 0 (success) and output 1 (error) directly into `Extract Clean Text (Size-Capped)`, which zips `candidates[idx]` with `$input.all()[idx]`.
- **Impact:** If 4 of 6 URLs succeed and 2 fail, `Extract Clean Text` executes twice with split subsets (4 items, then 2 items). `fetched[idx]` misaligns with `candidates[idx]`, storing text from one webpage under another source's URL/domain in `research_evidence`.
- **Recommended Fix:** Loop candidate fetches 1-by-1 via `SplitInBatches` (`batchSize: 1`) or configure HTTP Request `options.response.response.neverError: true` with a single output branch to guarantee 1:1 index alignment.

### H-03: `19_feedback_learning_engine` wipes unapplied feedback before reaching 5 samples, and `04_ai_triage_engine` ignores tuned topic weights in its formula
- **Files & Locations:**
  - `workflows/19_feedback_learning_engine.json` -> `Apply Bounded Topic Weight Adjustments` (`mark_used` CTE)
  - `workflows/04_ai_triage_engine.json` -> `Validate & Compute Deterministic Priority` (`jsCode` lines 16–23)
- **Finding:**
  1. `19`'s `mark_used` CTE executes `UPDATE user_feedback SET applied_to_learning = TRUE WHERE applied_to_learning = FALSE AND created_at < NOW()`, marking **all** rows consumed every Sunday even for topics with `< 5` votes (`min_feedback_samples`) or `target_type <> 'article'`.
  2. `04` includes `research_topics.priority_weight` only as prompt text and never multiplies it into the deterministic `overall` score calculation.
- **Impact:** Low-volume topics can never accumulate 5 samples across weeks, feedback on `research_result`/`event`/`opportunity` is silently dropped, and adjusted topic weights never influence deterministic triage ranking.
- **Recommended Fix:** Restrict `mark_used` to `feedback_id`s belonging to topics updated in `upd`, join `research_result`/`event` feedback back to topics, and apply a bounded topic-weight multiplier in `04`'s deterministic score formula.

### H-04: `21_error_recovery_engine` reaps active `report_outbox` retries prematurely using `created_at`
- **File:** `workflows/21_error_recovery_engine.json` (`Recover Stuck Jobs & Release Stale Claims`, `reaped_outbox` CTE)
- **Finding:** Resets rows matching `WHERE status = 'sending' AND created_at < NOW() - INTERVAL '20 minutes'`.
- **Impact:** During exponential backoff retries (5m -> 15m -> 45m), `created_at` is already >20 minutes old. If the 15-minute reaper fires while `18_email_delivery_engine` is mid-SMTP-send, it resets `status = 'retry_scheduled'`, allowing a duplicate email send.
- **Recommended Fix:** Add `sending_started_at TIMESTAMPTZ` to `report_outbox` (stamped by `18` upon claiming) and reap on `sending_started_at < NOW() - INTERVAL '20 minutes'`.

### H-05: Unescaped untrusted strings interpolated into HTML alert emails (`14`, `20`, `21`)
- **Files & Locations:**
  - `workflows/14_executive_synthesis_engine.json` -> `Queue High-Priority Alert in Outbox` (`queryReplacement`)
  - `workflows/20_system_health_monitor.json` -> `Queue Deduplicated Health Alert` (`queryReplacement`)
  - `workflows/21_error_recovery_engine.json` -> `Log Error & Queue Failure Alert` (`query`)
- **Finding:** `14` interpolates `canonical_url` raw into `<a href="...">` without scheme check/quote escaping and strips `[<>&]` instead of escaping `executive_summary`; `20` interpolates `issues` unescaped into `<li>`; `21` interpolates raw `$2`, `$4`, `$7` error strings (which may echo untrusted external HTTP HTML) into `<p>`/`<pre>`.
- **Impact:** Contradicts `documentation/SECURITY.md` ("Escaping untrusted email content") and permits HTML injection in operator alert emails.
- **Recommended Fix:** Apply the strict `esc()` + `safeHref()` sanitizer used in `15` inside upstream Code nodes in `14`, `20`, and `21`.

### H-06: `22_admin_configuration` bypasses `configuration.requires_approval` and lacks Postgres error handling
- **File:** `workflows/22_admin_configuration.json` (`Update Runtime Configuration` and all 6 Postgres nodes)
- **Finding:** `seed_data.sql` flags 5 sensitive config keys with `requires_approval = TRUE` and `documentation/MAINTENANCE.md` instructs reviewing `audit_logs WHERE approval_status = 'pending'`, yet `22` applies every config update immediately as `auto_applied`. None of the 6 Postgres nodes set `onError: "continueErrorOutput"`.
- **Impact:** Approval-gated configuration changes bypass governance, and malformed payloads (missing `name`, invalid `entity_type`) cause unhandled HTTP 500/webhook timeouts instead of structured 400 JSON errors.
- **Recommended Fix:** Enforce `requires_approval` (insert `pending` in `audit_logs` + add `approve_config_change` action), validate payload fields in `Validate Admin Action & Payload`, and connect Postgres error outputs to `Respond Admin JSON`.

### H-07: `Merge` (v3, `append`) across mutually exclusive `IF` branches in `07`–`11`
- **Files:** `workflows/07_research_analyst_agent.json` through `workflows/11_opportunity_discovery_agent.json` (`Merge Valid Output`).
- **Finding:** `Merge Valid Output` receives input 0 from `Is Valid JSON?` (true) and input 1 from `Repair Succeeded?` (true), which are mutually exclusive.
- **Impact:** Fragile pattern across n8n minor upgrades (can stall or lose paired-item references if execution order semantics change).
- **Recommended Fix:** Delete `Merge Valid Output` and wire both `Is Valid JSON?` (out 0) and `Repair Succeeded?` (out 0) directly into input 0 of `Format Agent Output`.

### H-08: Unresolved `REPLACE_WITH_WORKFLOW_ID_XX` placeholders across all 24 workflows
- **Files:** All 17 `executeWorkflow` nodes and 23 `settings.errorWorkflow` entries (`manifest.json` -> `manual_connections_required_after_import`).
- **Finding:** All cross-workflow IDs are placeholders requiring manual relinking after n8n import.
- **Impact:** Expected limitation of static n8n exports, but any single missed link causes runtime `Workflow does not exist` failures or drops global error alerts.
- **Recommended Fix:** Keep documented and provide an optional post-import helper script that resolves workflow names to live IDs via the n8n REST API.

---

## MEDIUM Findings (Schema/Prompt Drift, Missing Features, Misleading Validation)

### M-01: `tests/validation_report.json` is not reproducible from `tests/validate_platform.py` and overstates validation coverage
- **Files & Locations:** `tests/validation_report.json` (lines 4, 11–12, 22–23) & `tests/validate_platform.py`.
- **Finding:**
  1. `validation_report.json` includes `"sql_parameter_placeholder_parity_checked": true` and `"sql_placeholder_issues": 0`, yet `validate_platform.py` inside the ZIP has **no** SQL placeholder parity check—re-running `validate_platform.py` overwrites the file and removes those fields.
  2. `validation_report.json` sets `"js_syntax_issues": 0` alongside `"javascript_code_nodes_syntax_checked_with_node": false` (reporting `0` for an unexecuted check is misleading; should be `null`).
  3. `"node_schemas_verified_against_n8n_1_85_spec": true` is overstated: `validate_platform.py` only checks `node.type` and `node.typeVersion` against an 18-entry hardcoded dict, never validating parameter schemas (missing C-02 and C-03).
- **Recommended Fix:** Implement SQL placeholder, `workflowInputs`, `alwaysOutputData`, and `NODE_FUNCTION_ALLOW_BUILTIN` checks inside `validate_platform.py`, set unexecuted issue counts to `null`, and rename the flag to `node_types_and_versions_whitelisted`.

### M-02: Prompt files (`prompts/*.md`) diverge from embedded workflow prompts (`04`, `12`), and `14` discards 3 Agent 9 fields
- **Files & Locations:**
  - `prompts/triage.md` vs `workflows/04_ai_triage_engine.json` (`Prepare Triage Prompt`): `entities_detected` omitted from `04`.
  - `prompts/trend_analyst.md` vs `workflows/12_trend_detection_engine.json` (`Compute Deterministic Trend Scores & Z-Scores`): `classification`, `caveat`, `cross_cutting_themes`, and `overlooked_weak_signals` omitted from `12`.
  - `prompts/executive_synthesis.md` vs `workflows/14_executive_synthesis_engine.json` (`Deterministic Intelligence Scoring & Packaging`): `technical_implications`, `business_implications`, and `watchlist_items` are requested from Gemini but discarded before persistence.
- **Impact:** `prompts/` is out of sync with runtime prompts, output tokens are wasted, and `15`'s Watchlist section falls back to listing unverified items instead of Agent 9's watchlist.
- **Recommended Fix:** Synchronize `04` and `12` with `prompts/*.md` and persist Agent 9's `watchlist_items` and synthesized implications in `research_results`.

### M-03: Three database tables are never written by any workflow (`opportunity_evidence`, `prediction_outcomes`, `research_keywords`)
- **Files & Locations:** `database/schema.sql`, `workflows/11_opportunity_discovery_agent.json` (`Persist Domain Records`), `workflows/17_monthly_intelligence_report.json`, `workflows/22_admin_configuration.json`.
- **Finding:** `11` discards Agent 6's `evidence_urls` instead of writing `opportunity_evidence`; no workflow evaluates due `historical_predictions` to populate `prediction_outcomes`; `22` has no keyword management actions for `research_keywords`.
- **Impact:** Opportunity evidence provenance is unrecorded, monthly prediction calibration stays permanently `"Pending evaluation"`, and search queries cannot be managed via Admin API.
- **Recommended Fix:** Insert `opportunity_evidence` in `11`, add a monthly prediction-evaluation step before `17`, and add `add_keyword`/`remove_keyword` actions to `22`.

### M-04: Agent 7 (`12`) and Agent 8 (`14`) never log to `agent_runs`, `14` lacks JSON repair, and `04`/`14` hardcode LLM pricing
- **Files & Locations:** `workflows/04_ai_triage_engine.json`, `workflows/12_trend_detection_engine.json`, `workflows/14_executive_synthesis_engine.json`.
- **Finding:** Agent 7 and Agent 8 executions are omitted from `agent_runs`; `14` has no controlled JSON-repair retry for Agent 8 or Agent 9; `04` (`0.15/0.60`) and `14` (`1.25/10.0`) hardcode token pricing instead of reading `configuration.llm_pricing_usd_per_1m` (overstating cost ~10x when `14` runs on `gemini-2.5-flash`).
- **Impact:** Understated error rates and inaccurate 24h LLM cost estimates in `v_system_health_latest`.
- **Recommended Fix:** Log `agent_runs` for Agents 7 & 8, add JSON-repair retry to `14`, and look up pricing from `configuration.llm_pricing_usd_per_1m`.

### M-05: `12_trend_detection_engine` only computes `dimension_type = 'topic'`
- **File:** `workflows/12_trend_detection_engine.json` (`Calculate Multi-Window Quantitative Metrics`).
- **Finding:** Hardcodes `'topic'::text AS dimension_type` and never aggregates `entity`, `technology`, or `theme` despite `trend_snapshots` supporting all four.
- **Impact:** Company activity, technology acceleration, and open-source momentum are omitted from `trend_snapshots`.
- **Recommended Fix:** Add `UNION ALL` CTEs aggregating `monitored_entities` mentions and `github_observations` velocity.

### M-06: `24_research_paper_monitor` double-escapes `\\n` and `23`/`24` skip `sources` health updates
- **Files & Locations:** `workflows/24_research_paper_monitor.json` (`Parse arXiv Atom XML Entries`, `Log arXiv Fetch Success`, `Log arXiv Fetch Failure`) and `workflows/23_github_intelligence.json`.
- **Finding:** `24` uses `\\n` inside a JS template literal (storing literal `\n` strings in `articles.content`) and never updates `sources.last_successful_fetch` / `last_error` / `consecutive_failures`. `23` never logs to `source_fetch_logs`, never updates `sources`, and leaves `github_observations.recent_commits_count` at `0`.
- **Impact:** Corrupted newline formatting in arXiv abstracts, stale source health metadata, and missing commit telemetry.
- **Recommended Fix:** Replace `\\n` with `\n` in `24`, update `sources` in `23` and `24`, and query recent commits in `23`.

### M-07: `deployment/backup.sh` logs that it exports credentials metadata but only exports workflows
- **File:** `deployment/backup.sh` (lines 16–19).
- **Finding:** Echoes `"Exporting encrypted n8n workflows & credentials metadata..."` while only running `n8n export:workflow --all`.
- **Impact:** Misleading backup log; no standalone encrypted credentials JSON export is created.
- **Recommended Fix:** Add `n8n export:credentials --all --output=/tmp/creds_export.json` (with `chmod 600`) or update line 16 to reflect workflows-only export.

### M-08: Unused `AIP_BASE_URL` in `docker-compose.yml`, host-only `POSTGRES_APP_*` vars, and `restore.sh` role-grant gap
- **Files & Locations:** `deployment/docker-compose.yml` (line 82), `deployment/.env.example` (lines 20–21), `deployment/restore.sh` (lines 24–28).
- **Finding:** `AIP_BASE_URL` is unused across all workflows; `POSTGRES_APP_USER`/`POSTGRES_APP_PASSWORD` are not passed to containers (used only in Step 7 manual SQL); `restore.sh` uses `pg_restore --clean --no-owner` without recreating `aip_app_user` role or DML grants on a fresh VPS.
- **Impact:** Unused config noise and broken app-user permissions after bare-metal disaster recovery.
- **Recommended Fix:** Remove or use `AIP_BASE_URL`, comment host-only `.env` variables, and add idempotent role/grant verification to `restore.sh`.

### M-09: No pagination in `01_intelligence_collector` and dead `existing_url` CTE in `02_source_normalizer`
- **Files & Locations:** `workflows/01_intelligence_collector.json` (`Fetch Brave Search API`, `Fetch Hacker News Algolia`), `workflows/02_source_normalizer.json` (`Upsert Canonical Article & Provenance`).
- **Finding:** `01` fetches only page 1 with no pagination safeguard; `02` defines an unused `existing_url` CTE.
- **Impact:** High-volume topics beyond page 1 are missed; dead CTE performs an unnecessary lookup on every article upsert.
- **Recommended Fix:** Add bounded pagination (`max_pages`) to `01` and remove `existing_url` CTE from `02`.

---

## LOW Findings (Docs, Templates, Maintainability)

### L-01: Wrong `manifest.json` key name in `documentation/TROUBLESHOOTING.md`
- **File:** `documentation/TROUBLESHOOTING.md` (line 5).
- **Finding:** References `manifest.json -> manual_connections_required` instead of `manual_connections_required_after_import`.
- **Impact:** Minor lookup friction during manual post-import wiring.
- **Recommended Fix:** Correct to `manual_connections_required_after_import`.

### L-02: Hardcoded sample domain in `deployment/reverse-proxy/nginx-aip.conf`
- **File:** `deployment/reverse-proxy/nginx-aip.conf` (lines 4, 10, 12–13).
- **Finding:** Hardcodes `intel.yourdomain.com` in four places with no replacement banner comment.
- **Impact:** Reloading Nginx without editing breaks TLS paths and host routing.
- **Recommended Fix:** Add a clear replacement comment at top of file.

### L-03: Duplicated Gemini JSON parsing & repair logic across `07`–`11`
- **Files:** `workflows/07_research_analyst_agent.json` through `workflows/11_opportunity_discovery_agent.json`.
- **Finding:** Identical JSON parser, repair loop, and failure classifier nodes are duplicated verbatim across 5 workflows.
- **Impact:** Higher maintenance overhead when updating Gemini API handling or pricing tables.
- **Recommended Fix:** Extract a shared `00_gemini_structured_call.json` sub-workflow.

### L-04: `deployment/healthcheck.sh` treats missing (`no_snapshot`) or stale health snapshots as healthy (`exit 0`)
- **File:** `deployment/healthcheck.sh` (lines 11–16).
- **Finding:** Only exits non-zero when `overall_status = 'critical'`; returns `0` if `system_health` is empty or days stale.
- **Impact:** External monitors miss a stopped `20_system_health_monitor` schedule.
- **Recommended Fix:** Verify `checked_at >= NOW() - INTERVAL '30 minutes'` and return non-zero on stale or degraded states.

---

## Recommended Fix Sequence (Before Re-Packaging)
1. **Unblock boot & core execution (C-01 – C-05):** Add `NODE_FUNCTION_ALLOW_BUILTIN=crypto`, add `CREATE SCHEMA IF NOT EXISTS n8n_internal;` to migrations, fix all 17 `executeWorkflow` `workflowInputs`, enable `alwaysOutputData: true` on empty-capable Postgres nodes, and set `02 -> 03` to per-item mode (`mode: "each"`).
2. **Fix runtime, data-integrity, and security bugs (H-01 – H-07):** Guard conditional `$('...')` reads, fix `06` fetch index alignment, fix `19`'s `mark_used` CTE and wire topic weights into `04`, add `sending_started_at` to `report_outbox` for `21`, HTML-escape alert emails in `14`/`20`/`21`, enforce `requires_approval` + error handling in `22`, and remove `Merge Valid Output` in `07`–`11`.
3. **Close schema, prompt, and validation gaps (M-01 – M-09 & L-01 – L-04):** Make `validate_platform.py` honestly match `validation_report.json`, sync `prompts/*.md` with `04`/`12`/`14`, populate `opportunity_evidence` and `prediction_outcomes`, log Agents 7 & 8 to `agent_runs`, fix `24`'s `\\n`, and align `backup.sh`/`restore.sh`/`TROUBLESHOOTING.md`.

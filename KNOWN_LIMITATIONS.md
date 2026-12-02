# Known Limitations, Untested Boundaries & Manual Configuration

## 1. Static Validation vs. Runtime Testing (Transparency)
- **Validated programmatically in this build environment (`tests/validate_platform.py` -> `tests/validation_report.json`):**
  - JSON syntax across all 27 JSON files (24 workflows, `manifest.json`, `tests/sample_articles.json`, `tests/validation_report.json`).
  - Native n8n v2.45.4 node type & version whitelisting across all 322 nodes (0 community nodes, 0 unknown nodes).
  - Workflow graph integrity (433 edges): unique UUIDs, valid targets, dual-branch coverage on every `IF`, `SplitInBatches`, and `onError: continueErrorOutput` node (0 errors, 0 warnings).
  - `executeWorkflow` v1.2 `workflowInputs.mappingMode = "autoMapInputData"` passthrough check and `02 -> 03` per-item `mode = "each"`.
  - Postgres `alwaysOutputData: true` checks on 0-row-capable lookup, claim, and loop nodes; SQL `$1..$N` placeholder parity and `INSERT` column existence against `database/schema.sql`.
  - Deployment checks: `NODE_FUNCTION_ALLOW_BUILTIN: "crypto"` in `docker-compose.yml`, `CREATE SCHEMA IF NOT EXISTS n8n_internal` in migrations, `bash -n` syntax on `backup.sh`/`restore.sh`/`healthcheck.sh`, and `python3 -m py_compile` on `validate_platform.py` and `link_workflows.py`.
  - Secret scanning (0 hardcoded secrets), manifest credential/env-var parity, and prompt-to-workflow synchronization.
- **NOT executed in this build environment (must be verified on the target VPS):**
  - Live import into a running n8n instance (`live_n8n_import_tested: false`).
  - Live execution against a running PostgreSQL 16 + pgvector database (`live_n8n_runtime_tested: false`).
  - Live external API calls to Google Gemini, Brave Search, GitHub, arXiv, RSS feeds, or SMTP (`live_external_api_integration_tested: false`).
  - JavaScript AST syntax check via `node --check` on Code nodes (`javascript_code_nodes_syntax_checked_with_node: false`, `js_syntax_issues: null` because Node.js is unavailable in this Python sandbox).

## 2. Mandatory Post-Import Configuration
Importing workflow JSONs into n8n does not create credentials or preserve cross-workflow database IDs:
1. **Create 6 n8n Credentials manually** (`AIP PostgreSQL`, `Gemini API Header Auth`, `Brave Search API Header Auth`, `GitHub API Header Auth`, `AIP SMTP`, `Admin Webhook Header Auth`) and bind them on imported nodes.
2. **Resolve all `REPLACE_WITH_WORKFLOW_ID_XX` placeholders** across all 17 `Execute Sub-workflow` nodes and 23 `Error Workflow` settings — either manually via UI (`manifest.json -> manual_connections_required_after_import`) or automatically via `deployment/link_workflows.py` using your n8n Public API key.
3. **Configure `deployment/.env`** with real domain, passwords, `N8N_ENCRYPTION_KEY`, and SMTP sender/recipient emails, and update `configuration.email_recipients`.

## 3. Technical & Operational Constraints
- **Embedding Model Naming:** `GEMINI_EMBEDDING_MODEL` defaults to `gemini-embedding-001` (`outputDimensionality: 768`). Update `.env` if Google rotates embedding model IDs; `03` and `13` fall back to PostgreSQL `pg_trgm` + `tsvector` if embeddings fail.
- **Paywalled & JS-Hydrated Pages:** `06_source_discovery_agent` uses plain HTTP fetching without headless Chromium or paywall bypassing; blocked pages fall back to Brave `extra_snippets`.
- **Duplicated Gemini Helper Boilerplate (`L-03`):** Workflows `07`–`11` intentionally remain self-contained per-agent sub-workflows (preserving the existing modular architecture without introducing an extra hop); consolidating into a shared Gemini call wrapper remains a future optional refactor.
- **Free-Tier Gemini Quotas:** Start with `GEMINI_SYNTHESIS_MODEL=gemini-2.5-flash` and lower `max_research_jobs_per_run` if operating on free-tier RPM limits.

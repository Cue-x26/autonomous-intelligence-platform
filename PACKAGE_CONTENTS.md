# Package Contents — Autonomous AI Intelligence & Research Platform

Total packaged files: **69**

| File Path | Purpose |
| :--- | :--- |
| `AUDIT_REPORT.md` | Initial forensic static audit report identifying 26 issues across the original package. |
| `FINAL_STATUS.md` | Concise release status stating what works, what was tested locally, and what requires VPS testing. |
| `KNOWN_LIMITATIONS.md` | Transparent list of static vs. runtime validation boundaries, manual setup steps, and operational constraints. |
| `PACKAGE_CONTENTS.md` | Complete inventory of all packaged project files and their purposes. |
| `REPAIR_REPORT.md` | Log of all Critical, High, Medium, and Low static-audit repairs and validation results. |
| `RUNTIME_READINESS_REPORT.md` | Runtime-readiness audit & post-optimization verification report (30/30 local checks passed + 11-gate VPS checklist). |
| `database/migrations/001_initial_schema.sql` | Core 25 normalized tables + n8n_internal schema creation. |
| `database/migrations/002_pgvector_and_indexes.sql` | pgvector extension, 768-dim embedding columns, HNSW cosine indexes, GIN full-text & pg_trgm fallback indexes. |
| `database/migrations/003_advanced_intelligence.sql` | GitHub time-series observations table, provenance research graph table, and live system health view. |
| `database/migrations/004_audit_repairs.sql` | Audit repair migration adding report_outbox.sending_started_at and Agent 9 research_results persistence columns. |
| `database/migrations/005_vps_optimization.sql` | Single-VPS optimization migration adding uq_research_jobs_active_event duplicate-event guard and retention indexes. |
| `database/rollback.sql` | Full teardown script for safely dropping all platform tables and views. |
| `database/schema.sql` | Consolidated 27-table PostgreSQL 16 + pgvector schema (Migrations 001–005) and v_system_health_latest view. |
| `database/seed_data.sql` | Initial runtime configuration (VPS limits, $2/day LLM budget, gemini-embedding-001), 15 topics, keywords, entities, and 12 sources. |
| `deployment/.env.example` | Environment variable template with placeholders, gemini-embedding-001 default, and host-only labels (no secrets). |
| `deployment/backup.sh` | Disk-checked, archive-verified PostgreSQL dump + n8n workflows & encrypted credentials backup script (14-day retention). |
| `deployment/docker-compose.yml` | Single-VPS Docker Compose stack (tuned PostgreSQL 16 pgvector, localhost-bound n8n 2.45.4, Caddy 2.9 HTTPS, zero Redis). |
| `deployment/healthcheck.sh` | External VPS healthcheck validating n8n /healthz and fresh (<=30m) PostgreSQL system_health status. |
| `deployment/link_workflows.py` | Optional post-import n8n REST API script to auto-resolve REPLACE_WITH_WORKFLOW_ID_XX placeholders. |
| `deployment/restore.sh` | Pre-verified PostgreSQL restore script with idempotent least-privilege role/grant restoration and ANALYZE. |
| `deployment/reverse-proxy/Caddyfile` | Automatic HTTPS reverse proxy configuration for Caddy. |
| `deployment/reverse-proxy/nginx-aip.conf` | Alternative HTTPS reverse proxy configuration for Nginx. |
| `documentation/API_CONFIGURATION.md` | Required API keys, official endpoints, model env routing, and n8n credential matrix. |
| `documentation/ARCHITECTURE.md` | System design philosophy, Mermaid architecture diagram, and module mapping. |
| `documentation/IMPLEMENTATION_GUIDE.md` | 19-step VPS deployment, DB initialization, credential setup, and import/auto-linking runbook. |
| `documentation/MAINTENANCE.md` | Safe n8n upgrades, credential rotation, VPS resource/cost controls, automatic pruning, and weekly SQL checks. |
| `documentation/README.md` | Top-level package overview and quick-start pointers. |
| `documentation/SECURITY.md` | Threat model, SSRF defenses, prompt-injection containment, HTML escaping, builtin allowlist, and approval governance. |
| `documentation/TROUBLESHOOTING.md` | Diagnosis and remediation for sub-workflow links, 429 rate limits, embeddings, stuck jobs, and SMTP failures. |
| `manifest.json` | Machine-readable platform & final file manifest (dependencies, credentials, schedules, VPS profile, complete file list). |
| `prompts/business_strategist.md` | System prompt and JSON schema for Agent 5 (Business Strategist). |
| `prompts/executive_synthesis.md` | System prompt and JSON schema for Agent 9 (Executive Synthesis). |
| `prompts/opportunity_discovery.md` | System prompt and JSON schema for Agent 6 (Opportunity Discovery). |
| `prompts/red_team.md` | System prompt and JSON schema for Agent 8 (Red-Team Reviewer). |
| `prompts/research_analyst.md` | System prompt and JSON schema for Agent 1 (Research Analyst). |
| `prompts/technical_analyst.md` | System prompt and JSON schema for Agent 4 (Technical Analyst). |
| `prompts/trend_analyst.md` | System prompt and JSON schema for Agent 7 (Quantitative-Grounded Trend Analyst). |
| `prompts/triage.md` | System prompt and JSON schema for AI Triage scoring. |
| `prompts/verification.md` | System prompt and JSON schema for Agent 3 (Fact Verification Auditor). |
| `tests/runtime_readiness_audit.py` | Reproducible local contract & mock-simulation runtime-readiness audit harness (30 checks across 10 domains). |
| `tests/runtime_readiness_results.json` | Reproducible machine-readable output generated directly by tests/runtime_readiness_audit.py. |
| `tests/sample_articles.json` | Sample JSON fixtures covering valid articles, duplicates, multi-source clustering, prompt injection, missing dates, and SSRF. |
| `tests/test_cases.md` | 20 end-to-end verification test cases with inputs, expected behaviors, outputs, and DB states. |
| `tests/validate_platform.py` | Comprehensive Python static auditor verifying JSON, node types/versions, graph wiring, passthroughs, SQL parity, deployment config, and secrets. |
| `tests/validation_report.json` | Reproducible machine-readable output generated directly by tests/validate_platform.py. |
| `workflows/01_intelligence_collector.json` | 01 - Intelligence Collector — Rate-limited multi-source collector (Brave Search, Hacker News, RSS feeds, public APIs) |
| `workflows/02_source_normalizer.json` | 02 - Source Normalizer — SSRF URL guard, tracking-param stripping, SHA-256 & syndication fingerprinting, canonical upsert |
| `workflows/03_deduplication_engine.json` | 03 - Deduplication & Event Clustering Engine — 4-layer dedup (URL, SHA-256 hash/syndication, pgvector cosine + pg_trgm fallback, event clustering) |
| `workflows/04_ai_triage_engine.json` | 04 - AI Triage Engine — Atomic article claiming with duplicate-event pre-triage skip, daily LLM budget check, Gemini Flash triage (thinkingBudget=0), bounded topic multiplier, and active-event deduplicated queueing |
| `workflows/05_research_orchestrator.json` | 05 - Research Orchestrator — Lease-safe queue consumer (max 3/run, daily LLM budget check, per-job 30m lease renewal, Agent 1 short-circuit, Retry-After backoff) orchestrating memory + 8 specialist agents |
| `workflows/06_source_discovery_agent.json` | 06 - Source Discovery Agent (Agent 2) — Brave corroboration search, SSRF-safe article fetch, source tiering (1-5), evidence persistence |
| `workflows/07_research_analyst_agent.json` | 07 - Research Analyst Agent (Agent 1) — Investigates what happened, organizations, genuine novelty, historical delta, extracts claims |
| `workflows/08_fact_verification_agent.json` | 08 - Fact Verification Agent (Agent 3) — Audits claims against primary/secondary sources, flags syndication & contradictions, persists research_claims |
| `workflows/09_technical_analysis_agent.json` | 09 - Technical Analysis Agent (Agent 4) — Evaluates architecture, stack, maturity, limitations, alternatives, and integration hooks |
| `workflows/10_business_strategy_agent.json` | 10 - Business Strategy Agent (Agent 5) — Evaluates target customers, markets, moats, monetization (no fabricated TAM), and company movements |
| `workflows/11_opportunity_discovery_agent.json` | 11 - Opportunity Discovery Agent (Agent 6) — Generates concrete MVP opportunities with validation checklists and deterministic 8-axis scoring |
| `workflows/12_trend_detection_engine.json` | 12 - Trend Detection Engine (Agent 7) — Volume-adjusted 1d/7d/30d/90d/180d SQL metrics across topic/entity/technology + z-score anomalies + Agent 7 interpretation & agent_runs logging |
| `workflows/13_historical_memory_engine.json` | 13 - Historical Memory Engine — Hybrid pgvector + FTS retrieval of prior research, predictions, rejected claims, trends, and opportunities |
| `workflows/14_executive_synthesis_engine.json` | 14 - Executive Synthesis Engine (Agents 8 & 9 + Scoring) — Runs Agent 8 Red-Team (logged), Agent 9 Synthesis (with JSON repair), deterministic scoring, persists tech/biz implications & watchlist, predictions, graph edges, and escaped HP alerts |
| `workflows/15_daily_intelligence_digest.json` | 15 - Daily Intelligence Digest (08:00 IST) — Generates 10-section escaped mobile HTML daily briefing with yesterday delta and idempotent outbox insert |
| `workflows/16_weekly_intelligence_report.json` | 16 - Weekly Intelligence Report — Generates 7-day trends, top opportunities, conclusion reversals, and next-week watchlist |
| `workflows/17_monthly_intelligence_report.json` | 17 - Monthly Intelligence Report & Prediction Audit — Evaluates due historical_predictions into prediction_outcomes, then generates 30/90/180d shifts, GitHub velocity, opportunity backlog, and prediction calibration report |
| `workflows/18_email_delivery_engine.json` | 18 - Email Delivery Engine (Outbox) — Transactional outbox SMTP email sender with atomic claiming and exponential backoff |
| `workflows/19_feedback_learning_engine.json` | 19 - Feedback & Bounded Adaptive Learning Engine — Authenticated feedback webhook + weekly +/-5% bounded topic weight tuning with audit logs |
| `workflows/20_system_health_monitor.json` | 20 - System Health Monitor — Live PostgreSQL telemetry measurement, health snapshots, and threshold-based deduplicated alerts |
| `workflows/21_error_recovery_engine.json` | 21 - Error Monitoring & Recovery Engine — Global n8n Error Workflow + 15m stuck-job/outbox lease reaper + daily 03:00 IST bounded storage pruning |
| `workflows/22_admin_configuration.json` | 22 - Admin Configuration API (Authenticated) — Authenticated admin webhook for topics, keywords, sources, entities, approval-gated config updates, manual triggers, and health |
| `workflows/23_github_intelligence.json` | 23 - GitHub Repository Intelligence — Tracks stars, forks, releases, 7-day commits, and deterministic velocity deltas across monitored GitHub repos with source_fetch_logs telemetry |
| `workflows/24_research_paper_monitor.json` | 24 - Research Paper Monitor (arXiv) — Monitors arXiv AI/Agent/Security categories via Atom API and feeds Tier-1 papers into normalizer |

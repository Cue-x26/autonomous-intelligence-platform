# Autonomous AI Intelligence & Research Platform (n8n + PostgreSQL/pgvector + Gemini + Brave)

Production-oriented, self-hosted autonomous intelligence platform engineered on **n8n v2.45.4**, **PostgreSQL 16 + pgvector**, **Google Gemini API**, **Brave Search API**, and **SMTP** transactional outbox delivery.

## Package Structure
- `workflows/` — 24 modular, importable n8n workflow JSON files (`01` through `24`).
- `database/` — Normalized 27-table PostgreSQL schema, incremental migrations (`001`–`003`), seed data (15 topics, 12 sources, monitored entities), and rollback script.
- `deployment/` — Hardened single-VPS Docker Compose stack (PostgreSQL + n8n + Caddy HTTPS), `.env.example`, Nginx alternative, backup/restore/healthcheck scripts.
- `prompts/` — Version-controlled system prompts and strict JSON schemas for all 9 specialized AI agents.
- `tests/` — 20 end-to-end test cases, sample fixtures, automated audit script (`validate_platform.py`), and machine-readable `validation_report.json`.
- `documentation/` — Architecture (Mermaid), Implementation Guide, Security, API Configuration, Troubleshooting, and Maintenance guides.
- `manifest.json` — Complete machine-readable dependency, credential, schedule, and import-order manifest.

## Quick Start
1. Review `documentation/IMPLEMENTATION_GUIDE.md` for the exact 19-step VPS deployment sequence.
2. Review `documentation/API_CONFIGURATION.md` to obtain Gemini, Brave, GitHub, and SMTP credentials.
3. Deploy with `docker compose up -d`, initialize PostgreSQL, create the 6 n8n credentials, import workflows in manifest order, connect sub-workflow IDs, and run the smoke tests in `tests/test_cases.md`.

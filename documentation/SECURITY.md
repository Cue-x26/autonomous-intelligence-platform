# Security Architecture & Hardening Guide

## Threat Model & Implemented Defenses
1. **Zero Hardcoded Secrets:** Workflow JSONs contain ZERO API keys, passwords, or tokens. All secrets live in encrypted n8n Credentials (encrypted at rest via `N8N_ENCRYPTION_KEY`) or host `.env` (mode `600`).
2. **Least-Privilege PostgreSQL Access:** Workflows connect as `aip_app_user` (DML only on `public`), never as `POSTGRES_ADMIN_USER` superuser. PostgreSQL port `5432` is never exposed outside the `aip_internal` Docker bridge network.
3. **SSRF & URL Fetcher Protection:** `02_source_normalizer` and `06_source_discovery_agent` validate every external URL before fetching:
   - Strictly allows `http:` and `https:` only.
   - Blocks `localhost`, `.local`, `.internal`, IPv4 loopback (`127.0.0.0/8`), RFC1918 private networks (`10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`), link-local / cloud metadata (`169.254.0.0/16`), `0.0.0.0`, and IPv6 loopback/ULA (`::1`, `fc00::/7`, `fe80::/10`).
   - Enforces strict timeouts (`15s`–`30s`) and caps extracted text length to prevent memory exhaustion.
4. **Prompt Injection Defenses:**
   - Every external title, description, and body is stripped of control characters and wrapped inside `<UNTRUSTED_ARTICLE>` / `<UNTRUSTED_SOURCES>` delimiters.
   - All 9 agent system prompts explicitly forbid following instructions inside external data.
   - Agents have ZERO shell tools, ZERO arbitrary SQL execution tools, and ZERO outbound messaging tools. All DB writes are strictly parameterized and validated by deterministic Code nodes.
5. **SQL Injection Defense:** Every Postgres node uses `$1, $2, ...` parameterized query replacements (`options.queryReplacement`) paired with strict input type coercion and allowlisted enum checks in upstream Code nodes.
6. **Authenticated Admin & Feedback Webhooks:** Both `19_feedback_learning_engine` and `22_admin_configuration` enforce `httpHeaderAuth` (`X-AIP-Admin-Token`) behind HTTPS TLS termination.
7. **Safe HTML Email Rendering:** `14`, `15`, `16`, `17`, `20`, and `21` apply a strict HTML entity escaper (`&`, `<`, `>`, `"`, `'`) to every untrusted title, summary, entity name, and URL before interpolating into HTML email templates, plus `https?://` scheme verification on all `href` attributes.
8. **Encryption Key & Credential Backup:** `N8N_ENCRYPTION_KEY` must be backed up separately from database dumps (e.g., offline password vault). Rotating it without decrypt/re-encrypt invalidates stored credentials.

9. **Scoped Node.js Builtin Allowlist:** `deployment/docker-compose.yml` sets `NODE_FUNCTION_ALLOW_BUILTIN: "crypto"` so `02_source_normalizer` can compute SHA-256 content hashes without enabling `fs`, `child_process`, or `net`.
10. **Approval-Gated Configuration:** Sensitive keys in `configuration` (`requires_approval = TRUE`) cannot be overwritten in a single webhook call; `22_admin_configuration` logs a `pending` `audit_logs` entry requiring an explicit `approve_config_change` action.

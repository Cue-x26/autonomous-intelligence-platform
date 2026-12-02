# API Keys & Credential Configuration Guide

| Credential Name in n8n | Credential Type | Provider & Where to Obtain | Exact Configuration |
| :--- | :--- | :--- | :--- |
| `AIP PostgreSQL` | Postgres | Self-hosted Docker container `aip_postgres` | Host: `postgres`, Port: `5432`, Database: `aip_intelligence`, User: `aip_app_user`, Password: `<POSTGRES_APP_PASSWORD>` |
| `Gemini API Header Auth` | Header Auth | Google AI Studio (`aistudio.google.com/apikey`) | Header Name: `x-goog-api-key`, Value: `<GEMINI_API_KEY>` |
| `Brave Search API Header Auth` | Header Auth | Brave Search API (`api.search.brave.com`) | Header Name: `X-Subscription-Token`, Value: `<BRAVE_API_KEY>` |
| `GitHub API Header Auth` | Header Auth | GitHub Fine-Grained PAT (Public repo read-only) | Header Name: `Authorization`, Value: `Bearer <GITHUB_PAT>` |
| `AIP SMTP` | SMTP | Resend SMTP, Brevo, Amazon SES, Postmark, or Gmail App Password | Host, Port `587` (STARTTLS) or `465` (SSL), User, Password |
| `Admin Webhook Header Auth` | Header Auth | Self-generated (`openssl rand -hex 32`) | Header Name: `X-AIP-Admin-Token`, Value: `<GENERATED_TOKEN>` |

## Official API Endpoints Used
- **Google Gemini Generate:** `POST https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent`
- **Google Gemini Embeddings:** `POST https://generativelanguage.googleapis.com/v1beta/models/{embedding_model}:embedContent`
- **Brave Web Search:** `GET https://api.search.brave.com/res/v1/web/search`
- **Hacker News (Algolia Official Search API):** `GET https://hn.algolia.com/api/v1/search_by_date`
- **arXiv Official API:** `GET https://export.arxiv.org/api/query`
- **GitHub REST API:** `GET https://api.github.com/repos/{owner}/{repo}` (and `/releases`, `/commits`)
- **Hugging Face Daily Papers Public API:** `GET https://huggingface.co/api/daily_papers`

## Model Configuration via Environment Variables
Set in `deployment/.env`:
- `GEMINI_TRIAGE_MODEL=gemini-2.5-flash` (fast, economical structured triage)
- `GEMINI_RESEARCH_MODEL=gemini-2.5-flash` (specialist agents)
- `GEMINI_SYNTHESIS_MODEL=gemini-2.5-pro` (high-reasoning Red-Team & Executive Synthesis; set to `gemini-2.5-flash` on free tier)
- `GEMINI_EMBEDDING_MODEL=gemini-embedding-001` (update to `gemini-embedding-001` if Google deprecates `gemini-embedding-001`; `outputDimensionality: 768` keeps pgvector `vector(768)` compatible!)

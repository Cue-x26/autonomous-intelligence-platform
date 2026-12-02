-- Initial Seed Data: Configuration, 15 Topics, Keywords, Monitored Entities, Multi-Source Registry
BEGIN;

-- Runtime configuration parameters (no secrets!)
INSERT INTO configuration (config_key, config_value, category, description, requires_approval) VALUES
('triage_weights', '{"relevance": 0.25, "novelty": 0.20, "technical_impact": 0.20, "business_impact": 0.20, "urgency": 0.10, "source_credibility": 0.05}', 'scoring', 'Weighted formula for AI triage priority score', TRUE),
('intelligence_score_weights', '{"relevance": 0.25, "novelty": 0.20, "impact": 0.20, "urgency": 0.15, "source_credibility": 0.10, "corroboration": 0.10}', 'scoring', 'Deterministic overall intelligence ranking formula', TRUE),
('triage_research_threshold', '{"min_overall_priority": 65, "deep_research_priority": 82}', 'thresholds', 'Minimum triage score to enqueue research job and deep research threshold', TRUE),
('dedup_thresholds', '{"semantic_duplicate_cosine": 0.92, "event_cluster_cosine": 0.80, "trigram_fallback_similarity": 0.45}', 'deduplication', 'Cosine similarity thresholds for pgvector dedup and clustering', TRUE),
('operational_limits', '{"max_articles_per_collector_run": 100, "max_triage_batch": 15, "max_research_jobs_per_run": 3, "job_lease_minutes": 30, "max_daily_llm_cost_usd": 2.00, "max_article_fetch_bytes": 524288, "max_report_items": 10}', 'limits', 'Resource, cost, and concurrency guardrails', FALSE),
('schedule_config', '{"timezone": "Asia/Kolkata", "collection_interval_hours": 6, "research_interval_minutes": 30, "daily_digest_hour": 8, "daily_digest_minute": 0}', 'schedule', 'Documented schedule configuration (sync with n8n Schedule Triggers)', FALSE),
('alert_thresholds', '{"high_priority_score": 88, "max_dead_letter_jobs": 3, "max_gemini_error_rate_pct": 20, "max_brave_error_rate_pct": 25, "collector_stale_hours": 14}', 'monitoring', 'Thresholds for health and high-priority alerts', FALSE),
('llm_pricing_usd_per_1m', '{"gemini-2.5-flash": {"input": 0.15, "output": 0.60}, "gemini-2.5-pro": {"input": 1.25, "output": 10.00}, "gemini-embedding-001": {"input": 0.15, "output": 0.00}}', 'cost', 'Configurable estimate table for LLM cost tracking (update per official Google AI pricing)', FALSE),
('feedback_learning_bounds', '{"max_weight_delta_per_cycle": 0.05, "min_feedback_samples": 5, "min_weight": 0.25, "max_weight": 3.00}', 'learning', 'Safety bounds preventing single-event config drift', TRUE),
('email_recipients', '{"primary": "CHANGE_ME@example.com", "alerts": "CHANGE_ME@example.com"}', 'delivery', 'Report and alert recipients (override via env SMTP_TO_EMAIL or Admin API)', FALSE)
ON CONFLICT (config_key) DO NOTHING;

-- 15 Core Research Topics
INSERT INTO research_topics (slug, name, description, priority_weight) VALUES
('artificial-intelligence', 'Artificial intelligence', 'Foundation models, reasoning, multimodal systems, and AI breakthroughs', 1.50),
('ai-agents', 'AI agents', 'Autonomous multi-agent architectures, tool use, memory, and orchestration', 1.60),
('agentic-automation', 'Agentic automation', 'Workflow automation, n8n, MCP, browser agents, and enterprise process automation', 1.55),
('llm-infrastructure', 'LLM infrastructure', 'Inference engines, quantization, vector databases, evaluation, and observability', 1.35),
('developer-tools', 'Developer tools', 'AI coding assistants, IDEs, CLIs, SDKs, testing, and DevOps tooling', 1.30),
('open-source-software', 'Open-source software', 'Open-weight models, major open-source releases, and license shifts', 1.30),
('ai-startups', 'AI startups', 'Notable launches, seed/Series A-C announcements, and new product categories', 1.25),
('enterprise-automation', 'Enterprise automation', 'ERP/CRM automation, document AI, compliance automation, and workflow SaaS', 1.20),
('saas-products', 'SaaS products', 'Major B2B/B2C SaaS launches, pricing shifts, and vertical AI SaaS', 1.15),
('cybersecurity', 'Cybersecurity', 'AI security, prompt injection, supply-chain threats, and vulnerability disclosures', 1.25),
('cloud-infrastructure', 'Cloud infrastructure', 'GPU clouds, serverless compute, Kubernetes, and data infrastructure', 1.10),
('robotics', 'Robotics', 'Embodied AI, vision-language-action models, and industrial/humanoid robotics', 1.05),
('emerging-technology', 'Emerging technology', 'Hardware accelerators, edge AI, AR/spatial computing, and quantum milestones', 1.00),
('business-opportunities', 'Business opportunities', 'Underserved markets, new API-enabled niches, and micro-SaaS gaps', 1.50),
('tech-investments-market', 'Technology investments and market developments', 'M&A, strategic partnerships, capex shifts, and regulatory impacts', 1.20)
ON CONFLICT (slug) DO NOTHING;

-- Seed Keywords & Search Queries
WITH t AS (SELECT topic_id, slug FROM research_topics)
INSERT INTO research_keywords (topic_id, keyword, keyword_type, weight)
SELECT t.topic_id, k.keyword, k.ktype, k.w
FROM t
JOIN (VALUES
    ('ai-agents', 'multi-agent framework release', 'search_query', 1.5),
    ('ai-agents', 'Model Context Protocol MCP server', 'search_query', 1.5),
    ('agentic-automation', 'n8n workflow automation AI agent', 'search_query', 1.4),
    ('artificial-intelligence', 'Gemini API OR Claude API OR OpenAI API release', 'search_query', 1.5),
    ('llm-infrastructure', 'vLLM OR SGLang OR pgvector benchmark release', 'search_query', 1.3),
    ('open-source-software', 'open-weight model Apache 2.0 MIT release', 'search_query', 1.3),
    ('developer-tools', 'AI coding agent CLI open source launch', 'search_query', 1.3),
    ('cybersecurity', 'LLM prompt injection vulnerability CVE advisory', 'search_query', 1.3),
    ('business-opportunities', 'new AI API launch developer ecosystem', 'search_query', 1.4),
    ('ai-startups', 'AI developer startup launch announcement', 'search_query', 1.2),
    ('artificial-intelligence', 'giveaway', 'exclude', 1.0),
    ('artificial-intelligence', 'sponsored post', 'exclude', 1.0),
    ('saas-products', 'coupon code', 'exclude', 1.0)
) AS k(slug, keyword, ktype, w) ON t.slug = k.slug
ON CONFLICT (topic_id, keyword, keyword_type) DO NOTHING;

-- Seed Monitored Entities (Companies, Technologies, GitHub Repos)
INSERT INTO monitored_entities (entity_type, name, canonical_identifier, aliases, website_url, priority_weight, metadata_json) VALUES
('company', 'Google DeepMind', 'google-deepmind', ARRAY['DeepMind', 'Google AI', 'Gemini'], 'https://deepmind.google', 1.50, '{"sector": "AI Labs"}'),
('company', 'Anthropic', 'anthropic', ARRAY['Claude'], 'https://www.anthropic.com', 1.50, '{"sector": "AI Labs"}'),
('company', 'OpenAI', 'openai', ARRAY['ChatGPT'], 'https://openai.com', 1.50, '{"sector": "AI Labs"}'),
('company', 'n8n', 'n8n-io', ARRAY['n8n.io'], 'https://n8n.io', 1.50, '{"sector": "Automation"}'),
('company', 'Cloudflare', 'cloudflare', ARRAY['Cloudflare Workers'], 'https://www.cloudflare.com', 1.20, '{"sector": "Cloud Infrastructure"}'),
('company', 'Supabase', 'supabase', ARRAY['pgvector'], 'https://supabase.com', 1.25, '{"sector": "Developer Infrastructure"}'),
('technology', 'Model Context Protocol', 'mcp', ARRAY['MCP'], 'https://modelcontextprotocol.io', 1.50, '{"category": "Agent Standards"}'),
('technology', 'pgvector', 'pgvector', ARRAY['PostgreSQL vector'], 'https://github.com/pgvector/pgvector', 1.30, '{"category": "Database"}'),
('github_repo', 'n8n-io/n8n', 'n8n-io/n8n', ARRAY['n8n'], 'https://github.com/n8n-io/n8n', 1.50, '{"track_releases": true}'),
('github_repo', 'pgvector/pgvector', 'pgvector/pgvector', ARRAY['pgvector'], 'https://github.com/pgvector/pgvector', 1.30, '{"track_releases": true}'),
('github_repo', 'vllm-project/vllm', 'vllm-project/vllm', ARRAY['vLLM'], 'https://github.com/vllm-project/vllm', 1.35, '{"track_releases": true}'),
('github_repo', 'modelcontextprotocol/servers', 'modelcontextprotocol/servers', ARRAY['MCP Servers'], 'https://github.com/modelcontextprotocol/servers', 1.40, '{"track_releases": true}'),
('github_repo', 'langchain-ai/langgraph', 'langchain-ai/langgraph', ARRAY['LangGraph'], 'https://github.com/langchain-ai/langgraph', 1.30, '{"track_releases": true}')
ON CONFLICT (entity_type, canonical_identifier) DO NOTHING;

-- Seed Multi-Source Registry (11 source families covered)
INSERT INTO sources (source_name, source_type, endpoint, source_tier, reliability_score, enabled, priority, rate_limit, configuration_json) VALUES
('Brave Web Search - Active Queries', 'brave_search', 'https://api.search.brave.com/res/v1/web/search', 2, 80.00, TRUE, 95, 120, '{"freshness": "pd", "count": 10, "max_queries_per_run": 8, "max_pages": 1}'),
('Hacker News - Top & Recent AI/Tech', 'hacker_news', 'https://hn.algolia.com/api/v1/search_by_date', 4, 65.00, TRUE, 85, 60, '{"tags": "story", "numericFilters": "points>40", "hitsPerPage": 30}'),
('arXiv AI & Agents Feed', 'arxiv', 'https://export.arxiv.org/api/query', 1, 95.00, TRUE, 90, 30, '{"categories": ["cs.AI", "cs.CL", "cs.LG", "cs.MA", "cs.SE", "cs.CR"], "max_results": 25}'),
('GitHub Monitored Repositories', 'github_api', 'https://api.github.com/repos', 1, 92.00, TRUE, 88, 60, '{"managed_by_workflow": "23_github_intelligence"}'),
('Google AI & DeepMind Blog RSS', 'rss', 'https://blog.google/technology/ai/rss/', 1, 95.00, TRUE, 92, 30, '{"default_topic": "Artificial intelligence"}'),
('OpenAI News RSS', 'rss', 'https://openai.com/news/rss.xml', 1, 95.00, TRUE, 90, 30, '{"default_topic": "Artificial intelligence"}'),
('Cloudflare Engineering Blog RSS', 'rss', 'https://blog.cloudflare.com/rss/', 1, 92.00, TRUE, 80, 30, '{"default_topic": "Cloud infrastructure"}'),
('GitHub Changelog RSS', 'rss', 'https://github.blog/changelog/feed/', 1, 93.00, TRUE, 82, 30, '{"default_topic": "Developer tools"}'),
('n8n Blog & Releases RSS', 'rss', 'https://blog.n8n.io/rss/', 1, 90.00, TRUE, 88, 30, '{"default_topic": "Agentic automation"}'),
('TechCrunch AI RSS', 'rss', 'https://techcrunch.com/category/artificial-intelligence/feed/', 2, 78.00, TRUE, 75, 30, '{"default_topic": "AI startups"}'),
('Ars Technica Technology RSS', 'rss', 'https://feeds.arstechnica.com/arstechnica/technology-lab', 2, 82.00, TRUE, 72, 30, '{"default_topic": "Emerging technology"}'),
('Hugging Face Daily Papers API', 'public_api', 'https://huggingface.co/api/daily_papers', 2, 86.00, TRUE, 84, 30, '{"default_topic": "Artificial intelligence", "limit": 20}')
ON CONFLICT (source_name) DO NOTHING;

COMMIT;

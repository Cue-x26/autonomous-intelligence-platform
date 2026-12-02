-- Consolidated Schema (Migrations 001 + 002 + 003 + 004 + 005)

-- Migration 001: Core Autonomous AI Intelligence & Research Platform Schema
-- Target: PostgreSQL 16+ (with pgcrypto, pg_trgm; pgvector added in Migration 002)
-- Timezone assumption: TIMESTAMPTZ stored in UTC, presented in Asia/Kolkata

BEGIN;

CREATE SCHEMA IF NOT EXISTS n8n_internal;
CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS pg_trgm;

-- 1. Global runtime configuration (thresholds, weights, frequencies, pricing)
CREATE TABLE IF NOT EXISTS configuration (
    config_key TEXT PRIMARY KEY,
    config_value JSONB NOT NULL,
    category TEXT NOT NULL DEFAULT 'general',
    description TEXT NOT NULL,
    requires_approval BOOLEAN NOT NULL DEFAULT FALSE,
    updated_by TEXT NOT NULL DEFAULT 'system',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 2. Research topics
CREATE TABLE IF NOT EXISTS research_topics (
    topic_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    slug TEXT NOT NULL UNIQUE,
    name TEXT NOT NULL UNIQUE,
    parent_topic_id UUID REFERENCES research_topics(topic_id) ON DELETE SET NULL,
    description TEXT,
    priority_weight NUMERIC(5,2) NOT NULL DEFAULT 1.00 CHECK (priority_weight >= 0.10 AND priority_weight <= 5.00),
    enabled BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 3. Research keywords & custom search queries
CREATE TABLE IF NOT EXISTS research_keywords (
    keyword_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    topic_id UUID NOT NULL REFERENCES research_topics(topic_id) ON DELETE CASCADE,
    keyword TEXT NOT NULL,
    keyword_type TEXT NOT NULL CHECK (keyword_type IN ('include', 'exclude', 'search_query')),
    weight NUMERIC(5,2) NOT NULL DEFAULT 1.00 CHECK (weight >= 0.00 AND weight <= 5.00),
    enabled BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (topic_id, keyword, keyword_type)
);

-- 4. Monitored entities (companies, competitors, technologies, GitHub repos, people)
CREATE TABLE IF NOT EXISTS monitored_entities (
    entity_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    entity_type TEXT NOT NULL CHECK (entity_type IN ('company', 'competitor', 'technology', 'github_repo', 'person', 'product')),
    name TEXT NOT NULL,
    canonical_identifier TEXT NOT NULL,
    aliases TEXT[] NOT NULL DEFAULT '{}',
    website_url TEXT,
    priority_weight NUMERIC(5,2) NOT NULL DEFAULT 1.00 CHECK (priority_weight >= 0.10 AND priority_weight <= 5.00),
    enabled BOOLEAN NOT NULL DEFAULT TRUE,
    metadata_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (entity_type, canonical_identifier)
);

-- 5. Configurable intelligence sources registry
CREATE TABLE IF NOT EXISTS sources (
    source_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    source_name TEXT NOT NULL UNIQUE,
    source_type TEXT NOT NULL CHECK (source_type IN ('brave_search', 'hacker_news', 'arxiv', 'github_api', 'rss', 'public_api')),
    endpoint TEXT NOT NULL,
    source_tier SMALLINT NOT NULL DEFAULT 3 CHECK (source_tier BETWEEN 1 AND 5),
    reliability_score NUMERIC(5,2) NOT NULL DEFAULT 70.00 CHECK (reliability_score BETWEEN 0 AND 100),
    enabled BOOLEAN NOT NULL DEFAULT TRUE,
    priority SMALLINT NOT NULL DEFAULT 50 CHECK (priority BETWEEN 1 AND 100),
    rate_limit INTEGER NOT NULL DEFAULT 60 CHECK (rate_limit > 0), -- requests per hour
    last_successful_fetch TIMESTAMPTZ,
    last_error TEXT,
    consecutive_failures INTEGER NOT NULL DEFAULT 0,
    configuration_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 6. Source fetch execution logs
CREATE TABLE IF NOT EXISTS source_fetch_logs (
    fetch_log_id BIGSERIAL PRIMARY KEY,
    source_id UUID NOT NULL REFERENCES sources(source_id) ON DELETE CASCADE,
    workflow_execution_id TEXT,
    started_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    completed_at TIMESTAMPTZ,
    status TEXT NOT NULL CHECK (status IN ('running', 'success', 'partial', 'failed', 'rate_limited')),
    records_fetched INTEGER NOT NULL DEFAULT 0,
    records_inserted INTEGER NOT NULL DEFAULT 0,
    records_deduplicated INTEGER NOT NULL DEFAULT 0,
    http_status INTEGER,
    duration_ms INTEGER,
    error_message TEXT,
    metadata_json JSONB NOT NULL DEFAULT '{}'::jsonb
);

-- 7. Canonical normalized articles
CREATE TABLE IF NOT EXISTS articles (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    title TEXT NOT NULL,
    canonical_url TEXT NOT NULL UNIQUE,
    original_url TEXT NOT NULL,
    source_id UUID REFERENCES sources(source_id) ON DELETE SET NULL,
    source_name TEXT NOT NULL,
    source_tier SMALLINT NOT NULL DEFAULT 3 CHECK (source_tier BETWEEN 1 AND 5),
    topic TEXT,
    subtopic TEXT,
    description TEXT,
    content TEXT,
    author TEXT,
    published_at TIMESTAMPTZ,
    discovered_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    retrieved_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    content_hash TEXT NOT NULL,
    syndication_fingerprint TEXT,
    language TEXT NOT NULL DEFAULT 'en',
    status TEXT NOT NULL DEFAULT 'new' CHECK (status IN (
        'new', 'deduplicated', 'triage_claimed', 'triaged_low',
        'queued_research', 'researching', 'researched', 'failed', 'rejected'
    )),
    triage_scores_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    overall_priority NUMERIC(5,2),
    metadata_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    search_tsv TSVECTOR GENERATED ALWAYS AS (
        setweight(to_tsvector('english', coalesce(title, '')), 'A') ||
        setweight(to_tsvector('english', coalesce(description, '')), 'B') ||
        setweight(to_tsvector('english', left(coalesce(content, ''), 8000)), 'C')
    ) STORED,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 8. Article-to-source provenance mapping (preserves duplicate & syndication sightings)
CREATE TABLE IF NOT EXISTS article_sources (
    article_source_id BIGSERIAL PRIMARY KEY,
    article_id UUID NOT NULL REFERENCES articles(id) ON DELETE CASCADE,
    source_id UUID REFERENCES sources(source_id) ON DELETE SET NULL,
    source_name TEXT NOT NULL,
    observed_url TEXT NOT NULL,
    observed_title TEXT,
    is_syndicated_copy BOOLEAN NOT NULL DEFAULT FALSE,
    first_seen_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    metadata_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    UNIQUE (article_id, observed_url)
);

-- 9. Clustered intelligence events
CREATE TABLE IF NOT EXISTS intelligence_events (
    event_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    event_title TEXT NOT NULL,
    event_summary TEXT,
    first_seen_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    last_seen_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    source_count INTEGER NOT NULL DEFAULT 1,
    independent_source_count INTEGER NOT NULL DEFAULT 1,
    topic TEXT,
    subtopic TEXT,
    importance_score NUMERIC(5,2) NOT NULL DEFAULT 0.00 CHECK (importance_score BETWEEN 0 AND 100),
    confidence_score NUMERIC(5,2) NOT NULL DEFAULT 0.00 CHECK (confidence_score BETWEEN 0 AND 100),
    score_components_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'researching', 'verified', 'disputed', 'archived')),
    metadata_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 10. Many-to-many link between intelligence events and articles
CREATE TABLE IF NOT EXISTS event_articles (
    event_id UUID NOT NULL REFERENCES intelligence_events(event_id) ON DELETE CASCADE,
    article_id UUID NOT NULL REFERENCES articles(id) ON DELETE CASCADE,
    similarity_score NUMERIC(5,4) NOT NULL DEFAULT 1.0000,
    is_primary_article BOOLEAN NOT NULL DEFAULT FALSE,
    is_independent_source BOOLEAN NOT NULL DEFAULT TRUE,
    linked_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (event_id, article_id)
);

-- 11. Concurrency-safe research job queue (lease pattern)
CREATE TABLE IF NOT EXISTS research_jobs (
    job_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    article_id UUID REFERENCES articles(id) ON DELETE CASCADE,
    event_id UUID REFERENCES intelligence_events(event_id) ON DELETE CASCADE,
    priority NUMERIC(5,2) NOT NULL DEFAULT 50.00,
    research_depth TEXT NOT NULL DEFAULT 'standard' CHECK (research_depth IN ('quick', 'standard', 'deep')),
    status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'processing', 'completed', 'retry_scheduled', 'failed', 'dead_letter')),
    worker_id TEXT,
    locked_until TIMESTAMPTZ,
    attempt_count INTEGER NOT NULL DEFAULT 0,
    max_attempts INTEGER NOT NULL DEFAULT 3,
    next_attempt_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    last_error TEXT,
    error_category TEXT,
    started_at TIMESTAMPTZ,
    completed_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (article_id)
);

-- 12. Synthesized multi-agent research outputs
CREATE TABLE IF NOT EXISTS research_results (
    result_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    job_id UUID NOT NULL UNIQUE REFERENCES research_jobs(job_id) ON DELETE CASCADE,
    article_id UUID REFERENCES articles(id) ON DELETE SET NULL,
    event_id UUID REFERENCES intelligence_events(event_id) ON DELETE SET NULL,
    headline TEXT NOT NULL,
    executive_summary TEXT NOT NULL,
    what_happened TEXT NOT NULL,
    what_is_genuinely_new TEXT,
    why_it_matters TEXT NOT NULL,
    who_is_affected JSONB NOT NULL DEFAULT '[]'::jsonb,
    technical_analysis_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    business_strategy_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    red_team_review_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    historical_comparison_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    verification_status TEXT NOT NULL DEFAULT 'partially_verified' CHECK (verification_status IN (
        'verified', 'partially_verified', 'unverified', 'disputed', 'retracted'
    )),
    relevance_score NUMERIC(5,2) NOT NULL DEFAULT 0,
    novelty_score NUMERIC(5,2) NOT NULL DEFAULT 0,
    impact_score NUMERIC(5,2) NOT NULL DEFAULT 0,
    urgency_score NUMERIC(5,2) NOT NULL DEFAULT 0,
    source_credibility_score NUMERIC(5,2) NOT NULL DEFAULT 0,
    corroboration_score NUMERIC(5,2) NOT NULL DEFAULT 0,
    overall_score NUMERIC(5,2) NOT NULL DEFAULT 0,
    confidence_score NUMERIC(5,2) NOT NULL DEFAULT 0,
    action_items_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    risks_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    source_links_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    speculation_notes TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 13. Extracted claims for verification
CREATE TABLE IF NOT EXISTS research_claims (
    claim_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    job_id UUID NOT NULL REFERENCES research_jobs(job_id) ON DELETE CASCADE,
    event_id UUID REFERENCES intelligence_events(event_id) ON DELETE SET NULL,
    claim_text TEXT NOT NULL,
    claim_type TEXT NOT NULL DEFAULT 'factual' CHECK (claim_type IN ('factual', 'numerical', 'timeline', 'attribution', 'technical', 'market')),
    verification_status TEXT NOT NULL CHECK (verification_status IN ('verified', 'partially_supported', 'unsupported', 'contradicted', 'syndicated_only')),
    support_level TEXT NOT NULL CHECK (support_level IN ('strong', 'moderate', 'weak', 'none', 'conflicting')),
    confidence NUMERIC(5,2) NOT NULL CHECK (confidence BETWEEN 0 AND 100),
    contradictory_evidence TEXT,
    notes TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 14. Supporting / contradicting source evidence
CREATE TABLE IF NOT EXISTS research_evidence (
    evidence_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    job_id UUID NOT NULL REFERENCES research_jobs(job_id) ON DELETE CASCADE,
    claim_id UUID REFERENCES research_claims(claim_id) ON DELETE SET NULL,
    source_url TEXT NOT NULL,
    canonical_domain TEXT NOT NULL,
    source_title TEXT,
    source_type TEXT NOT NULL CHECK (source_type IN ('primary', 'official_docs', 'paper', 'github', 'independent_news', 'specialist_blog', 'community', 'syndicated', 'unverified')),
    source_tier SMALLINT NOT NULL CHECK (source_tier BETWEEN 1 AND 5),
    is_independent BOOLEAN NOT NULL DEFAULT TRUE,
    stance TEXT NOT NULL DEFAULT 'supporting' CHECK (stance IN ('supporting', 'contradicting', 'contextual')),
    excerpt TEXT,
    published_at TIMESTAMPTZ,
    retrieved_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (job_id, source_url)
);

-- 15. Per-agent LLM execution audit & cost telemetry
CREATE TABLE IF NOT EXISTS agent_runs (
    run_id BIGSERIAL PRIMARY KEY,
    job_id UUID REFERENCES research_jobs(job_id) ON DELETE SET NULL,
    article_id UUID REFERENCES articles(id) ON DELETE SET NULL,
    agent_name TEXT NOT NULL,
    workflow_name TEXT NOT NULL,
    model_name TEXT NOT NULL,
    status TEXT NOT NULL CHECK (status IN ('success', 'repaired_json', 'failed', 'rate_limited', 'timeout')),
    input_tokens INTEGER NOT NULL DEFAULT 0,
    output_tokens INTEGER NOT NULL DEFAULT 0,
    estimated_cost_usd NUMERIC(10,6) NOT NULL DEFAULT 0.000000,
    duration_ms INTEGER NOT NULL DEFAULT 0,
    repair_attempts SMALLINT NOT NULL DEFAULT 0,
    error_message TEXT,
    output_json JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 16. Deterministic multi-window trend snapshots
CREATE TABLE IF NOT EXISTS trend_snapshots (
    snapshot_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    snapshot_date DATE NOT NULL,
    window_days INTEGER NOT NULL CHECK (window_days IN (1, 7, 30, 90, 180)),
    dimension_type TEXT NOT NULL CHECK (dimension_type IN ('topic', 'entity', 'technology', 'theme')),
    dimension_value TEXT NOT NULL,
    article_count INTEGER NOT NULL DEFAULT 0,
    event_count INTEGER NOT NULL DEFAULT 0,
    independent_source_count INTEGER NOT NULL DEFAULT 0,
    baseline_article_count NUMERIC(10,2) NOT NULL DEFAULT 0,
    ingestion_volume_ratio NUMERIC(8,4) NOT NULL DEFAULT 1.0000,
    growth_rate_pct NUMERIC(10,2) NOT NULL DEFAULT 0.00,
    anomaly_z_score NUMERIC(8,3) NOT NULL DEFAULT 0.000,
    trend_direction TEXT NOT NULL CHECK (trend_direction IN ('accelerating', 'rising', 'stable', 'declining', 'weak_signal')),
    trend_score NUMERIC(5,2) NOT NULL CHECK (trend_score BETWEEN 0 AND 100),
    interpretation TEXT,
    metrics_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (snapshot_date, window_days, dimension_type, dimension_value)
);

-- 17. Concrete business & technical opportunities backlog
CREATE TABLE IF NOT EXISTS opportunities (
    opportunity_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    job_id UUID REFERENCES research_jobs(job_id) ON DELETE SET NULL,
    event_id UUID REFERENCES intelligence_events(event_id) ON DELETE SET NULL,
    opportunity_type TEXT NOT NULL DEFAULT 'business' CHECK (opportunity_type IN ('business', 'technical', 'product', 'integration')),
    title TEXT NOT NULL,
    what_changed TEXT NOT NULL,
    problem TEXT NOT NULL,
    target_audience TEXT NOT NULL,
    proposed_solution TEXT NOT NULL,
    why_now TEXT NOT NULL,
    competitive_landscape TEXT,
    existing_limitations TEXT,
    smallest_viable_product TEXT,
    cheapest_validation_experiment TEXT,
    validation_checklist_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    required_skills JSONB NOT NULL DEFAULT '[]'::jsonb,
    required_technology JSONB NOT NULL DEFAULT '[]'::jsonb,
    implementation_complexity TEXT CHECK (implementation_complexity IN ('low', 'medium', 'high', 'very_high')),
    approx_dev_time TEXT,
    monetization_hypothesis TEXT,
    risks_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    recommended_next_action TEXT,
    evidence_strength_score NUMERIC(5,2) NOT NULL DEFAULT 0,
    problem_severity_score NUMERIC(5,2) NOT NULL DEFAULT 0,
    customer_accessibility_score NUMERIC(5,2) NOT NULL DEFAULT 0,
    technical_feasibility_score NUMERIC(5,2) NOT NULL DEFAULT 0,
    competition_score NUMERIC(5,2) NOT NULL DEFAULT 0,
    time_to_prototype_score NUMERIC(5,2) NOT NULL DEFAULT 0,
    differentiation_score NUMERIC(5,2) NOT NULL DEFAULT 0,
    execution_difficulty_score NUMERIC(5,2) NOT NULL DEFAULT 0,
    composite_score NUMERIC(5,2) NOT NULL DEFAULT 0,
    status TEXT NOT NULL DEFAULT 'new' CHECK (status IN ('new', 'researching', 'validation_needed', 'approved', 'rejected', 'in_progress', 'completed')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 18. Opportunity-to-evidence provenance
CREATE TABLE IF NOT EXISTS opportunity_evidence (
    opportunity_id UUID NOT NULL REFERENCES opportunities(opportunity_id) ON DELETE CASCADE,
    evidence_id UUID REFERENCES research_evidence(evidence_id) ON DELETE SET NULL,
    source_url TEXT NOT NULL,
    rationale TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (opportunity_id, source_url)
);

-- 19. Time-bound hypotheses & predictions
CREATE TABLE IF NOT EXISTS historical_predictions (
    prediction_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    result_id UUID REFERENCES research_results(result_id) ON DELETE SET NULL,
    event_id UUID REFERENCES intelligence_events(event_id) ON DELETE SET NULL,
    hypothesis TEXT NOT NULL,
    basis_evidence_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    confidence NUMERIC(5,2) NOT NULL CHECK (confidence BETWEEN 0 AND 100),
    target_evaluation_date DATE NOT NULL,
    status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'evaluated', 'expired', 'superseded')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 20. Prediction outcomes & calibration
CREATE TABLE IF NOT EXISTS prediction_outcomes (
    outcome_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    prediction_id UUID NOT NULL UNIQUE REFERENCES historical_predictions(prediction_id) ON DELETE CASCADE,
    outcome_status TEXT NOT NULL CHECK (outcome_status IN ('correct', 'partially_correct', 'incorrect', 'inconclusive')),
    accuracy_score NUMERIC(5,2) NOT NULL CHECK (accuracy_score BETWEEN 0 AND 100),
    observed_evidence TEXT NOT NULL,
    evidence_urls_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    evaluated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 21. User feedback for bounded adaptive learning
CREATE TABLE IF NOT EXISTS user_feedback (
    feedback_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    target_type TEXT NOT NULL CHECK (target_type IN ('article', 'event', 'research_result', 'opportunity', 'trend', 'report')),
    target_id UUID NOT NULL,
    feedback_label TEXT NOT NULL CHECK (feedback_label IN (
        'useful', 'not_useful', 'interesting', 'irrelevant',
        'needs_more_research', 'incorrect', 'already_known'
    )),
    comment TEXT,
    applied_to_learning BOOLEAN NOT NULL DEFAULT FALSE,
    submitted_by TEXT NOT NULL DEFAULT 'owner',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 22. Transactional email report outbox (idempotent delivery)
CREATE TABLE IF NOT EXISTS report_outbox (
    report_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    idempotency_key TEXT NOT NULL UNIQUE,
    report_type TEXT NOT NULL CHECK (report_type IN (
        'daily_digest', 'weekly_report', 'monthly_report',
        'high_priority_alert', 'workflow_failure_alert', 'system_health_alert'
    )),
    recipient TEXT NOT NULL,
    subject TEXT NOT NULL,
    content TEXT NOT NULL,
    metadata_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'sending', 'sent', 'retry_scheduled', 'failed_exhausted')),
    attempt_count INTEGER NOT NULL DEFAULT 0,
    max_attempts INTEGER NOT NULL DEFAULT 5,
    next_attempt_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    last_error TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    sent_at TIMESTAMPTZ
);

-- 23. Measured system health snapshots
CREATE TABLE IF NOT EXISTS system_health (
    health_id BIGSERIAL PRIMARY KEY,
    checked_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    overall_status TEXT NOT NULL CHECK (overall_status IN ('healthy', 'degraded', 'critical')),
    last_collector_run TIMESTAMPTZ,
    last_research_run TIMESTAMPTZ,
    last_report_sent TIMESTAMPTZ,
    pending_research_jobs INTEGER NOT NULL DEFAULT 0,
    failed_research_jobs INTEGER NOT NULL DEFAULT 0,
    dead_letter_jobs INTEGER NOT NULL DEFAULT 0,
    avg_processing_duration_ms INTEGER NOT NULL DEFAULT 0,
    gemini_error_rate_pct NUMERIC(5,2) NOT NULL DEFAULT 0.00,
    brave_error_rate_pct NUMERIC(5,2) NOT NULL DEFAULT 0.00,
    email_failed_24h INTEGER NOT NULL DEFAULT 0,
    articles_collected_24h INTEGER NOT NULL DEFAULT 0,
    articles_researched_24h INTEGER NOT NULL DEFAULT 0,
    estimated_llm_cost_24h_usd NUMERIC(10,4) NOT NULL DEFAULT 0.0000,
    metrics_json JSONB NOT NULL DEFAULT '{}'::jsonb
);

-- 24. Workflow errors & dead-letter telemetry
CREATE TABLE IF NOT EXISTS workflow_errors (
    error_id BIGSERIAL PRIMARY KEY,
    workflow_id TEXT,
    workflow_name TEXT NOT NULL,
    execution_id TEXT,
    node_name TEXT,
    error_category TEXT NOT NULL CHECK (error_category IN (
        'transient_http', 'rate_limit', 'auth_failure', 'malformed_ai',
        'db_error', 'validation_error', 'permanent', 'unknown'
    )),
    is_retryable BOOLEAN NOT NULL DEFAULT FALSE,
    error_message TEXT NOT NULL,
    stack_summary TEXT,
    resolved BOOLEAN NOT NULL DEFAULT FALSE,
    resolved_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 25. Immutable audit trail (config changes, learning adjustments, admin actions)
CREATE TABLE IF NOT EXISTS audit_logs (
    audit_id BIGSERIAL PRIMARY KEY,
    actor TEXT NOT NULL,
    action TEXT NOT NULL,
    target_table TEXT NOT NULL,
    target_id TEXT,
    previous_value JSONB,
    new_value JSONB,
    approval_status TEXT NOT NULL DEFAULT 'auto_applied' CHECK (approval_status IN ('auto_applied', 'pending', 'approved', 'rejected')),
    reason TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

COMMIT;

-- Migration 002: pgvector Semantic Embeddings & Performance Indexes
-- Vector dimension 768 matches Gemini text-embedding-004 / gemini-embedding-001 (with outputDimensionality=768)
-- Non-vector fallback uses articles.search_tsv (GIN) and pg_trgm trigram indexes.

BEGIN;

CREATE EXTENSION IF NOT EXISTS vector;

ALTER TABLE articles ADD COLUMN IF NOT EXISTS semantic_embedding vector(768);
ALTER TABLE intelligence_events ADD COLUMN IF NOT EXISTS semantic_embedding vector(768);
ALTER TABLE opportunities ADD COLUMN IF NOT EXISTS semantic_embedding vector(768);

-- Core lookup & queue indexes
CREATE INDEX IF NOT EXISTS idx_articles_status_discovered ON articles (status, discovered_at DESC);
CREATE INDEX IF NOT EXISTS idx_articles_content_hash ON articles (content_hash);
CREATE INDEX IF NOT EXISTS idx_articles_syndication_fp ON articles (syndication_fingerprint) WHERE syndication_fingerprint IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_articles_topic_published ON articles (topic, published_at DESC);
CREATE INDEX IF NOT EXISTS idx_articles_search_tsv ON articles USING GIN (search_tsv);
CREATE INDEX IF NOT EXISTS idx_articles_title_trgm ON articles USING GIN (title gin_trgm_ops);

CREATE INDEX IF NOT EXISTS idx_events_status_last_seen ON intelligence_events (status, last_seen_at DESC);
CREATE INDEX IF NOT EXISTS idx_events_topic_score ON intelligence_events (topic, importance_score DESC);

CREATE INDEX IF NOT EXISTS idx_research_jobs_claim ON research_jobs (status, next_attempt_at, priority DESC);
CREATE INDEX IF NOT EXISTS idx_research_jobs_lease ON research_jobs (locked_until) WHERE status = 'processing';

CREATE INDEX IF NOT EXISTS idx_research_results_created_score ON research_results (created_at DESC, overall_score DESC);
CREATE INDEX IF NOT EXISTS idx_research_claims_job ON research_claims (job_id);
CREATE INDEX IF NOT EXISTS idx_research_evidence_job ON research_evidence (job_id);

CREATE INDEX IF NOT EXISTS idx_agent_runs_created_agent ON agent_runs (created_at DESC, agent_name, status);
CREATE INDEX IF NOT EXISTS idx_source_fetch_logs_source_started ON source_fetch_logs (source_id, started_at DESC);

CREATE INDEX IF NOT EXISTS idx_trend_snapshots_date_window ON trend_snapshots (snapshot_date DESC, window_days, trend_score DESC);
CREATE INDEX IF NOT EXISTS idx_opportunities_status_score ON opportunities (status, composite_score DESC);
CREATE INDEX IF NOT EXISTS idx_report_outbox_pending ON report_outbox (status, next_attempt_at) WHERE status IN ('pending', 'retry_scheduled');
CREATE INDEX IF NOT EXISTS idx_workflow_errors_unresolved ON workflow_errors (resolved, created_at DESC);

-- pgvector HNSW cosine distance indexes (fast approximate nearest neighbor search)
CREATE INDEX IF NOT EXISTS idx_articles_embedding_hnsw
    ON articles USING hnsw (semantic_embedding vector_cosine_ops)
    WHERE semantic_embedding IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_events_embedding_hnsw
    ON intelligence_events USING hnsw (semantic_embedding vector_cosine_ops)
    WHERE semantic_embedding IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_opportunities_embedding_hnsw
    ON opportunities USING hnsw (semantic_embedding vector_cosine_ops)
    WHERE semantic_embedding IS NOT NULL;

COMMIT;

-- Migration 003: Advanced Features (GitHub Time-Series Observations & Provenance Research Graph)

BEGIN;

-- 26. Deterministic GitHub repository telemetry snapshots (for Section 26.B)
CREATE TABLE IF NOT EXISTS github_observations (
    observation_id BIGSERIAL PRIMARY KEY,
    entity_id UUID NOT NULL REFERENCES monitored_entities(entity_id) ON DELETE CASCADE,
    repo_full_name TEXT NOT NULL,
    observed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    stars INTEGER NOT NULL DEFAULT 0,
    forks INTEGER NOT NULL DEFAULT 0,
    open_issues INTEGER NOT NULL DEFAULT 0,
    watchers INTEGER NOT NULL DEFAULT 0,
    license_spdx TEXT,
    latest_release_tag TEXT,
    latest_release_published_at TIMESTAMPTZ,
    recent_commits_count INTEGER NOT NULL DEFAULT 0,
    stars_delta_24h INTEGER NOT NULL DEFAULT 0,
    forks_delta_24h INTEGER NOT NULL DEFAULT 0,
    raw_metadata_json JSONB NOT NULL DEFAULT '{}'::jsonb
);

CREATE INDEX IF NOT EXISTS idx_github_obs_repo_time ON github_observations (repo_full_name, observed_at DESC);

-- 27. Provenance-tracked Research Graph (for Section 26.G)
-- Connects companies, people, products, technologies, events, papers, repos, opportunities
CREATE TABLE IF NOT EXISTS research_graph_edges (
    edge_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    source_node_type TEXT NOT NULL CHECK (source_node_type IN ('company', 'person', 'product', 'technology', 'event', 'paper', 'github_repo', 'opportunity')),
    source_node_key TEXT NOT NULL,
    relation_type TEXT NOT NULL,
    target_node_type TEXT NOT NULL CHECK (target_node_type IN ('company', 'person', 'product', 'technology', 'event', 'paper', 'github_repo', 'opportunity')),
    target_node_key TEXT NOT NULL,
    provenance_url TEXT NOT NULL,
    confidence NUMERIC(5,2) NOT NULL DEFAULT 75.00 CHECK (confidence BETWEEN 0 AND 100),
    observed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    metadata_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    UNIQUE (source_node_type, source_node_key, relation_type, target_node_type, target_node_key)
);

CREATE INDEX IF NOT EXISTS idx_graph_source ON research_graph_edges (source_node_type, source_node_key);
CREATE INDEX IF NOT EXISTS idx_graph_target ON research_graph_edges (target_node_type, target_node_key);

-- Helpful dashboard-ready views for observability (Section 25)
CREATE OR REPLACE VIEW v_system_health_latest AS
SELECT
    NOW() AS measured_at,
    (SELECT MAX(completed_at) FROM source_fetch_logs WHERE status IN ('success', 'partial')) AS last_collector_run,
    (SELECT MAX(completed_at) FROM research_jobs WHERE status = 'completed') AS last_research_run,
    (SELECT MAX(sent_at) FROM report_outbox WHERE status = 'sent') AS last_report_sent,
    (SELECT COUNT(*) FROM research_jobs WHERE status = 'pending') AS pending_research_jobs,
    (SELECT COUNT(*) FROM research_jobs WHERE status IN ('failed', 'retry_scheduled')) AS failed_research_jobs,
    (SELECT COUNT(*) FROM research_jobs WHERE status = 'dead_letter') AS dead_letter_jobs,
    COALESCE((SELECT ROUND(AVG(EXTRACT(EPOCH FROM (completed_at - started_at)) * 1000))::INT
              FROM research_jobs
              WHERE status = 'completed' AND completed_at >= NOW() - INTERVAL '24 hours'), 0) AS avg_processing_duration_ms,
    COALESCE((SELECT ROUND(100.0 * COUNT(*) FILTER (WHERE status IN ('failed', 'rate_limited', 'timeout')) / NULLIF(COUNT(*), 0), 2)
              FROM agent_runs WHERE created_at >= NOW() - INTERVAL '24 hours'), 0.00) AS gemini_error_rate_pct,
    COALESCE((SELECT ROUND(100.0 * COUNT(*) FILTER (WHERE sfl.status IN ('failed', 'rate_limited')) / NULLIF(COUNT(*), 0), 2)
              FROM source_fetch_logs sfl JOIN sources s ON s.source_id = sfl.source_id
              WHERE s.source_type = 'brave_search' AND sfl.started_at >= NOW() - INTERVAL '24 hours'), 0.00) AS brave_error_rate_pct,
    (SELECT COUNT(*) FROM report_outbox WHERE status = 'failed_exhausted' AND created_at >= NOW() - INTERVAL '24 hours') AS email_failed_24h,
    (SELECT COUNT(*) FROM articles WHERE discovered_at >= NOW() - INTERVAL '24 hours') AS articles_collected_24h,
    (SELECT COUNT(*) FROM research_results WHERE created_at >= NOW() - INTERVAL '24 hours') AS articles_researched_24h,
    COALESCE((SELECT SUM(estimated_cost_usd) FROM agent_runs WHERE created_at >= NOW() - INTERVAL '24 hours'), 0.0000) AS estimated_llm_cost_24h_usd;

COMMIT;

-- Migration 004: Audit Repairs (Outbox sending lease timestamp & Agent 9 persisted fields)
-- Safe and idempotent for both fresh boots and existing deployments.

BEGIN;

CREATE SCHEMA IF NOT EXISTS n8n_internal;

-- H-04: Track when an outbox email actually entered 'sending' state so backoff retries are not reaped via created_at
ALTER TABLE report_outbox
    ADD COLUMN IF NOT EXISTS sending_started_at TIMESTAMPTZ;

CREATE INDEX IF NOT EXISTS idx_report_outbox_sending_started
    ON report_outbox (sending_started_at)
    WHERE status = 'sending';

-- M-02: Persist Agent 9's synthesized technical/business implications and curated watchlist_items
ALTER TABLE research_results
    ADD COLUMN IF NOT EXISTS technical_implications TEXT,
    ADD COLUMN IF NOT EXISTS business_implications TEXT,
    ADD COLUMN IF NOT EXISTS watchlist_items_json JSONB NOT NULL DEFAULT '[]'::jsonb;

COMMIT;

-- Migration 005: Single-VPS Reliability & Duplicate-Event Research Guard
-- Prevents multiple articles belonging to the same clustered intelligence_event
-- from triggering redundant multi-agent Gemini research pipelines.

BEGIN;

CREATE UNIQUE INDEX IF NOT EXISTS uq_research_jobs_active_event
    ON research_jobs (event_id)
    WHERE event_id IS NOT NULL
      AND status IN ('pending', 'processing', 'retry_scheduled', 'completed');

-- Supporting indexes for daily storage-pruning queries in WF 21
CREATE INDEX IF NOT EXISTS idx_system_health_checked_at ON system_health (checked_at DESC);
CREATE INDEX IF NOT EXISTS idx_report_outbox_sent_at ON report_outbox (sent_at) WHERE status = 'sent';

COMMIT;

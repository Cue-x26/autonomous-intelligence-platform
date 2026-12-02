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

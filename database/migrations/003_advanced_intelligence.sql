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

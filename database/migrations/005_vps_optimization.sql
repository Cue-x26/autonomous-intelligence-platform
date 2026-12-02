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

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

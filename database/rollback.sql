-- Rollback Script: Safely tear down Autonomous AI Intelligence Platform schema
-- WARNING: Destroys all collected articles, research, trends, opportunities, and audit logs.
-- Take a backup with deployment/backup.sh BEFORE executing this script.

BEGIN;

DROP VIEW IF EXISTS v_system_health_latest;

DROP TABLE IF EXISTS research_graph_edges CASCADE;
DROP TABLE IF EXISTS github_observations CASCADE;
DROP TABLE IF EXISTS audit_logs CASCADE;
DROP TABLE IF EXISTS workflow_errors CASCADE;
DROP TABLE IF EXISTS system_health CASCADE;
DROP TABLE IF EXISTS report_outbox CASCADE;
DROP TABLE IF EXISTS user_feedback CASCADE;
DROP TABLE IF EXISTS prediction_outcomes CASCADE;
DROP TABLE IF EXISTS historical_predictions CASCADE;
DROP TABLE IF EXISTS opportunity_evidence CASCADE;
DROP TABLE IF EXISTS opportunities CASCADE;
DROP TABLE IF EXISTS trend_snapshots CASCADE;
DROP TABLE IF EXISTS agent_runs CASCADE;
DROP TABLE IF EXISTS research_evidence CASCADE;
DROP TABLE IF EXISTS research_claims CASCADE;
DROP TABLE IF EXISTS research_results CASCADE;
DROP TABLE IF EXISTS research_jobs CASCADE;
DROP TABLE IF EXISTS event_articles CASCADE;
DROP TABLE IF EXISTS intelligence_events CASCADE;
DROP TABLE IF EXISTS article_sources CASCADE;
DROP TABLE IF EXISTS articles CASCADE;
DROP TABLE IF EXISTS source_fetch_logs CASCADE;
DROP TABLE IF EXISTS sources CASCADE;
DROP TABLE IF EXISTS monitored_entities CASCADE;
DROP TABLE IF EXISTS research_keywords CASCADE;
DROP TABLE IF EXISTS research_topics CASCADE;
DROP TABLE IF EXISTS configuration CASCADE;

COMMIT;

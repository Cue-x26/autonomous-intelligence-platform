# System Architecture

## Design Philosophy
1. **PostgreSQL as the Durable Event Bus & State Machine:** Workflows do not pass brittle mega-payloads across long asynchronous chains. Instead, jobs, articles, events, outbox emails, and leases live in PostgreSQL with `UPDATE ... FOR UPDATE SKIP LOCKED RETURNING` atomic claiming.
2. **Deterministic Math, Probabilistic Synthesis:** Triage weights, deduplication thresholds, trend growth rates, z-score anomalies, and final intelligence scores are calculated deterministically in PostgreSQL/JavaScript—never invented by an LLM.
3. **Zero-Trust External Content:** Every article, RSS entry, and scraped webpage is SSRF-validated, size-capped, and wrapped inside `<UNTRUSTED_CONTENT>` tags with explicit prompt-injection guardrails.
4. **Transactional Outbox Delivery:** Reports are generated idempotently (`daily-YYYY-MM-DD`, `weekly-YYYY-Www`, `monthly-YYYY-MM`) into `report_outbox` before delivery, guaranteeing zero duplicate emails and automatic exponential backoff retries.

## End-to-End Architecture Diagram (Mermaid)

```mermaid
flowchart TB
    subgraph Collection["Phase 1: Multi-Source Collection & Normalization"]
        W01[01 Intelligence Collector<br/>6h Schedule: Brave, HN, RSS, APIs]
        W23[23 GitHub Intelligence<br/>12h Schedule: Repos & Releases]
        W24[24 Research Paper Monitor<br/>12h Schedule: arXiv API]
        W02[02 Source Normalizer<br/>SSRF Guard, Canonical URL, SHA-256]
        W03[03 Deduplication Engine<br/>URL + Hash + pgvector/Trigram + Event Clustering]
    end

    subgraph Triage["Phase 2: AI Triage & Queueing"]
        W04[04 AI Triage Engine<br/>30m Schedule: Gemini Flash + Deterministic Weights]
    end

    subgraph Research["Phase 3: Multi-Agent Research Department"]
        W05[05 Research Orchestrator<br/>30m Schedule: Lease-Claimed Queue]
        W13[13 Historical Memory Engine<br/>pgvector + FTS Prior Context]
        W06[06 Source Discovery Agent<br/>Brave Corroboration + Safe Fetch + Tiers]
        W07[07 Research Analyst Agent<br/>Agent 1: Evidence & Delta]
        W08[08 Fact Verification Agent<br/>Agent 3: Claims, Syndication, Contradictions]
        W09[09 Technical Analysis Agent<br/>Agent 4: Stack, Maturity, Limits]
        W10[10 Business Strategy Agent<br/>Agent 5: Markets, Moats, Movements]
        W11[11 Opportunity Discovery Agent<br/>Agent 6: MVP, Validation, 8-Axis Score]
        W14[14 Executive Synthesis Engine<br/>Agent 8 Red-Team + Agent 9 Synthesis + Scoring]
    end

    subgraph TrendsReports["Phase 4: Trends, Reports & Outbox Delivery"]
        W12[12 Trend Detection Engine<br/>Daily 06:30 IST: 1d/7d/30d/90d/180d SQL + Agent 7]
        W15[15 Daily Intelligence Digest<br/>Daily 08:00 IST: 10-Section HTML]
        W16[16 Weekly Intelligence Report<br/>Sunday 09:00 IST]
        W17[17 Monthly Intelligence Report<br/>1st of Month 09:30 IST + Prediction Audit]
        W18[18 Email Delivery Engine<br/>10m Schedule: SMTP Outbox + Backoff]
    end

    subgraph Governance["Phase 5: Ops, Recovery, Feedback & Admin"]
        W19[19 Feedback & Learning Engine<br/>Auth Webhook + Bounded Weekly Tuning]
        W20[20 System Health Monitor<br/>15m Schedule: Real DB Telemetry & Alerts]
        W21[21 Error Recovery Engine<br/>Global Error Trigger + Stuck-Job Reaper]
        W22[22 Admin Configuration<br/>Auth Webhook + Audit Trail]
    end

    DB[(PostgreSQL 16 + pgvector<br/>27 Normalized Tables)]

    W01 --> W02
    W23 --> W02
    W24 --> W02
    W02 --> W03
    W03 --> DB
    DB --> W04
    W04 --> DB
    DB --> W05
    W05 --> W13
    W05 --> W06
    W05 --> W07
    W05 --> W08
    W05 --> W09
    W05 --> W10
    W05 --> W11
    W05 --> W14
    W14 --> DB
    DB --> W12 --> DB
    DB --> W15 --> DB
    DB --> W16 --> DB
    DB --> W17 --> DB
    DB --> W18
    W19 --> DB
    W20 --> DB
    W21 --> DB
    W22 --> DB
```

## Module Mapping
- **A. Intelligence Collector:** `01`, `23`, `24`
- **B. Source Normalizer:** `02`
- **C. Deduplication & Event Clustering:** `03`
- **D. AI Triage Engine:** `04`
- **E. Research Orchestrator:** `05`
- **F. Multi-Agent Analysis:** `07`, `09`, `10`, `14` (Agents 1, 4, 5, 8, 9)
- **G. Evidence & Verification:** `06`, `08` (Agents 2, 3)
- **H. Trend Detection:** `12` (Agent 7 + SQL)
- **I. Opportunity Discovery:** `11` (Agent 6)
- **J. Historical Memory:** `13`
- **K. Intelligence Scoring:** Deterministic layer inside `04` and `14`
- **L. Executive Reports:** `15`, `16`, `17`
- **M. Email Delivery Engine:** `18`
- **N. Error Monitoring & Recovery:** `21`
- **O. System Health Monitoring:** `20`
- **P. Admin Configuration:** `22`
- **Q. Feedback & Learning:** `19`

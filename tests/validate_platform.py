#!/usr/bin/env python3
"""
Comprehensive Static Auditor for Autonomous AI Intelligence Platform (n8n + PostgreSQL)
Validates:
  1. JSON syntax across all project .json files
  2. Native n8n v2.45.4 node type & version whitelist (zero community nodes)
  3. Unique node IDs, valid graph connections, dual-branch IF/SplitInBatches/onError coverage
  4. Expression brace/prefix syntax and $('NodeName') target existence
  5. Secret regex scanning (zero hardcoded API keys/tokens)
  6. SQL $1..$N placeholder count parity vs queryReplacement array length & INSERT column check vs schema.sql
  7. executeWorkflow v1.2 workflowInputs passthrough check (prevents empty defineBelow bug)
  8. alwaysOutputData check on 0-row-capable Postgres lookup/claim/loop nodes
  9. NODE_FUNCTION_ALLOW_BUILTIN coverage in docker-compose.yml for Code node require() calls
 10. n8n_internal schema creation in database/migrations/ and rollback completeness
 11. Prompt-to-workflow key alignment (04, 12) and manifest credential/env consistency
 12. Optional JS AST check via `node --check` (reports null when Node.js is absent; never fabricates 0)
"""
import json, re, pathlib, sys, datetime, subprocess

BASE = pathlib.Path(__file__).resolve().parent.parent
WF_DIR = BASE / "workflows"
SCHEMA_FILE = BASE / "database" / "schema.sql"
MIG_DIR = BASE / "database" / "migrations"
ROLLBACK_FILE = BASE / "database" / "rollback.sql"
COMPOSE_FILE = BASE / "deployment" / "docker-compose.yml"
MANIFEST_FILE = BASE / "manifest.json"
PROMPTS_DIR = BASE / "prompts"

KNOWN_N8N_NODES = {
    "n8n-nodes-base.scheduleTrigger": {1.2},
    "n8n-nodes-base.manualTrigger": {1},
    "n8n-nodes-base.executeWorkflowTrigger": {1.1},
    "n8n-nodes-base.errorTrigger": {1},
    "n8n-nodes-base.webhook": {2},
    "n8n-nodes-base.respondToWebhook": {1.1},
    "n8n-nodes-base.postgres": {2.5},
    "n8n-nodes-base.code": {2},
    "n8n-nodes-base.httpRequest": {4.2},
    "n8n-nodes-base.rssFeedRead": {1.1},
    "n8n-nodes-base.if": {2.2},
    "n8n-nodes-base.switch": {3.2},
    "n8n-nodes-base.executeWorkflow": {1.2},
    "n8n-nodes-base.splitInBatches": {3},
    "n8n-nodes-base.wait": {1.1},
    "n8n-nodes-base.merge": {3},
    "n8n-nodes-base.noOp": {1},
    "n8n-nodes-base.emailSend": {2.1},
}

SECRET_PATTERNS = [
    re.compile(r"AIza[0-9A-Za-z\-_]{35}"),
    re.compile(r"BSA[0-9A-Za-z]{25,}"),
    re.compile(r"ghp_[0-9A-Za-z]{36}"),
    re.compile(r"github_pat_[0-9A-Za-z_]{40,}"),
    re.compile(r"sk-[0-9A-Za-z]{32,}"),
]

MUST_HAVE_ALWAYS_OUTPUT_DATA = {
    ("03_deduplication_engine.json", "Layer 2: Check Content Hash & Syndication"),
    ("03_deduplication_engine.json", "Layer 3 & 4: pgvector Cluster Match"),
    ("03_deduplication_engine.json", "Fallback: Trigram Event Cluster Match"),
    ("04_ai_triage_engine.json", "Atomically Claim Untriaged Articles"),
    ("05_research_orchestrator.json", "Claim Pending Research Jobs (Lease)"),
    ("12_trend_detection_engine.json", "Calculate Multi-Window Quantitative Metrics"),
    ("18_email_delivery_engine.json", "Atomically Claim Pending Outbox Emails"),
    ("18_email_delivery_engine.json", "Log Retry Exhaustion to Workflow Errors"),
    ("23_github_intelligence.json", "Load Monitored GitHub Repos"),
    ("24_research_paper_monitor.json", "Load arXiv Source Config"),
}

def parse_schema(schema_text):
    tables = {}
    for m in re.finditer(r"CREATE TABLE IF NOT EXISTS\s+([a-z0-9_]+)\s*\(([\s\S]*?)\);", schema_text):
        tname = m.group(1)
        cols = set()
        for line in m.group(2).splitlines():
            line = line.strip()
            if not line or line.startswith("--") or line.upper().startswith(("PRIMARY KEY", "UNIQUE", "CHECK", "FOREIGN KEY", "CONSTRAINT")):
                continue
            cm = re.match(r"^([a-z0-9_]+)\s+", line)
            if cm:
                cols.add(cm.group(1))
        tables[tname] = cols
    for m in re.finditer(r"ALTER TABLE\s+([a-z0-9_]+)\s+([\s\S]*?);", schema_text):
        tname = m.group(1)
        for cm in re.finditer(r"ADD COLUMN IF NOT EXISTS\s+([a-z0-9_]+)", m.group(2)):
            tables.setdefault(tname, set()).add(cm.group(1))
    views = set(re.findall(r"CREATE OR REPLACE VIEW\s+([a-z0-9_]+)", schema_text))
    return tables, views

def count_array_elements(repl_expr):
    s = repl_expr.strip()
    if s.startswith("={{") and s.endswith("}}"):
        s = s[3:-2].strip()
    if not (s.startswith("[") and s.endswith("]")):
        return None
    body = s[1:-1].strip()
    if not body:
        return 0
    depth = 0
    in_s = None
    esc = False
    count = 1
    for ch in body:
        if esc:
            esc = False
            continue
        if ch == "\\" and in_s:
            esc = True
            continue
        if in_s:
            if ch == in_s:
                in_s = None
            continue
        if ch in ("'", '"', '`'):
            in_s = ch
        elif ch in "([{":
            depth += 1
        elif ch in ")]}":
            depth -= 1
        elif ch == "," and depth == 0:
            count += 1
    return count

def check_expressions(obj, path=""):
    errs = []
    if isinstance(obj, str):
        if "{{" in obj or "}}" in obj:
            if obj.count("{{") != obj.count("}}"):
                errs.append(f"Unbalanced expression braces at {path}: {obj[:80]}")
            if not obj.lstrip().startswith("=") and not path.endswith("jsCode"):
                errs.append(f"Expression missing leading '=' at {path}: {obj[:80]}")
    elif isinstance(obj, dict):
        for k, v in obj.items():
            errs.extend(check_expressions(v, f"{path}.{k}"))
    elif isinstance(obj, list):
        for i, v in enumerate(obj):
            errs.extend(check_expressions(v, f"{path}[{i}]"))
    return errs

def audit_workflow(wf_path, schema_tables, allowed_builtins, has_node):
    raw = wf_path.read_text()
    issues = []
    warnings = []
    sql_issues = 0
    js_issues = 0 if has_node else None

    try:
        wf = json.loads(raw)
    except Exception as e:
        return {"file": wf_path.name, "passed": False, "errors": [f"JSON parse failed: {e}"], "warnings": [], "sql_issues": 0, "js_issues": js_issues}

    for key in ["name", "nodes", "connections", "settings"]:
        if key not in wf:
            issues.append(f"Missing top-level key: {key}")

    seen_ids = set()
    node_map = {}
    for n in wf.get("nodes", []):
        nid, nname, ntype, nver = n.get("id"), n.get("name"), n.get("type"), n.get("typeVersion")
        if not nid:
            issues.append(f"Node '{nname}' missing id")
        elif nid in seen_ids:
            issues.append(f"Duplicate node id '{nid}'")
        seen_ids.add(nid)
        if not nname:
            issues.append(f"Node id '{nid}' missing name")
        node_map[nname] = n
        if ntype not in KNOWN_N8N_NODES:
            issues.append(f"Unknown/unverified node type '{ntype}' on '{nname}'")
        elif nver not in KNOWN_N8N_NODES[ntype]:
            issues.append(f"Unverified typeVersion '{nver}' for '{ntype}' on '{nname}'")
        if "position" not in n or len(n["position"]) != 2:
            issues.append(f"Invalid position on '{nname}'")
        if "parameters" not in n:
            issues.append(f"Missing parameters on '{nname}'")

    # Connections & reachability
    incoming = {name: 0 for name in node_map}
    outgoing = {name: 0 for name in node_map}
    for src, conn_obj in wf.get("connections", {}).items():
        if src not in node_map:
            issues.append(f"Connection source '{src}' does not exist in nodes")
            continue
        for out_idx, targets in enumerate(conn_obj.get("main", [])):
            for t in targets:
                dst = t.get("node")
                if dst not in node_map:
                    issues.append(f"Connection from '{src}'[{out_idx}] points to nonexistent node '{dst}'")
                else:
                    incoming[dst] += 1
                    outgoing[src] += 1

    trigger_types = {"n8n-nodes-base.scheduleTrigger", "n8n-nodes-base.manualTrigger", "n8n-nodes-base.executeWorkflowTrigger", "n8n-nodes-base.errorTrigger", "n8n-nodes-base.webhook"}
    for nname, n in node_map.items():
        if n["type"] in trigger_types:
            if outgoing[nname] == 0:
                issues.append(f"Trigger node '{nname}' has no outgoing connection")
        elif incoming[nname] == 0:
            issues.append(f"Non-trigger node '{nname}' is disconnected (0 incoming connections)")

        if n.get("onError") == "continueErrorOutput":
            main = wf.get("connections", {}).get(nname, {}).get("main", [])
            if len(main) < 2 or not main[0] or not main[1]:
                issues.append(f"Node '{nname}' has onError=continueErrorOutput without both output 0 and output 1 connected")
        if n["type"] == "n8n-nodes-base.if":
            main = wf.get("connections", {}).get(nname, {}).get("main", [])
            if len(main) < 2 or not main[0] or not main[1]:
                issues.append(f"IF node '{nname}' missing true (0) or false (1) branch")
        if n["type"] == "n8n-nodes-base.splitInBatches":
            main = wf.get("connections", {}).get(nname, {}).get("main", [])
            if len(main) < 2 or not main[0] or not main[1]:
                issues.append(f"Loop node '{nname}' missing done (0) or loop (1) branch")

        # C-02 check: executeWorkflow v1.2 must not use defineBelow with empty value
        if n["type"] == "n8n-nodes-base.executeWorkflow":
            wi = n["parameters"].get("workflowInputs", {})
            if wi.get("mappingMode") == "defineBelow" and not wi.get("value"):
                issues.append(f"executeWorkflow '{nname}' uses defineBelow with empty value (strips payload)")

        # C-03 check: required alwaysOutputData
        if (wf_path.name, nname) in MUST_HAVE_ALWAYS_OUTPUT_DATA and not n.get("alwaysOutputData"):
            issues.append(f"Postgres node '{nname}' missing alwaysOutputData: true (will halt on 0 rows)")

        # $('NodeName') reference validation
        blob = json.dumps(n["parameters"])
        for ref in re.findall(r"\$\(\s*'([^']+)'\s*\)", blob):
            if ref not in node_map:
                issues.append(f"Node '{nname}' references nonexistent node $('{ref}')")

        # SQL checks
        if n["type"] == "n8n-nodes-base.postgres":
            q = n["parameters"].get("query", "")
            q_clean = re.sub(r"\$\$[\s\S]*?\$\$", "", q)
            ph = sorted(set(int(x) for x in re.findall(r"\$(\d+)", q_clean)))
            repl = n["parameters"].get("options", {}).get("queryReplacement")
            if ph:
                if not repl:
                    issues.append(f"Postgres '{nname}' uses ${max(ph)} without queryReplacement")
                    sql_issues += 1
                else:
                    if ph != list(range(1, max(ph) + 1)):
                        issues.append(f"Postgres '{nname}' has non-contiguous placeholders {ph}")
                        sql_issues += 1
                    arr_len = count_array_elements(repl)
                    if arr_len is not None and arr_len != max(ph):
                        issues.append(f"Postgres '{nname}' max placeholder ${max(ph)} != queryReplacement array len {arr_len}")
                        sql_issues += 1
            for m in re.finditer(r"INSERT INTO\s+([a-z0-9_]+)\s*\(([^)]+)\)", q, re.I):
                tname = m.group(1)
                cols = [c.strip() for c in m.group(2).split(",")]
                if tname not in schema_tables:
                    issues.append(f"Postgres '{nname}' inserts into unknown table '{tname}'")
                    sql_issues += 1
                else:
                    bad_cols = [c for c in cols if c not in schema_tables[tname]]
                    if bad_cols:
                        issues.append(f"Postgres '{nname}' inserts unknown columns {bad_cols} into '{tname}'")
                        sql_issues += 1

        # Code node checks (C-01 builtin allowlist + optional Node.js syntax check)
        if n["type"] == "n8n-nodes-base.code":
            js = n["parameters"].get("jsCode", "")
            for mod in re.findall(r"require\(\s*['\"]([^'\"]+)['\"]\s*\)", js):
                if mod not in allowed_builtins:
                    issues.append(f"Code node '{nname}' requires '{mod}' which is not allowed in docker-compose NODE_FUNCTION_ALLOW_BUILTIN")
            if has_node:
                wrapped = f"async function __check__() {{\n{js}\n}}\n"
                r = subprocess.run(["node", "--check", "-"], input=wrapped, capture_output=True, text=True)
                if r.returncode != 0:
                    issues.append(f"JS syntax error in '{nname}': {r.stderr.strip()[:180]}")
                    js_issues += 1

    issues.extend(check_expressions(wf.get("nodes", [])))
    for pat in SECRET_PATTERNS:
        if pat.search(raw):
            issues.append(f"Potential hardcoded secret matched {pat.pattern}")

    if wf.get("settings", {}).get("timezone") != "Asia/Kolkata":
        issues.append("Workflow timezone is not Asia/Kolkata")
    if wf_path.name != "21_error_recovery_engine.json" and not wf.get("settings", {}).get("errorWorkflow"):
        warnings.append("Missing errorWorkflow setting")

    return {
        "file": wf_path.name,
        "workflow_name": wf.get("name"),
        "node_count": len(wf.get("nodes", [])),
        "connection_edges": sum(outgoing.values()),
        "passed": len(issues) == 0,
        "errors": issues,
        "warnings": warnings,
        "sql_issues": sql_issues,
        "js_issues": js_issues,
    }

def main():
    has_node = subprocess.run(["which", "node"], capture_output=True).returncode == 0
    schema_text = SCHEMA_FILE.read_text() if SCHEMA_FILE.exists() else ""
    schema_tables, schema_views = parse_schema(schema_text)

    # Parse NODE_FUNCTION_ALLOW_BUILTIN from docker-compose.yml
    compose_text = COMPOSE_FILE.read_text() if COMPOSE_FILE.exists() else ""
    m_builtin = re.search(r'NODE_FUNCTION_ALLOW_BUILTIN:\s*"([^"]*)"', compose_text)
    allowed_builtins = {x.strip() for x in (m_builtin.group(1).split(",") if m_builtin else []) if x.strip()}

    platform_errors = []

    # Check n8n_internal schema creation in migrations (C-05)
    mig_texts = [p.read_text() for p in sorted(MIG_DIR.glob("*.sql"))]
    if not any("CREATE SCHEMA IF NOT EXISTS n8n_internal" in t for t in mig_texts):
        platform_errors.append("database/migrations/ does not create SCHEMA n8n_internal required by docker-compose.yml")

    # Check rollback covers every table and view
    rb_text = ROLLBACK_FILE.read_text() if ROLLBACK_FILE.exists() else ""
    rb_tables = set(re.findall(r"DROP TABLE IF EXISTS\s+([a-z0-9_]+)", rb_text))
    rb_views = set(re.findall(r"DROP VIEW IF EXISTS\s+([a-z0-9_]+)", rb_text))
    if set(schema_tables.keys()) - rb_tables:
        platform_errors.append(f"rollback.sql missing tables: {sorted(set(schema_tables.keys()) - rb_tables)}")
    if schema_views - rb_views:
        platform_errors.append(f"rollback.sql missing views: {sorted(schema_views - rb_views)}")

    # Check all non-workflow JSON files parse cleanly
    for jp in sorted(BASE.rglob("*.json")):
        if jp.parent.name != "workflows":
            try:
                json.loads(jp.read_text())
            except Exception as e:
                platform_errors.append(f"Invalid JSON in {jp.relative_to(BASE)}: {e}")

    # Check manifest credentials & env vars match workflows
    manifest = json.loads(MANIFEST_FILE.read_text())
    wf_files = sorted(WF_DIR.glob("*.json"))
    results = [audit_workflow(p, schema_tables, allowed_builtins, has_node) for p in wf_files]

    for mw in manifest.get("workflows", []):
        p = WF_DIR / mw["file"]
        if not p.exists():
            platform_errors.append(f"Manifest workflow missing: {mw['file']}")
            continue
        raw = p.read_text()
        wf = json.loads(raw)
        actual_creds = {cval["name"] for n in wf["nodes"] for cval in n.get("credentials", {}).values()}
        actual_envs = set(re.findall(r"\$env\.([A-Z0-9_]+)", raw))
        if actual_creds != set(mw["credentials"]):
            platform_errors.append(f"Manifest credential mismatch for {mw['file']}: manifest={mw['credentials']} vs actual={sorted(actual_creds)}")
        if actual_envs != set(mw["env_vars"]):
            platform_errors.append(f"Manifest env_vars mismatch for {mw['file']}: manifest={mw['env_vars']} vs actual={sorted(actual_envs)}")

    # Check prompts/triage.md & prompts/trend_analyst.md embedded match
    for pfile, wfile, nname in [
        ("triage.md", "04_ai_triage_engine.json", "Prepare Triage Prompt"),
        ("trend_analyst.md", "12_trend_detection_engine.json", "Compute Deterministic Trend Scores & Z-Scores"),
    ]:
        ptxt = (PROMPTS_DIR / pfile).read_text().strip()
        wf = json.loads((WF_DIR / wfile).read_text())
        js = next(n for n in wf["nodes"] if n["name"] == nname)["parameters"]["jsCode"]
        if json.dumps(ptxt + "\n") not in js and json.dumps(ptxt) not in js:
            platform_errors.append(f"Prompt file prompts/{pfile} is not synchronized with {wfile}::{nname}")

    total_wf_errors = sum(len(r["errors"]) for r in results)
    total_errors = total_wf_errors + len(platform_errors)
    total_warnings = sum(len(r["warnings"]) for r in results)
    total_sql_issues = sum(r["sql_issues"] for r in results)
    total_js_issues = sum(r["js_issues"] for r in results) if has_node else None

    report = {
        "generated_at_utc": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "audit_scope_transparency": {
            "json_syntax_validated": True,
            "node_types_and_versions_whitelisted_for_n8n_2_45": True,
            "graph_connections_and_error_branches_validated": True,
            "execute_workflow_passthrough_checked": True,
            "postgres_always_output_data_checked": True,
            "sql_parameter_placeholder_parity_and_columns_checked": True,
            "docker_builtin_allowlist_and_n8n_internal_schema_checked": True,
            "expression_syntax_and_secret_scan_validated": True,
            "manifest_and_prompt_sync_checked": True,
            "javascript_code_nodes_syntax_checked_with_node": has_node,
            "live_n8n_import_tested": False,
            "live_n8n_runtime_tested": False,
            "live_external_api_integration_tested": False,
            "honesty_note": "No live n8n server, PostgreSQL instance, or external Gemini/Brave/GitHub/SMTP API credentials exist in the build sandbox. All static structural, syntactic, SQL schema/placeholder, deployment config, and security checks were executed programmatically by tests/validate_platform.py; live import and runtime testing remain to be run on the target VPS."
        },
        "summary": {
            "total_workflows": len(results),
            "workflows_passed": sum(1 for r in results if r["passed"]),
            "workflows_failed": sum(1 for r in results if not r["passed"]),
            "total_nodes_across_platform": sum(r["node_count"] for r in results),
            "total_edges_across_platform": sum(r["connection_edges"] for r in results),
            "database_tables_defined": len(schema_tables),
            "database_views_defined": len(schema_views),
            "sql_issues": total_sql_issues,
            "js_syntax_issues": total_js_issues,
            "platform_level_errors": len(platform_errors),
            "total_errors": total_errors,
            "total_warnings": total_warnings,
        },
        "platform_errors": platform_errors,
        "database_tables": sorted(schema_tables.keys()),
        "workflows": [{k: v for k, v in r.items() if k not in ("sql_issues", "js_issues")} for r in results],
    }

    out = BASE / "tests" / "validation_report.json"
    out.write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report["summary"], indent=2))
    if platform_errors:
        print("PLATFORM ERRORS:", platform_errors)
    if total_errors > 0:
        for r in results:
            if r["errors"]:
                print(f"ERRORS in {r['file']}:", r["errors"])
        sys.exit(1)

if __name__ == "__main__":
    main()

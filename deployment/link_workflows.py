#!/usr/bin/env python3
"""
Post-Import Sub-Workflow & Error-Workflow Auto-Linker for AIP (n8n REST API v1).
Resolves REPLACE_WITH_WORKFLOW_ID_XX placeholders after importing all 24 workflow JSONs.

Usage:
  export N8N_BASE_URL="https://intel.yourdomain.com"
  export N8N_API_KEY="<your-n8n-public-api-key>"
  python3 deployment/link_workflows.py --dry-run
  python3 deployment/link_workflows.py
"""
import os, sys, json, urllib.request, urllib.error, argparse, pathlib

BASE_DIR = pathlib.Path(__file__).resolve().parent.parent
MANIFEST_PATH = BASE_DIR / "manifest.json"

def api_req(base_url, api_key, method, path, payload=None):
    url = base_url.rstrip("/") + "/api/v1" + path
    data = json.dumps(payload).encode("utf-8") if payload is not None else None
    req = urllib.request.Request(url, data=data, method=method, headers={
        "X-N8N-API-KEY": api_key,
        "Content-Type": "application/json",
        "Accept": "application/json",
    })
    with urllib.request.urlopen(req, timeout=30) as resp:
        return json.loads(resp.read().decode("utf-8"))

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--dry-run", action="store_true", help="Print planned patches without modifying n8n")
    args = parser.parse_args()

    base_url = os.environ.get("N8N_BASE_URL", "").strip()
    api_key = os.environ.get("N8N_API_KEY", "").strip()
    if not base_url or not api_key:
        print("ERROR: Set N8N_BASE_URL and N8N_API_KEY environment variables first.", file=sys.stderr)
        sys.exit(1)

    manifest = json.loads(MANIFEST_PATH.read_text())
    file_to_name = {w["file"]: w["name"] for w in manifest["workflows"]}
    placeholder_to_name = {}
    for w in manifest["workflows"]:
        prefix = w["file"].split("_")[0]
        placeholder_to_name[f"REPLACE_WITH_WORKFLOW_ID_{prefix}"] = w["name"]

    resp = api_req(base_url, api_key, "GET", "/workflows?limit=250")
    live_wfs = resp.get("data", resp) if isinstance(resp, dict) else resp
    name_to_id = {w["name"]: str(w["id"]) for w in live_wfs}

    missing = [nm for nm in file_to_name.values() if nm not in name_to_id]
    if missing:
        print(f"WARNING: {len(missing)} manifest workflows not yet imported in n8n: {missing}")

    patched = 0
    for wf_summary in live_wfs:
        if wf_summary["name"] not in file_to_name.values():
            continue
        wf = api_req(base_url, api_key, "GET", f"/workflows/{wf_summary['id']}")
        changed = False

        # Patch settings.errorWorkflow
        ew = wf.get("settings", {}).get("errorWorkflow")
        if ew in placeholder_to_name and placeholder_to_name[ew] in name_to_id:
            real_id = name_to_id[placeholder_to_name[ew]]
            print(f"[{wf['name']}] settings.errorWorkflow: {ew} -> {real_id}")
            wf["settings"]["errorWorkflow"] = real_id
            changed = True

        # Patch executeWorkflow nodes
        for node in wf.get("nodes", []):
            if node.get("type") == "n8n-nodes-base.executeWorkflow":
                wid_obj = node.get("parameters", {}).get("workflowId", {})
                val = wid_obj.get("value") if isinstance(wid_obj, dict) else wid_obj
                if val in placeholder_to_name and placeholder_to_name[val] in name_to_id:
                    real_id = name_to_id[placeholder_to_name[val]]
                    print(f"[{wf['name']}] node '{node['name']}': {val} -> {real_id}")
                    if isinstance(wid_obj, dict):
                        wid_obj["value"] = real_id
                    else:
                        node["parameters"]["workflowId"] = {"__rl": True, "value": real_id, "mode": "id"}
                    changed = True

        if changed and not args.dry_run:
            put_body = {
                "name": wf["name"],
                "nodes": wf["nodes"],
                "connections": wf["connections"],
                "settings": wf.get("settings", {}),
            }
            api_req(base_url, api_key, "PUT", f"/workflows/{wf['id']}", put_body)
            patched += 1

    print(f"Done. {'Planned patches shown (dry-run).' if args.dry_run else f'Patched {patched} workflows.'}")

if __name__ == "__main__":
    main()

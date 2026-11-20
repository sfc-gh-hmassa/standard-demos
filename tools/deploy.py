#!/usr/bin/env python3
"""Deploy a demo end to end, or one step at a time.

Usage:
  python3 tools/deploy.py <demo-dir> [--steps setup,data,...] [--connection <conn>]

Steps, in order (default: all):
  role       if snowflake.role is not ACCOUNTADMIN: create the isolated demo role (as admin_role, tools/demo_role.py).
             Every later step then runs as the demo role, so it owns everything the demo creates.
  render     render templates with demo.yaml into <demo-dir>/build/
  sql        run build/sql/*.sql in name order (setup, data, governed views, semantic views, agents, eval table)
  docs       upload build/docs/*.md to @<DB>.DOCS.ONTOLOGY_SRC
  ontology   build the ontology from build/ontology/ontology.yaml (tools/ontology_build.py)
  sense      create the Cortex Sense context, write scope.yaml, trigger the build
  agents     run build/agents/*.sql (after the Sense context exists)
Run `python3 tools/run_eval.py <demo-dir>` afterwards.
"""
import argparse
import glob
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import demo_role  # noqa: E402
from render import render  # noqa: E402
from sf import conn_args, dollar, run_sql, system_json, use_demo_role  # noqa: E402

ALL = ["role", "render", "sql", "docs", "ontology", "sense", "agents"]


def run_file(path, conn):
    print(f"  {os.path.basename(path)} ...", flush=True)
    p = subprocess.run(["snow", "sql", *conn_args(conn), "-f", path], capture_output=True, text=True)
    if p.returncode != 0:
        print((p.stdout + p.stderr)[-2500:])
        sys.exit(f"failed: {path}")


def builder(action, params, conn):
    body = json.dumps({"action": action, "parameters": params})
    return system_json(f"SELECT SYSTEM$CORTEX_AGENT_CORTEX_CONTEXT_BUILDER({dollar(body)})", conn)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("demo_dir")
    ap.add_argument("--steps", default=",".join(ALL))
    ap.add_argument("--connection")
    a = ap.parse_args()
    steps = a.steps.split(",")
    cfg, build, _ = render(a.demo_dir)
    conn = a.connection or cfg["snowflake"]["connection"]
    db = cfg["snowflake"]["database"]
    if "role" in steps:
        demo_role.bootstrap(cfg, conn)
    role = use_demo_role(cfg)
    print(f"demo={a.demo_dir} db={db} connection={conn} role={role or 'connection default'}")

    if "sql" in steps:
        print("sql:")
        for f in sorted(glob.glob(os.path.join(build, "sql", "*.sql"))):
            run_file(f, conn)

    if "docs" in steps:
        print("docs:")
        for f in sorted(glob.glob(os.path.join(build, "docs", "*.md"))):
            p = subprocess.run(["snow", "stage", "copy", f, f"@{db}.DOCS.ONTOLOGY_SRC", "--overwrite", *conn_args(conn)],
                               capture_output=True, text=True)
            print(f"  {os.path.basename(f)}: {'ok' if p.returncode == 0 else p.stderr[-500:]}")
        run_sql(f"ALTER STAGE {db}.DOCS.ONTOLOGY_SRC REFRESH", conn)

    if "ontology" in steps:
        print("ontology:")
        r = subprocess.run([sys.executable, os.path.join(HERE, "ontology_build.py"), "--connection", conn,
                            "--file", os.path.join(build, "ontology", "ontology.yaml")])
        if r.returncode:
            sys.exit("ontology build failed")

    if "sense" in steps:
        print("sense:")
        s = cfg["sense"]
        ident = {"name": s["context"], "database_name": db, "schema_name": "CORTEX_SENSE"}
        try:
            exists = "cortex_context" in json.dumps(builder("get-context", ident, conn))
        except Exception as e:  # get-context raises NotFound for a new context
            if "NotFound" not in str(e):
                raise
            exists = False
        if not exists:
            print("  create-context:", json.dumps(builder("create-context", {**ident, "description": s["description"]}, conn))[:300])
        scope = open(os.path.join(build, "sense", "scope.yaml")).read()
        print("  put scope.yaml:", json.dumps(builder("put-stage-file", {**ident, "path": "scope.yaml", "overwrite": True, "content": scope}, conn))[:200])
        print("  force-reprocess:", json.dumps(builder("force-reprocess", ident, conn))[:200])
        print("  the build runs in the background; poll get-context for last_processed_at before running agents/eval")

    if "agents" in steps:
        print("agents:")
        for f in sorted(glob.glob(os.path.join(build, "agents", "*.sql"))):
            run_file(f, conn)
    print("done")


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Tear a demo down: agents, Cortex Sense context, ontology domains, database and warehouse.

Usage:
  python3 tools/teardown.py <demo-dir> [--keep-db] [--yes]

Prints what it will drop and asks for confirmation unless --yes. Ontology domains are emptied
(terms deleted, which removes their relationships and links) and dropped child-first, because
DELETE_GLOSSARY_DOMAIN only drops an empty domain.
"""
import argparse
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from render import load_config  # noqa: E402
from sf import dollar, q, run_sql, system_json, use_demo_role  # noqa: E402
import demo_role as role_tool  # noqa: E402


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("demo_dir")
    ap.add_argument("--keep-db", action="store_true", help="keep database and warehouse (and the demo role)")
    ap.add_argument("--keep-role", action="store_true", help="keep the isolated demo role and demo user")
    ap.add_argument("--yes", action="store_true")
    ap.add_argument("--connection")
    a = ap.parse_args()
    cfg, _ = load_config(a.demo_dir)
    conn = a.connection or cfg["snowflake"]["connection"]
    role = use_demo_role(cfg)   # drop as the demo role: it owns everything the demo created
    if role and not role_tool.exists(cfg, conn):   # re-run after the role was already dropped
        os.environ.pop("DEMO_ROLE", None)
        print(f"role {role} no longer exists; running as the connection's role")
        role = None
    drop_role = bool(role) and not (a.keep_db or a.keep_role)
    db, wh = cfg["snowflake"]["database"], cfg["snowflake"]["warehouse"]
    o = cfg["ontology"]
    domains = [o["supplier"], o["customer"], o["global"], o["root"]]   # children first
    plan = [f"agents in {db}.AGENTS", f"Cortex Sense context {db}.CORTEX_SENSE.{cfg['sense']['context']}",
            "ontology domains: " + ", ".join(domains)]
    if not a.keep_db:
        plan += [f"database {db}", f"warehouse {wh}"]
    if drop_role:
        plan += [f"role {role}" + (f" and user {cfg['snowflake']['demo_user']}" if cfg["snowflake"].get("demo_user") else "")
                 + " (only if it owns nothing else)"]
    print("Will drop:\n  - " + "\n  - ".join(plan) + f"\nconnection: {conn}  role: {role or 'connection default'}")
    if not a.yes and input("Type the database name to confirm: ").strip() != db:
        sys.exit("aborted")

    db_exists = any(run_sql(f"SHOW DATABASES LIKE {q(db)}", conn))   # re-runnable after a partial teardown
    for ag in cfg["agents"].values() if db_exists else []:
        run_sql(f"DROP AGENT IF EXISTS {db}.AGENTS.{ag}", conn)
    try:
        if not db_exists:
            raise RuntimeError("database already dropped")
        body = json.dumps({"action": "delete-context", "parameters": {"name": cfg["sense"]["context"], "database_name": db, "schema_name": "CORTEX_SENSE"}})
        print("sense:", json.dumps(system_json(f"SELECT SYSTEM$CORTEX_AGENT_CORTEX_CONTEXT_BUILDER({dollar(body)})", conn))[:200])
    except Exception as e:
        print("sense: skipped (", str(e)[-120:].replace("\n", " "), ")")
    # Terms with relationships can't be deleted, and edges cross domains: clear every domain's links and
    # relationships first, then terms, then drop the domains child-first.
    for d in domains:
        f = q(json.dumps({"domainFilter": d}))
        for fn in ("DELETE_ALL_GLOSSARY_ASSOCIATIONS", "DELETE_ALL_GLOSSARY_RELATIONSHIPS"):
            r = system_json(f"SELECT SYSTEM${fn}({f})", conn)
            print(f"{fn.split('_')[-1].lower()} in {d}: deleted={r.get('deleted')} failed={r.get('failed')}")
    for d in domains:
        r = system_json(f"SELECT SYSTEM$DELETE_ALL_GLOSSARY_TERMS({q(json.dumps({'domainFilter': d}))})", conn)
        print(f"terms in {d}: deleted={r.get('deleted')} failed={r.get('failed')}")
        r = system_json(f"SELECT SYSTEM$DELETE_GLOSSARY_DOMAIN({q(d)})", conn)
        print(f"domain {d}:", "dropped" if not r.get("error") else r.get("errorMessage"))
    if not a.keep_db:
        run_sql(f"DROP DATABASE IF EXISTS {db}; DROP WAREHOUSE IF EXISTS {wh};", conn)
        print("dropped", db, wh)
    if drop_role:
        role_tool.drop(cfg, conn)   # refuses (and lists them) if the role still owns anything


if __name__ == "__main__":
    main()

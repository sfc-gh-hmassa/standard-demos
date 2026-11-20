#!/usr/bin/env python3
"""Isolated demo role: create it (as the admin role), check what it still owns, drop it.

Usage:
  python3 tools/demo_role.py <demo-dir> bootstrap|check|drop [--connection <conn>] [--yes]

A demo runs as its own role when demo.yaml sets `snowflake.role` to anything but ACCOUNTADMIN.
`bootstrap` (deploy.py's `role` step) runs as `snowflake.admin_role` (default ACCOUNTADMIN) and only
creates the role, grants it to the presenter(s) and the optional demo user, and grants the account-level
privileges a demo needs. Everything else is created as the demo role, so the role owns every demo object and
`teardown.py` can drop them all as that role. `drop` (teardown.py's last step) refuses while the role still
owns anything, so nothing is orphaned under the admin role.

demo.yaml keys (snowflake:):
  role             the demo role, e.g. CAT_CQ_DEMO_ROLE
  admin_role       role used for bootstrap and drop (default ACCOUNTADMIN). With the Demo Dave bot connection
                   (haleyconnect_bot, user DEMO_BOT_SVC) use DEMO_ADMIN_ROLE: CREATE ROLE/USER/DATABASE/WAREHOUSE
                   and MANAGE GRANTS only, no ACCOUNTADMIN.
  grant_to_users   presenters who also get the role (the connection's user always does), e.g. [HMASSA]
  demo_user        optional presenter user, created without a password (set auth separately) and dropped on teardown
  account_grants   extra account-level privileges, e.g. ["CREATE INTEGRATION"]
"""
import argparse
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from render import load_config  # noqa: E402
from sf import SnowError, demo_role, q, run_sql, scalar  # noqa: E402

BASE_GRANTS = ["CREATE DATABASE", "CREATE WAREHOUSE"]


def _admin(cfg):
    return cfg["snowflake"].get("admin_role", "ACCOUNTADMIN")


def bootstrap(cfg, conn):
    role = demo_role(cfg)
    if not role:
        print("role: demo runs as ACCOUNTADMIN; nothing to bootstrap")
        return
    sf, admin = cfg["snowflake"], _admin(cfg)
    # the connection's user always gets the role (so later steps can run as it), plus any presenters listed
    users = list(dict.fromkeys([scalar("SELECT CURRENT_USER()", conn, role=admin)] + list(sf.get("grant_to_users", []))))
    stmts = [f"CREATE ROLE IF NOT EXISTS {role} COMMENT = {q('Isolated demo role: ' + cfg.get('demo', '') + ' (' + sf['database'] + ')')}",
             f"GRANT ROLE {role} TO ROLE {admin}"]   # admin inherits it, so it can always clean up after it
    stmts += [f"GRANT ROLE {role} TO USER {u}" for u in users]
    if sf.get("demo_user"):
        u = sf["demo_user"]
        stmts += [f"CREATE USER IF NOT EXISTS {u} DEFAULT_ROLE = {role} DEFAULT_WAREHOUSE = {sf['warehouse']} "
                  f"COMMENT = {q('Demo presenter user for ' + sf['database'])}",
                  f"GRANT ROLE {role} TO USER {u}"]
    stmts += [f"GRANT {p} ON ACCOUNT TO ROLE {role}" for p in BASE_GRANTS + list(sf.get("account_grants", []))]
    stmts.append(f"GRANT DATABASE ROLE SNOWFLAKE.CORTEX_USER TO ROLE {role}")
    run_sql(";\n".join(stmts) + ";", conn, role=admin)
    print(f"role: {role} ready (granted to {', '.join(users + ([sf['demo_user']] if sf.get('demo_user') else []))})")
    # Optional: only exist on some accounts, so a failure is not fatal.
    for s in [f"GRANT CREATE ONTOLOGY DOMAIN ON ACCOUNT TO ROLE {role}",
              f"GRANT USAGE ON DATABASE SNOWFLAKE_INTELLIGENCE TO ROLE {role}",
              f"GRANT USAGE ON SCHEMA SNOWFLAKE_INTELLIGENCE.AGENTS TO ROLE {role}"]:
        try:
            run_sql(s, conn, role=admin)
        except SnowError as e:
            print(f"  skipped: {s} ({str(e).strip().splitlines()[-1][:120]})")


def exists(cfg, conn):
    role = demo_role(cfg)
    return bool(role) and any(r for rs in run_sql(f"SHOW ROLES LIKE {q(role)}", conn, role=_admin(cfg)) for r in rs)


def owned(cfg, conn):
    """Objects the demo role still owns, as 'TYPE NAME' strings."""
    role = demo_role(cfg)
    if not exists(cfg, conn):
        return []
    rows = [r for rs in run_sql(f"SHOW GRANTS TO ROLE {role}", conn, role=_admin(cfg)) for r in rs]
    return [f"{r['granted_on']} {r['name']}" for r in rows if r.get("privilege") == "OWNERSHIP"]


def drop(cfg, conn, force=False):
    role = demo_role(cfg)
    if not role:
        return
    left = owned(cfg, conn)
    if left and not force:
        sys.exit(f"role: {role} still owns {len(left)} object(s), not dropping it:\n  - " + "\n  - ".join(left))
    stmts = []
    if cfg["snowflake"].get("demo_user"):
        stmts.append(f"DROP USER IF EXISTS {cfg['snowflake']['demo_user']}")
    stmts.append(f"DROP ROLE IF EXISTS {role}")
    run_sql(";\n".join(stmts) + ";", conn, role=_admin(cfg))
    print("dropped", ", ".join(s.split()[-1] for s in stmts))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("demo_dir")
    ap.add_argument("action", choices=["bootstrap", "check", "drop"])
    ap.add_argument("--connection")
    ap.add_argument("--force", action="store_true", help="drop the role even if it still owns objects")
    a = ap.parse_args()
    cfg, _ = load_config(a.demo_dir)
    conn = a.connection or cfg["snowflake"]["connection"]
    if a.action == "bootstrap":
        bootstrap(cfg, conn)
    elif a.action == "check":
        left = owned(cfg, conn)
        print(f"{demo_role(cfg)} owns {len(left)} object(s)" + ("".join(f"\n  - {x}" for x in left)))
        sys.exit(1 if left else 0)
    else:
        drop(cfg, conn, a.force)


if __name__ == "__main__":
    main()

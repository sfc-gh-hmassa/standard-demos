#!/usr/bin/env python3
"""Build (or top up) a Business Ontology from a declarative ontology.yaml.

Usage:
  python3 tools/ontology_build.py --connection <conn> --file path/ontology.yaml [--dry-run]

Idempotent: creates only the domains, terms, relationships and links that are missing, then
approves new terms. Run it as the role that should own the domains (the demo role), because
ontology visibility follows the owning role.

API notes learned the hard way (see skills/semantic-layer-demo/references/gotchas.md):
- The first argument of every SYSTEM$ ontology function must be a string constant.
- Subdomains are created by passing the dotted path to CREATE_ONTOLOGY_DOMAIN.
- APPROVE_ALL_ONTOLOGY_TERMS needs a JSON array of id *strings*.
- Semantic-view links need entityQualifier + subObjectType + subObjectName.
- Views are linked with refType VIEW (TABLE fails with 'Not a table').
"""
import argparse
import json
import sys
import yaml

sys.path.insert(0, __import__("os").path.dirname(__file__))
from sf import dollar, q, run_sql, system_json  # noqa: E402

BATCH = 25


def batch_system(stmts, conn):
    """Run many SELECT SYSTEM$... statements, BATCH per snow call; return parsed results in order."""
    out = []
    for i in range(0, len(stmts), BATCH):
        for rs in run_sql("\n".join(s + ";" for s in stmts[i:i + BATCH]), conn):
            v = next(iter(rs[0].values()))
            out.append(json.loads(v) if isinstance(v, str) else v)
    return out


def ref_key(ref):
    return (ref["refType"], ref["fqn"].upper(), (ref.get("dimensionName") or "").upper(),
            (ref.get("entityQualifier") or "").upper(), (ref.get("subObjectName") or "").upper())


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--connection", required=True)
    ap.add_argument("--file", required=True)
    ap.add_argument("--dry-run", action="store_true")
    a = ap.parse_args()
    spec = yaml.safe_load(open(a.file))
    conn, dry = a.connection, a.dry_run

    # 1. Domains, parents first
    dom_id = {}
    for d in spec["domains"]:
        g = system_json(f"SELECT SYSTEM$GET_ONTOLOGY_GRAPH({q(d)})", conn)
        found = [x for x in (g.get("domains") or []) if x["name"] == d.split(".")[-1]] if not g.get("error") else []
        if found:
            dom_id[d] = found[0]["domainId"]
        elif dry:
            print("would create domain", d)
        else:
            r = system_json(f"SELECT SYSTEM$CREATE_ONTOLOGY_DOMAIN({q(d)})", conn)
            if r.get("error"):
                sys.exit(f"domain {d}: {r}")
            dom_id[d] = str(r.get("domainId") or r.get("id"))
            print("created domain", d, dom_id[d])

    # 2. Existing terms, relationships, links in these domains
    term_id, rels, links = {}, set(), set()
    for d, did in dom_id.items():
        g = system_json(f"SELECT SYSTEM$GET_ONTOLOGY_GRAPH({q(did)})", conn)
        for t in g.get("terms", []):
            if t.get("status") != "DELETED":
                term_id.setdefault(t["name"], str(t["termId"]))
        for r in g.get("relationships", []):
            rels.add((str(r["sourceTermId"]), str(r["targetTermId"]), r["relationshipType"]))
    for name, tid in term_id.items():
        for s in system_json(f"SELECT SYSTEM$GET_ONTOLOGY_TERM_ASSETS({q(tid)}, '')", conn).get("assets", []):
            rt = {"Table": "TABLE", "View": "VIEW", "Column": "COLUMN", "Semantic View": "SEMANTIC_VIEW"}.get(s["objectType"], s["objectType"])
            links.add((tid, ref_key({"refType": rt, **{k: s.get(k) for k in ("fqn", "dimensionName", "entityQualifier", "subObjectName")}})))

    # 3. Terms
    missing = [t for t in spec["terms"] if t["name"] not in term_id]
    stmts = []
    for t in missing:
        if t["domain"] not in dom_id:
            sys.exit(f"term {t['name']}: unknown domain {t['domain']}")
        payload = {"name": t["name"], "domainId": dom_id[t["domain"]], "itemKind": t["kind"],
                   "description": t.get("description") or "", "sourceType": "MANUAL"}
        if t.get("synonyms"):
            payload["synonyms"] = t["synonyms"]
        if t.get("formula"):
            payload["formula"] = t["formula"]
        stmts.append(f"SELECT SYSTEM$DRAFT_ONTOLOGY_TERM({dollar(json.dumps(payload))})")
    if dry:
        print(f"would draft {len(missing)} terms")
    elif stmts:
        new = []
        for t, r in zip(missing, batch_system(stmts, conn)):
            if r.get("error"):
                sys.exit(f"term {t['name']}: {r}")
            term_id[t["name"]] = str(r["termId"])
            new.append(str(r["termId"]))
        for i in range(0, len(new), 50):
            r = system_json(f"SELECT SYSTEM$APPROVE_ALL_ONTOLOGY_TERMS({q(json.dumps(new[i:i + 50]))})", conn)
            if r.get("error"):
                sys.exit(f"approve: {r}")
        print(f"drafted and approved {len(new)} terms")

    # 4. Relationships
    stmts = []
    for r in spec.get("relationships", []):
        s, t = term_id.get(r["source"]), term_id.get(r["target"])
        if not s or not t:
            if dry:
                continue
            sys.exit(f"relationship {r}: unknown term")
        if (s, t, r["type"]) not in rels:
            stmts.append(f"SELECT SYSTEM$CREATE_ONTOLOGY_RELATIONSHIP({q(s)}, {q(t)}, {q(r['type'])})")
    if dry:
        print(f"would create {len(stmts)}+ relationships")
    elif stmts:
        errs = [r for r in batch_system(stmts, conn) if r.get("error")]
        if errs:
            sys.exit(f"relationships: {errs[:3]}")
        print(f"created {len(stmts)} relationships")

    # 5. Links
    stmts = []
    for l in spec.get("links", []):
        tid = term_id.get(l["term"])
        if not tid:
            if dry:
                continue
            sys.exit(f"link {l}: unknown term")
        if (tid, ref_key(l["ref"])) not in links:
            stmts.append(f"SELECT SYSTEM$CREATE_ONTOLOGY_ASSOCIATION({q(tid)}, {dollar(json.dumps(l['ref']))}, {q(l['role'])})")
    if dry:
        print(f"would create {len(stmts)}+ links")
    elif stmts:
        errs = [r for r in batch_system(stmts, conn) if r.get("error")]
        if errs:
            sys.exit(f"links: {errs[:3]}")
        print(f"created {len(stmts)} links")

    print(f"done: terms={len(spec['terms'])} relationships={len(spec.get('relationships', []))} links={len(spec.get('links', []))}")


if __name__ == "__main__":
    main()

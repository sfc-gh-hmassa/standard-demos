#!/usr/bin/env python3
"""Export a live Business Ontology subtree to a declarative, name-based ontology.yaml.

Usage:
  python3 tools/ontology_export.py --connection <conn> --root "CAT Core" --out path/ontology.yaml

The output is the input format of ontology_build.py: domains by fully-qualified name, terms by
name (names must be unique across the exported domains), relationships and asset links by term name.
Ids are dropped so the file can be rebuilt in any account.
"""
import argparse
import sys
import yaml

sys.path.insert(0, __import__("os").path.dirname(__file__))
from sf import q, system_json  # noqa: E402

REF_TYPE = {"Table": "TABLE", "View": "VIEW", "Column": "COLUMN", "Semantic View": "SEMANTIC_VIEW"}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--connection", required=True)
    ap.add_argument("--root", required=True, help="root domain name, e.g. 'CAT Core'")
    ap.add_argument("--out", required=True)
    a = ap.parse_args()

    root = system_json(f"SELECT SYSTEM$GET_ONTOLOGY_GRAPH({q(a.root)})", a.connection)
    if root.get("error"):
        sys.exit(root)
    # Domains: build fqn from parent chain
    doms = {d["domainId"]: d for d in root["domains"]}

    def fqn(did):
        d = doms[did]
        p = d.get("parentDomainId")
        return (fqn(p) + "." if p in doms else "") + d["name"]

    terms, rels, links = {}, set(), set()
    for did in doms:
        g = system_json(f"SELECT SYSTEM$GET_ONTOLOGY_GRAPH({q(did)})", a.connection)
        for t in g["terms"]:
            terms[t["termId"]] = t
        for r in g["relationships"]:
            rels.add((r["sourceTermId"], r["targetTermId"], r["relationshipType"]))
        for s in g["associations"]:
            links.add(s.get("associationId"))

    out_terms, name_of, assets = [], {}, []
    for tid in terms:
        t = system_json(f"SELECT SYSTEM$GET_ONTOLOGY_TERM({q(tid)})", a.connection)
        if t.get("status") == "DELETED":
            continue
        name_of[tid] = t["name"]
        e = {"name": t["name"], "domain": fqn(t["domain"]["domainId"]), "kind": t["itemKind"],
             "description": t.get("description")}
        if t.get("formula"):
            e["formula"] = t["formula"]
        if t.get("synonyms"):
            e["synonyms"] = t["synonyms"]
        out_terms.append(e)
        for s in system_json(f"SELECT SYSTEM$GET_ONTOLOGY_TERM_ASSETS({q(tid)}, '')", a.connection).get("assets", []):
            ref = {"refType": REF_TYPE.get(s["objectType"], s["objectType"]), "fqn": s["fqn"]}
            if ref["refType"] == "TABLE" and s.get("objectName"):
                ref["objectName"] = s["objectName"]
            for k in ("dimensionName", "entityQualifier", "subObjectType", "subObjectName"):
                if s.get(k):
                    ref[k] = s[k]
            assets.append({"term": t["name"], "role": s["associationRole"], "ref": ref})

    dupes = {n for n in name_of.values() if list(name_of.values()).count(n) > 1}
    if dupes:
        sys.exit(f"term names must be unique for a name-based export; duplicates: {sorted(dupes)}")
    doc = {
        "root": a.root,
        "domains": sorted({fqn(d) for d in doms}, key=lambda s: (s.count("."), s)),
        "terms": sorted(out_terms, key=lambda e: (e["domain"], e["name"])),
        "relationships": sorted([{"source": name_of[s], "target": name_of[t], "type": ty}
                                 for s, t, ty in rels if s in name_of and t in name_of],
                                key=lambda r: (r["source"], r["type"], r["target"])),
        "links": sorted(assets, key=lambda x: (x["term"], x["ref"]["fqn"], str(x["ref"].get("subObjectName")))),
    }
    with open(a.out, "w") as f:
        yaml.safe_dump(doc, f, sort_keys=False, width=110, allow_unicode=True)
    print(f"domains={len(doc['domains'])} terms={len(doc['terms'])} relationships={len(doc['relationships'])} links={len(doc['links'])}")


if __name__ == "__main__":
    main()

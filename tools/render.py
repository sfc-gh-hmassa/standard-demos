#!/usr/bin/env python3
"""Render a demo's Jinja templates with its demo.yaml.

Usage:
  python3 tools/render.py <demo-dir> [--out <dir>]

Reads <demo-dir>/demo.yaml. <demo-dir> can be in this repo or in the customer-demos repo. If it has
`derived_from: standard/<demo>`, that path is resolved in this repo (the one these tools live in) and the standard's
templates are used and the customer's own templates/ (if any) override files with the same path. Every file under
templates/ is rendered to <out> (default <demo-dir>/build/) with the `.j2` suffix dropped.
Values from the standard demo.yaml are the defaults; the customer demo.yaml overrides them (deep merge).
"""
import argparse
import os
import sys

import jinja2
import yaml

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def deep_merge(base, over):
    out = dict(base)
    for k, v in (over or {}).items():
        out[k] = deep_merge(out[k], v) if isinstance(v, dict) and isinstance(out.get(k), dict) else v
    return out


def load_config(demo_dir):
    cfg = yaml.safe_load(open(os.path.join(demo_dir, "demo.yaml")))
    roots = [os.path.join(demo_dir, "templates")]
    parent = cfg.get("derived_from")
    if parent and os.path.abspath(os.path.join(REPO, parent)) != os.path.abspath(demo_dir):
        pdir = os.path.join(REPO, parent)
        pcfg, proots = load_config(pdir)
        cfg = deep_merge(pcfg, {k: v for k, v in cfg.items() if k != "derived_from"})
        roots = roots + proots
    return cfg, roots


def render(demo_dir, out_dir=None):
    cfg, roots = load_config(demo_dir)
    out_dir = out_dir or os.path.join(demo_dir, "build")
    env = jinja2.Environment(loader=jinja2.FileSystemLoader([r for r in roots if os.path.isdir(r)]),
                             undefined=jinja2.StrictUndefined, keep_trailing_newline=True,
                             trim_blocks=True, lstrip_blocks=True)
    env.filters["sqlstr"] = lambda s: "'" + str(s).replace("'", "''") + "'"
    seen = set()
    for root in roots:
        if not os.path.isdir(root):
            continue
        for dp, _, files in os.walk(root):
            for fn in files:
                rel = os.path.relpath(os.path.join(dp, fn), root)
                if rel in seen or fn.startswith("."):
                    continue
                seen.add(rel)
                text = env.get_template(rel).render(**cfg)
                dest = os.path.join(out_dir, rel[:-3] if rel.endswith(".j2") else rel)
                os.makedirs(os.path.dirname(dest), exist_ok=True)
                with open(dest, "w") as f:
                    f.write(text)
    return cfg, out_dir, sorted(seen)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("demo_dir")
    ap.add_argument("--out")
    a = ap.parse_args()
    if not os.path.exists(os.path.join(a.demo_dir, "demo.yaml")):
        sys.exit(f"no demo.yaml in {a.demo_dir}")
    _, out, files = render(a.demo_dir, a.out)
    print(f"rendered {len(files)} files to {out}")


if __name__ == "__main__":
    main()

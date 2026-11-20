#!/usr/bin/env python3
"""Run the before / after / Sense agents on a demo's eval questions and grade them against SQL ground truth.

Usage:
  python3 tools/run_eval.py <demo-dir> [--agents before,after,sense] [--ids 1,2,26] [--runs 2] [--workers 6]

Steps: render the templates, compute ground truth with each question's truth_sql, load the questions
into <DB>.AGENTS.EVAL_QUESTIONS, call SNOWFLAKE.CORTEX.DATA_AGENT_RUN for each agent x question x run,
grade, and write <demo-dir>/eval/SCORECARD.md. Raw responses go to <demo-dir>/eval/runs/ (gitignored).
"""
import argparse
import concurrent.futures as cf
import datetime
import json
import os
import re
import sys

import yaml

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from render import render  # noqa: E402
from sf import dollar, run_sql, scalar, use_demo_role  # noqa: E402

DASHES = {"\u2010": "-", "\u2011": "-", "\u2012": "-", "\u2013": "-", "\u2014": "-", "\u2212": "-"}


def norm(t):
    for k, v in DASHES.items():
        t = t.replace(k, v)
    return re.sub(r"\s+", " ", t)


WORDS = {"zero": 0, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10}


def numbers(t):
    """All numbers in a text, with thousands separators removed; '$11.70M' -> 11700000; 'one' -> 1."""
    out = [float(WORDS[w.lower()]) for w in re.findall(r"\b(" + "|".join(WORDS) + r")\b", t, re.I)]
    for m in re.finditer(r"\$?\s?(\d[\d,]*(?:\.\d+)?)\s*(M|million|K|thousand|B|billion)?\b", t, re.I):
        v = float(m.group(1).replace(",", ""))
        u = (m.group(2) or "").lower()
        v *= {"m": 1e6, "million": 1e6, "k": 1e3, "thousand": 1e3, "b": 1e9, "billion": 1e9}.get(u, 1)
        out.append(v)
    return out


def grade(q, truth, answer):
    c = q["check"]
    lead = norm(answer)[: q.get("lead", 400)]
    t = c["type"]
    if t in ("number", "money"):
        tv = float(truth)
        tol = c.get("tolerance", 0.01 if t == "money" else 0.0)
        ok = any(abs(v - tv) <= max(tol * abs(tv), 0.5 if t == "number" else 0) for v in numbers(lead))
    elif t == "counts":   # "A=1, B=2": every count must appear
        ok = all(any(abs(v - float(n)) < 0.5 for v in numbers(lead)) for _, n in re.findall(r"(\w+)=(\d+)", truth))
    else:
        code, _, name = str(truth).partition(" ")
        tail = str(truth).split("then ")[-1]
        subs = {"{truth}": re.escape(str(truth)), "{truth_code}": re.escape(code), "{truth_name}": re.escape(name),
                "{truth_tail}": re.escape(tail.split(" ")[0]) + "|" + re.escape(" ".join(tail.split(" ")[1:]))}
        pats = [functools_reduce(p, subs) for p in c["patterns"]]
        ok = all(re.search(p, lead, re.I) for p in pats)
    for p in c.get("also", []):
        ok = ok and bool(re.search(p, norm(answer), re.I))
    return bool(ok)


def functools_reduce(p, subs):
    for k, v in subs.items():
        p = p.replace(k, v)
    return p


def ask(conn, agent_fqn, question, path):
    body = json.dumps({"messages": [{"role": "user", "content": [{"type": "text", "text": question}]}], "stream": False})
    for attempt in range(4):
        try:
            v = scalar(f"SELECT SNOWFLAKE.CORTEX.DATA_AGENT_RUN('{agent_fqn}', {dollar(body)})", conn)
            r = json.loads(v)
            break
        except Exception as e:  # transient connection errors: retry
            r = {"error": str(e)[-500:]}
    json.dump(r, open(path, "w"))
    content = r.get("content", []) if isinstance(r, dict) else []
    text = " ".join(c.get("text", "") for c in content if c.get("type") == "text")
    tools = [c["tool_use"].get("name") for c in content if c.get("type") == "tool_use"]
    return text or ("ERROR " + json.dumps(r)[:300]), tools


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("demo_dir")
    ap.add_argument("--agents", default="before,after,sense")
    ap.add_argument("--ids")
    ap.add_argument("--runs", type=int, default=1)
    ap.add_argument("--workers", type=int, default=6)
    ap.add_argument("--connection")
    a = ap.parse_args()
    cfg, build, _ = render(a.demo_dir)
    conn = a.connection or cfg["snowflake"]["connection"]
    use_demo_role(cfg)   # evaluate as the presenter would: the isolated demo role
    db = cfg["snowflake"]["database"]
    qs = yaml.safe_load(open(os.path.join(build, "eval", "questions.yaml")))["questions"]
    if a.ids:
        keep = {int(x) for x in a.ids.split(",")}
        qs = [q for q in qs if q["id"] in keep]

    # Ground truth (and question values) from SQL, in one call
    stmts = []
    for q in qs:
        stmts.append(q["truth_sql"])
        if q.get("q_sql"):
            stmts.append(q["q_sql"])
    res = iter(run_sql(";\n".join(stmts) + ";", conn))
    for q in qs:
        q["truth"] = str(next(iter(next(res)[0].values())))
        if q.get("q_sql"):
            q["question"] = q["question"].replace("{q_value}", str(next(iter(next(res)[0].values()))))
        if re.fullmatch(r"-?\d+\.0+", q["truth"]):
            q["truth"] = q["truth"].split(".")[0]
    rows = ",\n".join(f"({q['id']}, '{q['category']}', $${q['question']}$$, $${q['truth']}$$)" for q in qs)
    run_sql(f"CREATE TABLE IF NOT EXISTS {db}.AGENTS.EVAL_QUESTIONS (ID NUMBER, CATEGORY STRING, QUESTION STRING, GROUND_TRUTH STRING);\n"
            f"DELETE FROM {db}.AGENTS.EVAL_QUESTIONS WHERE ID IN ({','.join(str(q['id']) for q in qs)});\n"
            f"INSERT INTO {db}.AGENTS.EVAL_QUESTIONS VALUES {rows};", conn)

    runs_dir = os.path.join(a.demo_dir, "eval", "runs")
    os.makedirs(runs_dir, exist_ok=True)
    stamp = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
    jobs = []
    for ag in a.agents.split(","):
        for r in range(1, a.runs + 1):
            for q in qs:
                jobs.append((ag, r, q))
    results = []
    with cf.ThreadPoolExecutor(a.workers) as ex:
        futs = {ex.submit(ask, conn, f"{db}.AGENTS.{cfg['agents'][ag]}", q["question"],
                          os.path.join(runs_dir, f"{stamp}_{ag}_{q['id']:02d}_r{r}.json")): (ag, r, q) for ag, r, q in jobs}
        for f in cf.as_completed(futs):
            ag, r, q = futs[f]
            text, tools = f.result()
            ok = grade(q, q["truth"], text)
            results.append(dict(agent=ag, run=r, id=q["id"], category=q["category"], ok=ok, ntools=len(tools),
                                truth=q["truth"], answer=norm(text)[:600]))
            print(f"{ag:6s} r{r} Q{q['id']:02d} {'PASS' if ok else 'fail'}  tools={len(tools)}", flush=True)
    json.dump(results, open(os.path.join(runs_dir, f"{stamp}_results.json"), "w"), indent=1)

    # Scorecard
    lines = [f"# Scorecard — {cfg['company']['name']} ({stamp})", "",
             f"Agents in `{db}.AGENTS`, {len(qs)} questions, {a.runs} run(s) each. Ground truth from each question's `truth_sql`.", "",
             "| Agent | Run | Rule-dependent | Control | Avg tool calls | Failed |", "|---|---|---|---|---|---|"]
    for ag in a.agents.split(","):
        for r in range(1, a.runs + 1):
            rs = [x for x in results if x["agent"] == ag and x["run"] == r]
            rule = [x for x in rs if x["category"] == "rule"]
            ctl = [x for x in rs if x["category"] == "control"]
            fails = sorted(x["id"] for x in rs if not x["ok"])
            lines.append(f"| {ag} | {r} | {sum(x['ok'] for x in rule)}/{len(rule)} | {sum(x['ok'] for x in ctl)}/{len(ctl)} | "
                         f"{sum(x['ntools'] for x in rs)/max(len(rs),1):.1f} | {', '.join(map(str, fails)) or '—'} |")
    lines += ["", "## Questions and ground truth", "", "| ID | Type | Question | Truth |", "|---|---|---|---|"]
    lines += [f"| {q['id']} | {q['category']} | {q['question']} | {q['truth']} |" for q in sorted(qs, key=lambda q: q["id"])]
    lines += ["", "## Failed answers", ""]
    for x in sorted(results, key=lambda x: (x["agent"], x["run"], x["id"])):
        if not x["ok"]:
            lines.append(f"- **{x['agent']} r{x['run']} Q{x['id']}** (truth `{x['truth']}`): {x['answer'][:300]}")
    out = os.path.join(a.demo_dir, "eval", "SCORECARD.md")
    open(out, "w").write("\n".join(lines) + "\n")
    print("\n".join(lines[:4 + 2 + len(a.agents.split(",")) * a.runs + 2]))
    print("wrote", out)


if __name__ == "__main__":
    main()

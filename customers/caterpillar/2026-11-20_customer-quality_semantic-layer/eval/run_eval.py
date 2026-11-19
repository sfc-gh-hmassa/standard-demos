"""Run CQ_AGENT_BEFORE and CQ_AGENT_AFTER on the 20 eval questions and save answers + tool traces."""
import json, subprocess, sys, os, concurrent.futures as cf

CONN = "haleyconnect"
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "runs")
os.makedirs(OUT, exist_ok=True)
AGENTS = {"before": "CAT_CQ_DEMO.AGENTS.CQ_AGENT_BEFORE", "after": "CAT_CQ_DEMO.AGENTS.CQ_AGENT_AFTER"}
PRE = ""
ENV = dict(os.environ, SNOWFLAKE_CONNECTIONS_HALEYCONNECT_ROLE="CAT_CQ_DEMO_ROLE", SNOWFLAKE_CONNECTIONS_HALEYCONNECT_WAREHOUSE="CAT_CQ_WH")


import tempfile
def sql(q):
    f = tempfile.NamedTemporaryFile("w", suffix=".sql", delete=False)
    f.write("USE ROLE CAT_CQ_DEMO_ROLE;\nUSE SECONDARY ROLES NONE;\nUSE WAREHOUSE CAT_CQ_WH;\n" + q + ";\n"); f.close()
    p = subprocess.run(["snow", "sql", "-c", CONN, "--format", "json", "-f", f.name], capture_output=True, text=True, timeout=1500)
    os.unlink(f.name)
    try:
        return json.loads(p.stdout)[-1]
    except Exception:
        return {"error": (p.stdout + p.stderr)[-2000:]}


def run(agent_key, qid, question):
    body = json.dumps({"messages": [{"role": "user", "content": [{"type": "text", "text": question}]}], "stream": False})
    assert "$$" not in body
    res = sql(f"SELECT SNOWFLAKE.CORTEX.DATA_AGENT_RUN('{AGENTS[agent_key]}', $${body}$$) AS R")
    raw = res[0]["R"] if isinstance(res, list) and res else json.dumps(res)
    try:
        resp = json.loads(raw)
    except Exception:
        resp = {"raw": raw}
    text, tools = [], []
    for c in resp.get("content", []) if isinstance(resp, dict) else []:
        if c.get("type") == "text":
            text.append(c.get("text", ""))
        elif c.get("type") == "tool_use":
            tu = c.get("tool_use", {})
            tools.append({"name": tu.get("name"), "input": tu.get("input")})
    out = {"agent": agent_key, "id": qid, "question": question, "answer": "\n".join(text).strip(), "tools": tools}
    if not text:
        out["raw"] = str(raw)[:3000]
    json.dump(out, open(f"{OUT}/{agent_key}_{qid:02d}.json", "w"), indent=1)
    return agent_key, qid, len(out["answer"])


if __name__ == "__main__":
    qs = sql("SELECT ID, QUESTION FROM CAT_CQ_DEMO.AGENTS.EVAL_CQ_QUESTIONS ORDER BY ID")
    only = sys.argv[1:]  # optional: agent keys
    jobs = [(a, int(r["ID"]), r["QUESTION"]) for r in qs for a in AGENTS if not only or a in only]
    with cf.ThreadPoolExecutor(max_workers=8) as ex:
        for f in cf.as_completed([ex.submit(run, *j) for j in jobs]):
            try:
                print(*f.result(), flush=True)
            except Exception as e:
                print("ERR", e, flush=True)

"""Minimal Snowflake helper: runs SQL through the `snow` CLI with a named connection.

Every tool in this repo uses a snow CLI connection name (never credentials), so the same
scripts work for any account the presenter has configured with `snow connection add`.
"""
import json
import os
import subprocess
import tempfile


class SnowError(RuntimeError):
    pass


def demo_role(cfg):
    """The demo's isolated role, or None when the demo runs as the connection's own role (ACCOUNTADMIN)."""
    r = (cfg.get("snowflake", {}).get("role") or "").upper()
    return None if r in ("", "ACCOUNTADMIN") else r


def use_demo_role(cfg):
    """Make every later snow call in this process (and child tools) run as the demo role."""
    r = demo_role(cfg)
    if r:
        os.environ["DEMO_ROLE"] = r
    return r


def conn_args(connection, role=None):
    """snow CLI connection flags; role defaults to $DEMO_ROLE, so tools run as the demo role once it's set."""
    role = role or os.environ.get("DEMO_ROLE")
    return ["-c", connection] + (["--role", role] if role else [])


def run_sql(sql, connection, timeout=900, role=None):
    """Run one or more statements; return a list of result sets (one list of row dicts per statement)."""
    with tempfile.NamedTemporaryFile("w", suffix=".sql", delete=False) as f:
        f.write(sql)
        path = f.name
    try:
        p = subprocess.run(["snow", "sql", *conn_args(connection, role), "--format", "json", "-f", path],
                           capture_output=True, text=True, timeout=timeout)
    finally:
        os.unlink(path)
    if p.returncode != 0:
        raise SnowError((p.stdout + p.stderr)[-3000:])
    out = json.loads(p.stdout or "[]")
    # snow returns a flat list for a single statement and a list of lists for several
    if out and isinstance(out[0], dict):
        return [out]
    return out


def scalar(sql, connection, role=None):
    """Run a single statement and return the first column of the first row."""
    rows = run_sql(sql, connection, role=role)[-1]
    return next(iter(rows[0].values())) if rows else None


def system_json(sql, connection):
    """Run a SELECT SYSTEM$...() and parse its JSON string result."""
    v = scalar(sql, connection)
    return json.loads(v) if isinstance(v, str) else v


def q(s):
    """Quote a value for a single-quoted SQL string literal."""
    return "'" + str(s).replace("'", "''") + "'"


def dollar(s):
    """Wrap text in $$ ... $$; refuses text that contains $$."""
    if "$$" in s:
        raise ValueError("text contains $$")
    return "$$" + s + "$$"

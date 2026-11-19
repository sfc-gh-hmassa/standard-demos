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


def run_sql(sql, connection, timeout=900):
    """Run one or more statements; return a list of result sets (one list of row dicts per statement)."""
    with tempfile.NamedTemporaryFile("w", suffix=".sql", delete=False) as f:
        f.write(sql)
        path = f.name
    try:
        p = subprocess.run(["snow", "sql", "-c", connection, "--format", "json", "-f", path],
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


def scalar(sql, connection):
    """Run a single statement and return the first column of the first row."""
    rows = run_sql(sql, connection)[-1]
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

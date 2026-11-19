#!/bin/bash
# Usage: run_one.sh <before|after> <id> "<question>"   (retries on intermittent OAuth connect failures)
AG=$1; ID=$2; Q=$3
OUT="$(cd "$(dirname "$0")" && pwd)/runs"; mkdir -p "$OUT"
NAME=CAT_CQ_DEMO.AGENTS.CQ_AGENT_$(echo $AG | tr a-z A-Z)
BODY=$(python3 -c 'import json,sys; print(json.dumps({"messages":[{"role":"user","content":[{"type":"text","text":sys.argv[1]}]}],"stream":False}))' "$Q")
F=/tmp/run_${AG}_${ID}.sql
printf "USE WAREHOUSE CAT_CQ_WH;\nSELECT SNOWFLAKE.CORTEX.DATA_AGENT_RUN('%s', \$\$%s\$\$) AS R;\n" "$NAME" "$BODY" > $F
R=$OUT/${AG}_$(printf %02d $ID)${RUN:+_r$RUN}.raw.json
for t in 1 2 3 4 5 6; do
  snow sql -c cat_cq_demo --format json -f $F > $R 2>&1
  grep -q "Could not connect" $R || break
  sleep $((t*4))
done
rm -f $F
echo "$AG $ID done (attempts=$t)"

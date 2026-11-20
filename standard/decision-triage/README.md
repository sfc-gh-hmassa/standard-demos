# Standard demo: Snowflake Decision - warranty & NCR triage (ACME Manufacturing)

**Deck:** in progress (Demo Dave). Add the Google Slides and Drive folder links here when `google_slides_id` is set in
`deck/deck.yaml`.

Snowflake Decision (`AI_COMPLETE(model => 'snowflake-decision', ...)`, public preview 2026-11-20) asks
choice, score and true/false questions of every row in a table and returns probabilities plus confidence.
This demo triages ACME warranty claims and nonconformance reports, routes each claim by confidence
(auto-action vs human review), and surfaces the planted Brightline hose lot L-5150 safety story.
Act 2 routes maintenance work orders to crews.

## Run order (connection `haleyconnect_bot`)
| Step | File | Role | What it shows |
|---|---|---|---|
| 1 | `sql/01_setup.sql` | DEMO_ADMIN_ROLE | isolated role, WH, DB, CORTEX_USER grant |
| 2 | `sql/02_data.sql` | DEMO_DECISION_MFG_ROLE | 100k synthetic claims, hidden true label |
| 3 | `sql/03_triage.sql` | presenter | **live**: 4 questions per claim, 5k rows |
| 4 | `sql/04_routing.sql` | presenter | queues, accuracy, lot watchlist |
| 5 | `sql/05_compare.sql` | presenter | Decision vs general LLM, 500 rows |
| 6 | `sql/06_work_orders.sql` | presenter | Act 2: crew routing + page-now |
| - | `sql/99_teardown.sql` | DEMO_ADMIN_ROLE | drop everything |

## Gotchas (verified 2026-11-20)
- Output is a JSON string: wrap in `PARSE_JSON`. A malformed prompt returns **NULL, not an error**; `CLAIMS_DECIDED.call_failed` catches it and routing sends those to human review.
- True/false type is `'noul'` -> `:answers:<q>:noul` (no confidence field).
- Score `criteria` is an **array**, lowest to highest -> `:score` is fractional 0..n-1. Score confidence is often low (~0.2-0.3); route severity on the score, not its confidence.
- Choice -> `:choice` and `:confidence` (route on `confidence`, not the top probability).
- Account needs `CORTEX_ENABLED_CROSS_REGION` in AWS_US / AWS_GLOBAL / ANY_REGION (demo account: ANY_REGION).
- **Never put `SAMPLE`/`TABLESAMPLE` in the same query as a `snowflake-decision` call**: it fails with
  `SQL execution internal error ... 300010:558931247` even for 1 row. Materialize the sample first (`CLAIMS_SAMPLE`,
  `WORK_ORDERS_SAMPLE`, `COMPARE_SET`, deterministic `ORDER BY HASH(id, n) LIMIT n`). Fixed-size `SAMPLE` also rejects `SEED`.
- AI functions need `USE AI FUNCTIONS` **and** `CORTEX_USER`. This account revoked `USE AI FUNCTIONS` from PUBLIC and
  only ACCOUNTADMIN can grant it, so it sits on `DEMO_AI_FUNCTIONS_ROLE` (one-time ACCOUNTADMIN setup, granted to
  DEMO_ADMIN_ROLE); `01_setup.sql` grants that role to the demo role. Missing it: `Unknown function AI_COMPLETE`.
- Credits per query: `SNOWFLAKE.ACCOUNT_USAGE.CORTEX_AI_FUNCTIONS_USAGE_HISTORY` by `query_id` (metrics = input/output tokens).

Status: **deployed and run end to end 2026-11-20** on haleyconnect_bot (01-06). Results: `eval/SCORECARD.md`. Deck: `deck/deck.yaml`.

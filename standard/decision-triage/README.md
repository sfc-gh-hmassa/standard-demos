# Standard demo: Snowflake Decision - warranty & NCR triage (ACME Manufacturing)

Snowflake Decision (`AI_COMPLETE(model => 'snowflake-decision', ...)`, public preview 2026-11-20) asks
choice, score and true/false questions of every row in a table and returns probabilities plus confidence.
This demo triages ACME warranty claims and nonconformance reports, routes each claim by confidence
(auto-action vs human review), and surfaces the planted Brightline hose lot L-5150 safety story.
Act 2 routes maintenance work orders to crews.

## Run order (connection `haleyconnect_bot`)
| Step | File | Role | What it shows |
|---|---|---|---|
| 1 | `build/sql/01_setup.sql` | DEMO_ADMIN_ROLE | isolated role, WH, DB, CORTEX_USER grant |
| 2 | `build/sql/02_data.sql` | DEMO_DECISION_MFG_ROLE | 100k synthetic claims, hidden true label |
| 3 | `build/sql/03_triage.sql` | presenter | **live**: 4 questions per claim, 5k rows |
| 4 | `build/sql/04_routing.sql` | presenter | queues, accuracy, lot watchlist |
| 5 | `build/sql/05_compare.sql` | presenter | Decision vs general LLM, 500 rows |
| 6 | `build/sql/06_work_orders.sql` | presenter | Act 2: crew routing + page-now |
| - | `build/sql/99_teardown.sql` | DEMO_ADMIN_ROLE | drop everything |

## Gotchas (verified 2026-11-20)
- Output is a JSON string: wrap in `PARSE_JSON`. A malformed prompt returns **NULL, not an error**; `CLAIMS_DECIDED.call_failed` catches it and routing sends those to human review.
- True/false type is `'noul'` -> `:answers:<q>:noul` (no confidence field).
- Score `criteria` is an **array**, lowest to highest -> `:score` is fractional 0..n-1. Score confidence is often low (~0.2-0.3); route severity on the score, not its confidence.
- Choice -> `:choice` and `:confidence` (route on `confidence`, not the top probability).
- Account needs `CORTEX_ENABLED_CROSS_REGION` in AWS_US / AWS_GLOBAL / ANY_REGION (demo account: ANY_REGION).

Status: SQL written and compile-checked for the AI_COMPLETE expressions; **not yet deployed / run end-to-end**. Eval scorecard and Google Slides deck to follow.

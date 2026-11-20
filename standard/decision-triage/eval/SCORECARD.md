# Scorecard: Snowflake Decision standard demo (ACME), run 2026-11-20

Account sfsenorthamerica-hmassa_aws1, connection `haleyconnect_bot`, role `DEMO_DECISION_MFG_ROLE`,
warehouse ACME_DECISION_WH (XSMALL). Model `snowflake-decision`. Credits from
`SNOWFLAKE.ACCOUNT_USAGE.CORTEX_AI_FUNCTIONS_USAGE_HISTORY` (by query_id).

## Demo 1: warranty & NCR triage (03, 04): 5,000 claims, 4 questions per call

| Metric | Value |
|---|---|
| Claims triaged / failed calls | 5,000 / 0 |
| Wall-clock (CTAS) | 170 s |
| Tokens (in / out) | 3,198,688 / 20,000 |
| Credits | 0.0672 |
| Defect type correct (vs hidden label) | 5,000 / 5,000 (100.0%) |
| Auto-routed (choice confidence >= 0.80) | 4,895 (97.9%), all correct |
| Sent to human review | 105 (2.1%): 100 install_error, 5 cosmetic |

**Caveat for slides:** the synthetic claims use only 90 distinct texts (10 failure modes x 4 templates, model and
part swapped in), so 100% shows the pipeline works, not real-world accuracy. Present the confidence routing,
not the accuracy number. Distinct, messier claim text is the next improvement to `02_data.sql`.

### Queue split (ROUTE_SUMMARY)

| Route | Claims | % |
|---|---|---|
| QUALITY_ENGINEERING | 1,555 | 31.1 |
| SUPPLIER_RECOVERY | 1,431 | 28.6 |
| SAFETY_QUEUE | 1,226 | 24.5 |
| AUTO_APPROVE_GOODWILL | 499 | 10.0 |
| DEALER_CHARGEBACK | 184 | 3.7 |
| HUMAN_REVIEW | 105 | 2.1 |

Safety queue = hose rupture 721, relief valve 229, e-stop 206, bearing 60, install error 8, seal leak 2.

### L-5150 watchlist (LOT_WATCHLIST)

| Supplier | Part | Lot | Hose claims | In safety queue | Avg P(supplier at fault) |
|---|---|---|---|---|---|
| SUP_BRIGHTLINE | HS-5150 | L-5150 | 509 | 509 (100%) | 0.78 |

509 of the 722 hose ruptures in the sample are on L-5150; no other hose lot reaches 10 claims.

## Cost & speed vs a general-purpose LLM (05): same 500 claims, one choice question

| Model | Accuracy | Wall-clock | Tokens in / out | Credits | Credits per 1k rows |
|---|---|---|---|---|---|
| snowflake-decision | 1.000 | 31.0 s | 97,005 / 500 | 0.00204 | 0.0041 |
| claude-sonnet-4-5 (structured output) | 1.000 | 29.7 s | 369,816 / 17,695 | 0.825 | 1.65 |

About **405x fewer credits** for the same answers. Wall-clock is a tie at 500 rows because both run in parallel
inside one query; don't claim a latency win from this run (the release note's ~1.58 ms/row is the source for speed).

## Demo 2: work-order routing (06): 1,000 work orders, crew + page_now

| Action | Work orders |
|---|---|
| PLANNER_REVIEW (crew confidence < 0.80) | 493 |
| CREW_BACKLOG | 321 |
| PAGE_ON_CALL (P(page now) >= 0.70) | 186 |

Failed calls: 0. Safety items never went straight to a backlog: light curtain 53 paged / 79 planner review,
guard interlock bypassed 18 / 108. Same text scores differently across rows (light curtain P(page) 0.50-0.84), which
is the run-to-run variation the guardrails warn about; sell the planner-review queue, not determinism.

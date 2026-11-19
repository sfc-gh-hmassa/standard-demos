# Before vs After scorecard: four-domain ontology (Nov 19, 2026)

25 questions: 14 rule-dependent (10 customer quality + 4 supplier quality) and 11 controls. Graded automatically by `eval/grade.py` against SQL ground truth. All runs as CAT_CQ_DEMO_ROLE with secondary roles off.

| Agent | Runs | Rule-dependent | Controls | Avg tool calls |
|---|---|---|---|---|
| CQ_AGENT_BEFORE: 4 team semantic views | r1, r2 | 1/14, 1/14 | 11/11, 11/11 | 2.7 |
| CQ_AGENT_AFTER: 4-domain ontology + governed SVs (final config) | r6, r7 | **14/14, 14/14** | **11/11, 11/11** | 5.6 |
| CQ_AGENT_AFTER: before the search fallback | r1–r3 | 13, 10, 7 /14 | 5, 5, 6 /11 | about 9 |

## Supplier questions (new)

| # | Question | Before (supplier team view) | After |
|---|---|---|---|
| 21 | Worst hose lot? | "24 lots tied at 15,000 PPM" | L-2417: 199.5 per 1K in the field (passed inspection at PPM 0) |
| 22 | Recovery from the supplier? | Can't: no recovery terms | $4.76M of $11.70M (12-month window, 60%) |
| 23 | Machines to contain? | Can't: "suspect lot" isn't defined | 340 (lot L-2417) |
| 24 | Is the 797F hose problem a supplier lot issue? | "Partly / only about 10%" (passes) | Partly: L-2417 explains the FAC_DCE Q2-2024 spike |
| 25 | Open SCARs (control) | 1 | 1 |

## What I found and fixed

1. **Ontology search returns nothing for newly created domains.** For about 2 hours after the rebuild, every `business_ontology` search returned "No objects found". When it will start returning results isn't documented. The after agent now reads the four domains directly (`SYSTEM$GET_ONTOLOGY_GRAPH` / `GET_ONTOLOGY_TERM`) when search is empty, which brought it from inconsistent to 25/25 twice.
2. **Q6 grain:** the agent ranked model + failure mode pairs. It now answers at the grain the question asks for.
3. **Q15 names:** I linked the Dealer name column (`DIM_DEALER.NAME`) and told the agent to show names with codes.
4. **Q24 answer key corrected** from "Yes" to "Partly". The other 47 hose lots fail at the normal rate, so the agent's answer was the right one.
5. **Q4 accepts two readings.** 685 maps the dealer customer code through `XREF_CUST_CD`. 939 goes from the engine serial number to the machine owner, and it includes the roughly 4,000 SIMS rows with no customer code. Both follow the Customer Identity Rule.

**Not re-run yet:** the Sense agent. Its context still points to the deleted single domain until the Sense scope is updated, which needs your confirmation.


## Update: Cortex Sense added to the after agent (Nov 19, evening)

After = Cortex Sense (CAT_CUSTOMER_QUALITY, rebuilt on the four domains, query history off) + ontology search + governed views.

| Agent | Runs | Rule-dependent | Controls | Avg tool calls |
|---|---|---|---|---|
| Before: 4 team views | r1, r2 | 1/14, 1/14 | 11/11, 11/11 | 2.7 |
| After: Sense + ontology | r8, r9 | 13/14, 14/14 | 11/11, 11/11 | 3.5 |
| Ontology only (previous config) | r6, r7 | 14/14, 14/14 | 11/11, 11/11 | 5.6 |
| Sense only (CQ_AGENT_SENSE) | r8, r9 | 14/14, 13/14 | 11/11, 11/11 | 2.8 |

**Misses (each failed one run and passed the other):**
- **After Q10:** ranked by the safety gate instead of the global-miner downtime rule.
- **Sense-only Q4:** hedged on the customer count instead of giving a number.

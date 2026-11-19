# How we built the semantic layer demo (CAT first, then the ACME standard, Nov 2026)

The narrative behind the CAT version (`customer-demos` repo:
`customers/caterpillar/2026-11-20_customer-quality_semantic-layer`) and the standard it became. Written for whoever (human or snowbot) builds the next customer version.

## Goal
A session for CAT Customer Quality on 2026-11-20: show semantics → Business Ontology → Cortex Sense on data shaped
like CAT's GBLQUAL tables, isolated in its own role, with before/after agents graded on questions, and a deck in the
Snowflake template following the "Business Ontology & AI Context" story.

## Order of work (what we did, and what we'd do now)

| # | Step | What happened | Now encoded in |
|---|---|---|---|
| 1 | Synthetic data | Modelled on CAT table shapes (warranty claims, SIMS service, Product Link faults, safety). Planted grain, identity, population, safety, CPI, archetype and cohort problems. | `templates/sql/01_data.sql.j2` |
| 2 | Team semantic views | One per team, each "certified" and each wrong as a company answer. | `templates/sql/03_semantic_views.sql.j2` |
| 3 | Ground truth + eval | 20 questions, later 25, then 26; rule vs control. Grader per question. | `templates/eval/questions.yaml.j2`, `tools/run_eval.py` |
| 4 | Before agent | Analyst tools on the team views. 1/14 on rule questions, 11/11 controls. | `templates/agents/01_before_agent.sql.j2` |
| 5 | Ontology v1 | One domain, built from a rules doc with the business-ontology skill. | — (superseded) |
| 6 | Governed views + semantic view | Rules applied in SQL; the ontology links to them. | `02_governed.sql.j2`, `QUALITY_GOVERNED_SV` |
| 7 | After agent | Ontology search + direct graph reads + governed views. 14/14. | `02_after_agent.sql.j2` |
| 8 | Cortex Sense | Context over RAW/ATOMIC/SEMANTIC + rules doc + ontology; query history OFF. Sense-only agent 13-14/14 with fewer tool calls. | `templates/sense/scope.yaml.j2`, `03_sense_agent.sql.j2` |
| 9 | Isolation | Demo role owns every object and domain; separate demo user; secondary roles off. | `references/presenting.md` |
| 10 | Four-domain hierarchy | CAT Core → Global Quality → Customer Quality + Supplier Quality; supplier data, views, questions added. No re-parent API, so domains were rebuilt. | `ontology.yaml.j2`, supplier part of `02_governed.sql.j2` |
| 11 | Deck | First attempts didn't match the reference decks; rebuilt on a copy of a reference deck, trimmed to the AI Context arc, "Where you are" rebuilt around one question. | `references/deck.md` |
| 12 | Claim audit | Slides named agents that didn't exist and counts that were stale; the "real answer" pattern wasn't in the ontology. Added team-metric nodes, governed Failure Count and Failure Count Usage policy; fixed slides. | `ontology.yaml.j2` (Failure Count star), Q26 |
| 13 | Presenter session | Secondary roles leaked other domains into the demo role; turning them off broke the default warehouse. | `references/gotchas.md` |
| 14 | Standard | Repo created; CAT copied as-is; ACME baseline templated from the live CAT DDL and ontology export, deployed, evaluated. | this repo |

## Decisions and why
- **Synthetic data with planted problems**, not a copy of customer data: the answer key is known, the eval is
  honest, and nothing sensitive leaves the customer.
- **Team views stay "certified"**: the point is that each is right for its team. The ontology adds the shared
  meaning on top; it doesn't replace the views.
- **Governed views in SQL + ontology links**: the ontology says what is true; the governed views make it queryable;
  links connect the two so any agent can find the governed object.
- **Query history off in Sense**: it contained the ground-truth SQL.
- **Policy text on the team-metric nodes**: traces showed agents retrieve nodes more reliably than policies.
- **Eval graded on the lead of the answer**: the customer reads the first sentence.

## What went wrong (short list; details in skills/semantic-layer-demo/references/gotchas.md)
DNS for underscore hostnames, `USE ROLE` under role-restricted PATs, derived semantic-view metrics, the
APPROVE id-string format, link ref formats, ontology search lag for new domains, slide claims drifting from the
demo, secondary roles and default warehouse in Snowsight, correlated synthetic keys (found when templating ACME).

## Results
- CAT (2026-11-19, demo role, 2 runs): before 1/14 rule, 11/11 control; after (Sense + ontology) 13-14/14; Sense-only
  13-14/14 at 2.8 tool calls vs 5.6 for ontology-only.
- ACME baseline: see `standard/semantic-layer/eval/SCORECARD.md`.

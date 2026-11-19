# Standard demo: semantic layer → Business Ontology → Cortex Sense

**Status: built and deployed** as ACME Manufacturing in haleyconnect (`ACME_MFG_DEMO`, warehouse `ACME_MFG_WH`,
ACCOUNTADMIN). Generalized from the Caterpillar version
(`customer-demos` repo: `customers/caterpillar/2026-11-20_customer-quality_semantic-layer`).

## The story
1. **Where you are**: four certified team semantic views (warranty, dealer service, telematics, supplier) each give a
   different answer to "how many failures?" (C-700 discharge hose: warranty rows 368, telematics fault-days 719,
   governed 252).
2. **Enrich**: a four-domain Business Ontology (ACME Core → Global Quality → Product Quality + Supplier Quality,
   49 nodes, 76 edges, 75 links) holds the entities, governed metrics and policies, linked to tables, columns and
   view metrics.
3. **Serve**: Cortex Sense context `ACME_PRODUCT_QUALITY` over the data, rules doc and ontology (query history off).
4. **Prove**: before / after / Sense-only agents on 26 questions with SQL ground truth. See `eval/SCORECARD.md`.

## Verified (2026-11-19)
Teardown then a full rebuild from an empty account: `deploy.py` ran in 2m52s (Sense build ~5 min more). Eval after
rebuild, 2 runs: before 2/15 rule, 10/11 control; after 14-15/15 rule; Sense-only 13-15/15 rule.
CAT's ontology was untouched (`ontology_build.py --dry-run` against it: 0 to create).

## Files
| Path | What |
|---|---|
| `demo.yaml` | Every customer-specific value: company, objects, models, failure modes, planted story, suppliers |
| `templates/sql/` | 00 setup · 01 synthetic data with planted problems · 02 governed views + supplier data · 03 semantic views |
| `templates/ontology/ontology.yaml.j2` | The ontology, declarative |
| `templates/docs/` | Rules document and live-step addendum (uploaded to the DOCS stage) |
| `templates/sense/scope.yaml.j2` | Cortex Sense scope |
| `templates/agents/` | Before, after (Sense + ontology), Sense-only agents |
| `templates/eval/questions.yaml.j2` | Questions, ground-truth SQL, grading checks |
| `eval/SCORECARD.md` | Latest eval results |

## Deploy / evaluate / remove
```bash
python3 tools/deploy.py standard/semantic-layer          # render + sql + docs + ontology + sense + agents
# wait for the Sense build (get-context last_processed_at), then
python3 tools/run_eval.py standard/semantic-layer --runs 2
python3 tools/teardown.py standard/semantic-layer         # asks for confirmation
```
Full guidance: `skills/semantic-layer-demo/SKILL.md`. Customer versions: `skills/demo-customizer/SKILL.md`.

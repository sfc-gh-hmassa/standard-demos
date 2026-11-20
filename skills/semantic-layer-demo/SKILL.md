---
name: semantic-layer-demo
description: Build, deploy, verify and present the standard "semantic layer → Business Ontology → Cortex Sense" demo (team semantic views disagree; an ontology holds the shared rules; Sense serves them; before/after agents graded on SQL ground truth). Use for the ACME baseline or any customer version in the standard-demos repo. Triggers: semantic layer demo, ontology demo, Cortex Sense demo, before after agent demo, deploy standard demo, rebuild ACME demo, run demo eval, team views give different answers.
---

# Semantic layer demo

Repos (siblings): `standard-demos` (this skill, tools, `standard/semantic-layer/`) and `customer-demos` (private;
customer versions at `customers/<customer>/<date>_<topic>_semantic-layer/`). Always run the tools from
`standard-demos/tools/`, passing the demo folder from either repo.
To create a new customer version, use the **demo-customizer** skill first; this skill deploys and verifies it.

## The story (don't change the shape)
1. **Where you are**: four certified team semantic views (warranty, dealer service, telematics, supplier) each answer
   "how many failures?" differently, and none is the company answer.
2. **Enrich**: a four-domain Business Ontology (Core → Global Quality → Product/Customer Quality + Supplier Quality)
   holds entities, governed metrics and policies, linked to the exact tables, columns and view metrics.
3. **Serve**: a Cortex Sense context indexes the data, the ontology and the rules doc.
4. **Prove**: before agent (team views only), after agent (Sense + ontology), Sense-only agent, graded on ~15
   rule-dependent and ~11 control questions against SQL ground truth.

Planted problems (each is a rule the ontology must hold): claim revisions, telematics fault-days, repowered engine
serials, dealer-specific customer codes, warranty cost population (STD, final revision TOTAL_PAID), safety gate, field
campaign holdout, customer archetype, a bad supplier lot that passed incoming inspection, supplier recovery window,
lot containment. See `references/how-it-works.md`.

## Workflow

Every command runs from the repo root and uses the snow CLI connection named in `demo.yaml` (`snowflake.connection`).
Never put credentials in files; if a connection is missing, ask the user to run `snow connection add`.

1. **Check config**: read `<demo>/demo.yaml` (customer versions deep-merge over `standard/semantic-layer/demo.yaml`).
   Confirm the database, warehouse, role and connection with the user before creating anything.
2. **Render**: `python3 tools/render.py <demo>` → `<demo>/build/` (sql, docs, ontology, sense, agents, eval).
3. **Deploy data and views**: `python3 tools/deploy.py <demo> --steps sql`.
   **Check the planted story before going on** (queries in `references/how-it-works.md` §Checks): hero cohort rate
   ≫ other cohorts, bad lot ≈1.7x next lot with 0 PPM, team views give larger counts than the governed view.
4. **Docs + ontology**: `--steps docs,ontology`. Idempotent; re-run after edits. Verify with
   `tools/ontology_export.py --root "<root>"` (counts must match the yaml) and `ontology_build.py --dry-run` (0 to create).
5. **Sense**: `--steps sense`, then poll get-context until `last_processed_at` is not 1970. Query history stays off.
6. **Agents**: `--steps agents`.
7. **Eval**: `python3 tools/run_eval.py <demo> --runs 2`. Writes `<demo>/eval/SCORECARD.md`.
   Pass bar: before fails most rule questions and passes controls; after and Sense agents ≥ 13/15 rule, all controls.
   If an after-agent question fails, read the trace (`eval/runs/*.json`, tool_use / tool_result) to see which
   node or rule it did not retrieve, fix the ontology text or agent instructions, re-run that question.
8. **Deck** (every demo has one): copy the ACME standard deck (`standard/semantic-layer/deck/deck.yaml`) into the
   customer's Drive folder `Demo Dave/customer-demos/<customer>/<folder>/`, recompute every `facts` entry from steps 4-7,
   replace text with Slides `replaceAllText` scoped by page, and check every claim (counts, agent names, links). See
   `references/deck.md`.
9. **Presenter setup**: `references/presenting.md` (role isolation, secondary roles, default warehouse, preview questions).
10. **Teardown** (only when the user asks): `python3 tools/teardown.py <demo>` (confirms first).

## Stop and ask the user
- Before creating a database, role, user or warehouse in a new account.
- Before teardown, deleting ontology domains, or changing a user's defaults (default role, secondary roles, warehouse).
- Before changing anything in an existing customer demo that has a scheduled call.

## References
- `references/how-it-works.md`: data model, rules, objects, checks, eval design.
- `references/gotchas.md`: everything that broke and how to avoid it. **Read before step 3.**
- `references/presenting.md`: live flow, preview questions, Snowsight setup.
- `references/deck.md`: slide flow and how to customize it.

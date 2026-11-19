---
name: demo-customizer
description: Turn a standard demo from the standard-demos repo into a customer-specific version saved in the private customer-demos repo under customers/<customer>/<YYYY-MM-DD>_<call-topic>_<demo>/ — gather the customer's context, write the customer demo.yaml (overrides only), render, hand off to the demo's deploy skill, and record what was built. Intended for the snowbot automator and for SEs. Triggers: customize demo for customer, make a customer version of the demo, new customer demo, adapt standard demo, snowbot demo, prepare demo for <customer> call.
---

# Demo customizer

Two sibling repos: `standard-demos` (standards, tools, skills) and `customer-demos` (private, customer versions).
Repo layout and conventions: each repo's `README.md`. A customer version is **the standard demo + one
`demo.yaml` of overrides** (+ optional `templates/` files that replace the standard's file with the same path).
`tools/render.py` deep-merges the customer `demo.yaml` over the standard's.

## Inputs (ask for anything missing; never invent customer facts)
1. Standard demo (e.g. `standard/semantic-layer`).
2. Customer name, call date, call topic → folder `customer-demos/customers/<customer-slug>/<YYYY-MM-DD>_<topic-slug>_<demo>/`.
3. Customer context, from the AE/SE, call notes, CRM, or the customer's own metadata:
   - what they call their product/asset, their models/product lines, plants, regions, dealer/channel names;
   - their real table and column names if known (the demo may mirror their shapes, never their data);
   - the business rules and definitions their teams disagree on;
   - the questions they want answered (these become the preview and eval questions);
   - which teams own which views, and any catalog (e.g. Alation) or BI tools to mention.
4. Target account and snow CLI connection, and whether the presenter needs an isolated role/user.

## Steps
1. **Create the folder** in `customer-demos` and write `demo.yaml` with `derived_from: standard/<demo>`,
   `standard_commit: <git rev-parse --short HEAD in standard-demos>`, `customer`, `call` (date, topic),
   `status: draft`, and only the keys that change (company, snowflake, sense, agents, ontology, models, failure_modes,
   hero, suppliers, parts, bad_lot, ...). Use a database and warehouse name unique to this customer. Always override `sense.context`, `sense.tool_name`,
   `sense.description` and the four `ontology` domain names: they are plain text in the standard and would still say ACME.
2. **Map their story onto the planted problems.** Every rule they care about should correspond to one planted problem
   (see the demo skill's `references/how-it-works.md`). If a rule has no slot, add it as a template override
   (`templates/...` in the customer folder) and note it in the README. Don't drop the core planted problems.
3. **Render** (`python3 ~/standard-demos/tools/render.py <folder>`) and read the rendered `build/` files: names, question wording,
   ontology descriptions must read naturally for this customer.
4. **Review gate**: show the user the `demo.yaml`, the rendered question list and anything overridden. Get approval
   before deploying.
5. **Deploy and verify** with the demo's skill (semantic-layer-demo: steps 3-7). Do not skip the planted-story
   checks or the eval.
6. **Deck**: copy the reference deck for this customer and update every number and name (see the demo skill's
   `references/deck.md`). Second review gate before anything is shared with the customer.
7. **Record**: README.md in the folder (what was built, links to deck and scorecard, known gaps), `status:
   delivered-ready` in `demo.yaml`, commit on a branch of `customer-demos` and open a PR. Never commit credentials, raw
   agent runs or customer data. Template fixes found along the way go to `standard-demos` as their own PR.

## Rules
- Synthetic data only. Mirroring table/column names is fine; never load customer data into a demo account.
- Every number on a slide comes from the deployed demo, not from the standard's reference values.
- If the customer needs something the standard can't express, say so and propose a template change in
  `standard/` (benefits every future customer) rather than a one-off fork.

# Automator (snowbot) — spec

**Status: not built.** The snowbot turns a standard demo into a customer version. Its procedure is already written as the `skills/demo-customizer` skill; the snowbot should load that skill rather than re-implement it.

## Input

- Which standard demo (`standard/<demo>`).
- Customer name, call date, call topic.
- Customer context: their table shapes, business rules, team names, questions they care about.

## Output

A new folder in the `customer-demos` repo: `customers/<customer>/<YYYY-MM-DD>_<call-topic>_<demo>/` containing

- `demo.yaml`: `derived_from` points at the standard; everything customer-specific is here.
- The rendered SQL, ontology build, Sense scope, agent specs and eval questions.
- A README and playbook for the call.

## Open design questions

- How much the snowbot generates versus copies from the standard (data shapes, planted problems,
  rules, questions).
- Where it runs (Cortex Code skill, scheduled automation, Slack bot) and who reviews before deploy.
- Whether customer folders are deployed by the snowbot or only generated for an SE to deploy.

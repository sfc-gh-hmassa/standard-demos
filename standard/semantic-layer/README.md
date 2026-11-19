# Standard demo: semantic layer → Business Ontology → Cortex Sense

**Status: planned.** The first build of this demo was the Caterpillar version
(`customers/caterpillar/2026-11-20_customer-quality_semantic-layer`). This folder will hold the
generic version, rebuilt for **ACME Manufacturing**.

## The story (same for every customer)

1. **Where you are:** each team has a certified semantic view, and each gives a different answer
   to the same question (claim rows vs fault days vs service jobs).
2. **Enrich:** a Business Ontology holds the shared meaning: entities, governed metrics, and the
   policies that say which number to use when, linked to the tables and view metrics.
3. **Serve:** Cortex Sense delivers that context to every agent.
4. **Prove:** the same model with and without the context, graded on rule-dependent and control
   questions against SQL ground truth.

## Plan for the ACME baseline

- `demo.yaml`: company name, database (`ACME_MFG_DEMO`), role, warehouse, domains, rules, questions.
- `sql/` templates with `{{DATABASE}}`, `{{ROLE}}`, `{{WAREHOUSE}}` placeholders, numbered 01–10.
- An ontology build script (not just API calls run by hand), so the graph can be recreated.
- Deploys with ACCOUNTADMIN into its own database; teardown script included.
- Eval harness parameterized by connection and agent names (no hardcoded paths).
- Generic deck and playbook with the same flow as the CAT deck.

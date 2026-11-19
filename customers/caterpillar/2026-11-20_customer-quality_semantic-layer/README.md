# Caterpillar — Customer Quality (semantic layer demo)

Delivered for the CAT Customer Quality session on 2026-11-20. Synthetic data modelled on CAT's
GBLQUAL tables. It shows team semantic views giving different answers, a four-domain Business
Ontology that holds the shared rules, and Cortex Sense serving that context to agents,
graded before and after on 26 questions.

Full walkthrough, talk track and morning-of checklist: [PLAYBOOK.md](PLAYBOOK.md). Deck: see `demo.yaml`.

## Contents

| Path | What |
|---|---|
| `sql/01_base_data.sql` | Base dims + raw sources with planted problems (extracted from the playbook, see caveat) |
| `sql/02`–`07` | Before agent, ground truth, eval table, governed views, after agent, Sense-only agent |
| `sql/08_demo_user.sql` | Demo login that only sees CAT objects |
| `sql/09_supplier_quality.sql` | Supplier Quality tables, views and semantic views |
| `sql/10_revert_field_campaign.sql` | Resets the live ontology step |
| `sql/cat_cortex_sense_build.sql` | Live Cortex Sense worksheet |
| `agent/` | Agent specs (ontology + Sense) |
| `ontology/ontology.yaml` | Declarative export of the live ontology; rebuild with `python3 tools/ontology_build.py --connection cat_cq_demo --file <this folder>/ontology/ontology.yaml` |
| `ontology/cat_ontology_export.json` | Full export of the live ontology (4 domains, 49 nodes, 76 edges, 75 links) with term descriptions |
| `sense/` | Cortex Sense scope files and ontology snapshots/ids |
| `eval/` | Runner, extractor, grader, scorecard |
| `cat_cq_definitions.md`, `cat_cq_field_campaign_addendum.md` | Rules doc and live-step addendum (uploaded to `@CAT_CQ_DEMO.DOCS.ONTOLOGY_SRC`) |

## Known gaps (copied as-is)

- **Not on the template yet.** This version predates `standard/semantic-layer` and uses CAT names (DIM_MACHINE,
  PRIME_PRODUCT_SN, RAW_SIMS_SERVICE...), so it doesn't render from the standard templates. The ontology rebuilds from
  `ontology/ontology.yaml`; the SQL here is what was deployed.
- **`01_base_data.sql` is unverified.** It was extracted from the playbook, which plants the hose
  spike in 2025 Q2; the deployed data uses 2024 Q2.
- The eval scripts here use the `cat_cq_demo` snow connection. For new versions use `tools/run_eval.py`.
- Raw eval runs, the Alation pptx/pdf and `eval/answers.json` were left out on purpose.

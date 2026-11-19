# standard-demos

Reusable Snowflake demos, the customer-specific versions built from them, and the tools and skills to build more.

```
standard-demos/
├── standard/<demo>/                                    generic, reusable version of a demo (templates + demo.yaml)
├── customers/<customer>/<YYYY-MM-DD>_<call>_<demo>/    a version delivered to one customer
├── tools/                                              render, deploy, ontology build/export, eval, teardown
├── skills/                                             Cortex Code skills for building demos (and the future snowbot)
├── docs/                                               how the demos were built
└── automator/                                          spec for the snowbot that creates customer versions
```

## How it works

- A **standard demo** is a set of Jinja templates plus a `demo.yaml` with every customer-specific value. It uses
  a neutral company (ACME Manufacturing) and deploys into its own database.
- A **customer version** is a folder under `customers/` whose `demo.yaml` says `derived_from: standard/<demo>` and
  overrides only what changes. Templates placed in the customer folder replace the standard's file with the same
  path. `tools/render.py` deep-merges the two.
- The folder name records the customer, the date of the call, the call topic and the standard demo it came from.

## Demos

| Demo | Standard | Customer versions |
|---|---|---|
| Semantic layer → Business Ontology → Cortex Sense | `standard/semantic-layer` (ACME, deployed) | `customers/caterpillar/2026-11-20_customer-quality_semantic-layer` (built before the standard) |

## Tools (python3 + the `snow` CLI; uses a named snow connection, never credentials)

| Tool | What |
|---|---|
| `tools/render.py <demo>` | Render templates with `demo.yaml` into `<demo>/build/` |
| `tools/deploy.py <demo> [--steps ...]` | Run render, sql, docs, ontology, sense, agents |
| `tools/ontology_build.py` | Build or top up an ontology from a declarative yaml (idempotent) |
| `tools/ontology_export.py` | Export a live ontology to that yaml |
| `tools/run_eval.py <demo>` | Ground truth from SQL, run the agents, grade, write `eval/SCORECARD.md` |
| `tools/teardown.py <demo>` | Drop agents, Sense context, ontology domains, database, warehouse (confirms first) |

## Skills

| Skill | Use |
|---|---|
| `skills/semantic-layer-demo` | Deploy, verify, present and tear down the semantic layer demo |
| `skills/demo-customizer` | Turn a standard demo into a customer version (the snowbot's entry point) |

Install for Cortex Code by copying or linking a skill folder into `~/.snowflake/cortex/skills/`.

## Conventions

- No credentials in the repo. Connections are referenced by name (`snow sql -c <connection>`).
- No raw agent-run outputs (`eval/runs/` and `build/` are gitignored); keep the scorecard.
- Synthetic data only. Large binaries (pptx/pdf) stay in Drive; link them from the demo's README.

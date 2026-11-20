# standard-demos

Reusable Snowflake demos and the tools and skills to build them. Customer-specific versions live in a separate
private repo, **`customer-demos`**, checked out next to this one.

```
standard-demos/
├── standard/<demo>/                                    generic, reusable version of a demo (templates + demo.yaml)
├── tools/                                              render, deploy, ontology build/export, eval, teardown
├── skills/                                             Cortex Code skills for building demos (and the future snowbot)
├── docs/HOW_WE_BUILT.md                                how the first demo was built and generalized
└── automator/                                          spec for the snowbot that creates customer versions
```

## How it works

- A **standard demo** is a set of Jinja templates plus a `demo.yaml` with every customer-specific value. It uses
  a neutral company (ACME Manufacturing) and deploys into its own database.
- A **customer version** lives in the `customer-demos` repo at `customers/<customer>/<YYYY-MM-DD>_<call>_<demo>/`.
  Its `demo.yaml` says `derived_from: standard/<demo>` (resolved in this repo) and overrides only what changes;
  templates in the customer folder replace the standard's file with the same path. Run this repo's tools on it:
  `python3 ~/standard-demos/tools/deploy.py ~/customer-demos/customers/<customer>/<folder>`.
- Keep the two repos as siblings (`~/standard-demos`, `~/customer-demos`).

## Demos

| Demo | Standard | Customer versions |
|---|---|---|
| Semantic layer → Business Ontology → Cortex Sense | `standard/semantic-layer` (ACME, deployed; [standard deck](https://docs.google.com/presentation/d/1uS6crH7d5sge6PQsIEh_HoqCiNlPKLK2OTtjfHwvTGE), `deck/deck.yaml`) | in `customer-demos`: `customers/caterpillar/2026-11-20_customer-quality_semantic-layer` (built before the standard) |

## Tools (python3 + the `snow` CLI; uses a named snow connection, never credentials)

| Tool | What |
|---|---|
| `tools/render.py <demo>` | Render templates with `demo.yaml` into `<demo>/build/` |
| `tools/deploy.py <demo> [--steps ...]` | Run render, sql, docs, ontology, sense, agents |
| `tools/ontology_build.py` | Build or top up an ontology from a declarative yaml (idempotent) |
| `tools/ontology_export.py` | Export a live ontology to that yaml |
| `tools/run_eval.py <demo>` | Ground truth from SQL, run the agents, grade, write `eval/SCORECARD.md` |
| `tools/teardown.py <demo>` | Drop agents, Sense context, ontology domains, database, warehouse, then the demo role and user (confirms first) |
| `tools/demo_role.py <demo> bootstrap\|check\|drop` | Isolated demo role: create it, list what it still owns, drop it (run by deploy/teardown) |

## Skills

| Skill | Use |
|---|---|
| `skills/semantic-layer-demo` | Deploy, verify, present and tear down the semantic layer demo |
| `skills/demo-customizer` | Turn a standard demo into a customer version in `customer-demos` (the snowbot's entry point) |

Install for Cortex Code by copying or linking a skill folder into `~/.snowflake/cortex/skills/`.

## Isolated demo roles

Set `snowflake.role` in a demo's `demo.yaml` to anything but ACCOUNTADMIN, e.g. `<PREFIX>_DEMO_ROLE`, and
`deploy.py` creates that role first (step `role`), then runs every step as it, so the role owns everything the
demo creates. `teardown.py` drops it all as the role, then drops the role and the demo user, and refuses if the
role still owns anything. Customer versions should always use one. Keys: see `tools/demo_role.py`.

The Demo Dave bot uses connection `haleyconnect_bot`: service user `DEMO_BOT_SVC` (key pair), role
`DEMO_ADMIN_ROLE`, which has CREATE ROLE/USER and MANAGE GRANTS, plus CREATE DATABASE/WAREHOUSE with grant option,
and not ACCOUNTADMIN. Set `admin_role: DEMO_ADMIN_ROLE` and `grant_to_users: [HMASSA]` in those demos.

## Conventions

- No credentials in the repo. Connections are referenced by name (`snow sql -c <connection>`).
- No raw agent-run outputs (`eval/runs/` and `build/` are gitignored); keep the scorecard.
- Synthetic data only. Large binaries (pptx/pdf) stay in Drive; link them from the demo's README.
- **Every demo has a deck.** A standard demo ships a standard (ACME) Google Slides deck plus `standard/<demo>/deck/deck.yaml`
  (deck ID, Drive folder, slide flow and the source of every customer-specific fact). Customer decks are copied from the
  standard deck, never from another customer's.
- Drive mirrors the repos, under `Demo Dave/`: `standard-demos/<demo>/` holds the standard deck and other Drive assets;
  `customer-demos/<customer>/<YYYY-MM-DD>_<topic>_<demo>/` holds that customer version's deck. Record IDs, never search by name.

# standard-demos

Reusable Snowflake demos, plus the customer-specific versions built from them.

```
standard-demos/
├── standard/<demo>/                         the generic, reusable version of a demo
├── customers/<customer>/<YYYY-MM-DD>_<call>_<demo>/   a version delivered to one customer
└── automator/                               spec for the snowbot that creates customer versions
```

## How it works

- **`standard/`** holds one folder per demo type (for example `semantic-layer`). A standard demo
  uses a neutral company (ACME Manufacturing), deploys with ACCOUNTADMIN into its own database,
  and is the starting point for every customer version.
- **`customers/`** holds what was actually built for a customer. The folder name records
  the customer, the date of the call, the call topic and which standard demo it came from:
  `customers/caterpillar/2026-11-20_customer-quality_semantic-layer/`.
- Every demo folder has a **`demo.yaml`** manifest: which standard it derives from, the Snowflake
  objects it creates, the story (rules, questions, answers) and its status. The automator reads
  and writes these manifests.

## Demos

| Demo | Standard | Customer versions |
|---|---|---|
| Semantic layer → Business Ontology → Cortex Sense | `standard/semantic-layer` (ACME, planned) | `customers/caterpillar/2026-11-20_customer-quality_semantic-layer` |

## Conventions

- No credentials in the repo. Connections are referenced by name (`snow sql -c <connection>`).
- No raw agent-run outputs; keep the scorecard and grader, regenerate runs when needed.
- Large binaries (pptx/pdf) stay in Drive; link them from the demo's README.

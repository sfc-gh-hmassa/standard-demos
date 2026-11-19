# Gotchas (each one cost real time in the CAT or ACME build)

## Synthetic data
- **Arithmetic keys correlate.** Assigning model by `k mod 6`, facility by `k mod 4` and failure mode by `f*7 mod 8`
  makes whole model × facility or model × failure-mode combinations empty. Use `HASH()` or `FLOOR(k/7)` for
  independent attributes. Check the hero cohort has units *before* building anything on top.
- **`RANDOM(seed)` needs a constant seed.** Use `MOD(ABS(HASH(id,'salt')),1000)/1000.0` instead: deterministic, so
  every redeploy gives the same ground truth.
- **Make the hero effect big enough to see.** The bad lot should be ~1.7x the next-worst lot and the hero cohort far
  above every other cohort, or agents (and audiences) can't tell signal from noise.
- **Build cross-reference tables from the pairs that actually occur.** XREF_CUST_CD must give each customer codes at
  the dealers that really serve its units; generated independently, most service jobs got a NULL customer code and the
  identity trap vanished (95 customers instead of ~880). Check NULL rates on every join key the story depends on.
- **Keep an answer key table** (`RAW._TRUE_FAILURES`) and exclude it from Cortex Sense and agents.

## Semantic views
- A derived metric must reference other metrics, not aggregates (error 010220).
- DESCRIBE gives `parent_entity` = the logical table name; ontology links need it as `entityQualifier`.

## Business Ontology API
- The first argument of every `SYSTEM$` ontology function must be a string constant (no column refs).
- `APPROVE_ALL_ONTOLOGY_TERMS` takes a JSON array of id **strings**; numbers fail with "ids entries must be strings".
- Subdomains: `CREATE_ONTOLOGY_DOMAIN('Root.Child')`. There is no move/re-parent API; get the hierarchy right first.
- Links: tables `refType: TABLE`, **views `refType: VIEW`** (TABLE fails "Not a table"), columns `refType: COLUMN` with
  the three-part table fqn + `dimensionName`, semantic-view members `refType: SEMANTIC_VIEW` + `entityQualifier` +
  `subObjectType` + `subObjectName`.
- `DELETE_GLOSSARY_DOMAIN` only drops an empty domain, and a term with relationships can't be deleted. Order:
  `DELETE_ALL_GLOSSARY_ASSOCIATIONS` and `DELETE_ALL_GLOSSARY_RELATIONSHIPS` with `{"domainFilter": ...}` for **every**
  domain (edges cross domains), then `DELETE_ALL_GLOSSARY_TERMS` per domain, then drop domains child-first
  (`tools/teardown.py` does this).
- Domains are visible to the role that owns them. If the presenter must not see other teams' domains, create
  them as a dedicated role and present as a user with **secondary roles off**.
- Ontology search (`snowscope_search`) can return nothing for newly created domains for hours. Give the after
  agent a fallback: read `SYSTEM$GET_ONTOLOGY_GRAPH('<domain>')` directly.
- A policy node only helps if the agent retrieves it. Put the critical sentence ("not a failure count; use the
  governed Failure Count") on the team-metric nodes too, because those are what retrieval returns.
- Name nodes so the graph reads on screen: say which view a team metric belongs to.

## Cortex Sense
- `get-context` on a missing context raises a NotFound error (it doesn't return an empty result).
- `create-context` ignores a `description` parameter; set the description through the cortex-sense skill flow.
- Turn **query history off** in the scope: history holds the eval ground-truth SQL and leaks answers.
- After any ontology edit, `force-reprocess` the context and wait for `last_processed_at` to move.
- A brand-new context reports `last_processed_at = 1970-01-01T00:00:00Z` until its first build (~5-10 min).

## Agents and eval
- Run the eval as the role and secondary-role setting the presenter will use; results change with visibility.
- One question per call. Retry transient connection errors; they are common under parallel load.
- Grade the **lead** of the answer (first ~400 chars): the direct answer must come first.
- The before agent should still pass the control questions; if it doesn't, the team views are broken, not "dumb".

## Presenter session (Snowsight)
- With `DEFAULT_SECONDARY_ROLES = ('ALL')`, choosing the demo role still shows everything your other roles can see.
- Turning secondary roles off also removes access to your usual default warehouse: set a default warehouse the
  demo role can use, or agents fail with "no warehouse".
- Log out and back in after changing user defaults; a refresh is not enough.
- Restore user defaults after the demo.

## Connectivity (this account)
- Underscore account hostnames may stop resolving; use the hyphenated host.
- A role-restricted PAT rejects `USE ROLE`; keep scripts free of `USE ROLE` and pick the role with the connection.

## Deck
- Every slide claim must be checked against what the demo actually shows: names of agents, counts of
  nodes/edges/links, which links exist. Update counts after every ontology change.
- Google Slides API: `replaceAllText` scoped by `pageObjectIds` keeps template styling; reorder one slide per
  request; `deleteText` on an empty shape fails.

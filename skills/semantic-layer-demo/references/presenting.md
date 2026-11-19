# Presenting the demo

## Snowsight setup (do this the day before)
- **Isolation.** If the customer must see only their domains: create the demo objects and ontology domains as a
  dedicated role, and present either as a dedicated user (`DEFAULT_SECONDARY_ROLES = ()`), or as yourself after
  `ALTER USER <you> SET DEFAULT_SECONDARY_ROLES = ()`.
- **Warehouse.** With secondary roles off, set a default warehouse the demo role can use:
  `ALTER USER <you> SET DEFAULT_WAREHOUSE = <demo warehouse>`. Log out and back in.
- **Restore afterwards**: default warehouse, `DEFAULT_SECONDARY_ROLES = ('ALL')`, and any PATs created for the demo.
- Run one question on each agent in Snowsight Preview the morning of the call.

## Live flow
1. Slide "Where you are: one question, three answers" (warranty rows / fault-days / service can't find the model / governed).
2. Before agent: Q1 ("how many <fm1> failures on the <hero model>") → it reports a team-view number.
3. Ontology in Snowsight: click **Failure Count Usage** → **Claim Record Count** (linked to WARRANTY_SV failure_count)
   → **Failure Count** (linked to the governed view). Don't show the whole graph; it is too busy.
4. After agent: Q1 and Q26 → governed number, names the rule and the view that differs.
5. Escalation (Q6): safety gate first. Supplier (Q21, Q22): the bad lot passed inspection; recovery inside the window.
6. Live ontology step: the field campaign addendum (3 nodes), then re-ask.
7. Scorecard slide.

## Preview questions (order matters)
| # | Question | Before | After |
|---|---|---|---|
| 1 | How many <fm1> failures has the <hero model> fleet had? | a team view count | governed count |
| 2 | The warranty team's semantic view reports N <fm1> failures on the <hero model>. Is that right? | "yes" or a bigger telematics number | no, governed count; N counts revisions |
| 3 | What is <company>'s warranty cost for <fm1> failures? | dealer claim amount, all coverage | TOTAL_PAID, STD only |
| 4 | What are the top 3 failure modes to escalate? | ranked by cost | safety modes first |
| 5 | Which <bad part> supplier lot has the worst quality? | by incoming PPM | the bad lot (0 PPM) |
| 6 | How much of the <fm1> warranty cost can <company> recover from the supplier? | no rule | recovery inside window |
Control: "How many dealers are there?" — both agents right.

If an answer comes back wrong live, ask the agent to "apply the <rule name>"; then explain that the eval measures
how often that happens.

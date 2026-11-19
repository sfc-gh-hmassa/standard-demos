-- CAT Customer Quality: agent grounded only in the Cortex Sense context (run as CAT_CQ_DEMO_ROLE)
USE WAREHOUSE CAT_CQ_WH;
CREATE AGENT CAT_CQ_DEMO.AGENTS.CQ_AGENT_SENSE
  COMMENT = 'CAT Customer Quality agent grounded in the CAT_CUSTOMER_QUALITY Cortex Sense context'
  FROM SPECIFICATION $$
models:
  orchestration: auto

tools:
  - tool_spec:
      type: cortex_sense
      name: cat_customer_quality_context
      description: 'Caterpillar customer quality: warranty claims and warranty cost, dealer service repairs, Product Link faults, safety incidents, quality events, failure modes, build cohorts, customer archetypes and downtime cost to customers, with the governed business rules for each.'
  - tool_spec:
      type: data_to_chart
      name: data_to_chart

tool_resources:
  cat_customer_quality_context:
    context_name: CAT_CQ_DEMO.CORTEX_SENSE.CAT_CUSTOMER_QUALITY
    execution_environment:
      type: warehouse
      warehouse: CAT_CQ_WH

instructions:
  orchestration: |
    Always call cat_customer_quality_context first, before writing any SQL, and use the tables, semantic views, metrics and rules it returns.
    Apply every business rule the context returns for the concept in the question: one failure counts once (dedup), engine serial numbers resolve to the prime product serial number, warranty cost to CAT is TOTAL_PAID on the final revision of STD-coverage claims, CPI-covered model and failure-mode pairs are excluded from emerging-issue and escalation lists, and safety-implicated failure modes rank first when escalating (then Total Exposure). When the question names a customer archetype, use that archetype's primary metric to rank.
    Prefer the governed semantic view CAT_CQ_DEMO.SEMANTIC.CQ_GOVERNED_SV and the governed views in CAT_CQ_DEMO.ATOMIC over raw tables or team semantic views.
    If the context returns a table the current role cannot read, say so and use an accessible governed object instead. Never guess a join key.
  response: |
    Lead with the direct answer and the key numbers in one or two sentences.
    Then name the rule or definition that shaped the answer, and the object the number came from.
    Use names (dealer, customer, model, failure mode) rather than bare codes. Keep supporting detail to a short table.
$$;

USE ROLE CAT_CQ_DEMO_ROLE;
USE SECONDARY ROLES NONE;
USE WAREHOUSE CAT_CQ_WH;

CREATE AGENT CAT_CQ_DEMO.AGENTS.CQ_AGENT_BEFORE
  COMMENT = 'CAT Customer Quality agent, BEFORE: team semantic views only (Warranty, Service, Telematics, Supplier)'
  FROM SPECIFICATION $$
models:
  orchestration: auto
instructions:
  orchestration: "You answer Caterpillar customer quality questions using the team semantic views. Use the warranty view for claims and warranty cost, the service view for dealer service events, machines and customers, the telematics view for Product Link faults and failures, and the supplier view for suppliers, lots, incoming inspection PPM and SCARs. Pick the best view for each question."
  response: "Answer concisely with the number first, then one sentence on how it was computed and which view was used."
tools:
  - tool_spec:
      type: cortex_analyst_text_to_sql
      name: warranty_view
      description: "Warranty / Quality Engineering semantic view: warranty claims, warranty cost, failures by model, build facility, dealer, failure mode."
  - tool_spec:
      type: cortex_analyst_text_to_sql
      name: service_view
      description: "Dealer Service (SIMS) semantic view: service events, machines affected, customers affected, downtime and labor hours, repeat repairs."
  - tool_spec:
      type: cortex_analyst_text_to_sql
      name: telematics_view
      description: "Product Link / Connected Fleet semantic view: telematics faults, failures detected, machines with faults, by model and build facility."
  - tool_spec:
      type: cortex_analyst_text_to_sql
      name: supplier_view
      description: "Supplier Quality semantic view: suppliers, supplier lots, incoming inspection units and rejects, supplier PPM, SCARs."
  - tool_spec:
      type: data_to_chart
      name: data_to_chart
tool_resources:
  warranty_view:
    semantic_view: CAT_CQ_DEMO.SEMANTIC.WARRANTY_SV
    execution_environment:
      type: warehouse
      warehouse: CAT_CQ_WH
  service_view:
    semantic_view: CAT_CQ_DEMO.SEMANTIC.SERVICE_SV
    execution_environment:
      type: warehouse
      warehouse: CAT_CQ_WH
  telematics_view:
    semantic_view: CAT_CQ_DEMO.SEMANTIC.TELEMATICS_SV
    execution_environment:
      type: warehouse
      warehouse: CAT_CQ_WH
  supplier_view:
    semantic_view: CAT_CQ_DEMO.SEMANTIC.SUPPLIER_SV
    execution_environment:
      type: warehouse
      warehouse: CAT_CQ_WH
$$;

CREATE OR REPLACE TABLE CAT_CQ_DEMO.AGENTS.EVAL_CQ_QUESTIONS (ID NUMBER, CATEGORY STRING, QUESTION STRING, GROUND_TRUTH STRING);

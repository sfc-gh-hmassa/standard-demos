-- ========================================================================
--  CORTEX SENSE  ·  Caterpillar Customer Quality  ·  How we created the context
--  Run as CAT_CQ_DEMO_ROLE (secondary roles NONE), warehouse CAT_CQ_WH.
--  Steps 1-3 build a FRESH throwaway context (cat_cq_demo_live) so every command
--  runs cleanly on stage. Step 4 looks inside the context we built earlier
--  (CAT_CUSTOMER_QUALITY, id 192019312). Step 5 tears the throwaway down.
-- ========================================================================

USE ROLE CAT_CQ_DEMO_ROLE;
USE SECONDARY ROLES NONE;
USE WAREHOUSE CAT_CQ_WH;


-- ------------------------------------------------------------------------
-- 1)  Register the context  —  the named container for the index
-- ------------------------------------------------------------------------
SELECT SYSTEM$CORTEX_AGENT_CORTEX_CONTEXT_BUILDER($$
{
  "action": "create-context",
  "parameters": {
    "name": "cat_cq_demo_live",
    "database_name": "CAT_CQ_DEMO",
    "schema_name": "CORTEX_SENSE"
  }
}
$$);


-- ------------------------------------------------------------------------
-- 2)  The scope manifest  —  WHAT we index into Cortex Sense
-- ------------------------------------------------------------------------
--
--   This YAML is the whole input. Talk through it:
--     • catalog_objects     RAW (warranty, SIMS, Product Link, safety) + ATOMIC
--                           (dims, facts, governed views); answer key and eval excluded
--     • semantic_views      the four team views + CQ_GOVERNED_SV and SUPPLIER_GOVERNED_SV
--     • stage_files         the rules document the policies came from
--     • business_ontology   the four CAT domains: Core, Global Quality, Customer + Supplier Quality (49 nodes, 76 edges)
--     • query_history OFF   history holds the eval ground-truth SQL; it would leak answers
--
-- ========================  scope.yaml  ========================
--   business_domain: cat_cq_demo_live
--   status: active
--   warehouse: CAT_CQ_WH
--   sources:
--   - name: catalog_objects
--     type: snowflake_metadata
--     enabled: true
--     rules:
--     - type: pattern
--       pattern: CAT_CQ_DEMO.RAW.*
--       user_prompt: raw warranty, SIMS service, Product Link and safety tables
--     - type: pattern
--       pattern: CAT_CQ_DEMO.ATOMIC.*
--       user_prompt: atomic dims, facts, reference tables and governed views
--     - type: pattern
--       pattern: CAT_CQ_DEMO.RAW._TRUE_FAILURES
--       excluded: true
--       user_prompt: exclude the answer key table
--     - type: pattern
--       pattern: CAT_CQ_DEMO.AGENTS.*
--       excluded: true
--       user_prompt: exclude the eval questions
--   - name: semantic_views
--     type: snowflake_content
--     enabled: true
--     rules:
--     - type: pattern
--       pattern: CAT_CQ_DEMO.SEMANTIC.*
--       user_prompt: the three team semantic views plus the governed view
--   - name: stage_files
--     type: snowflake_content
--     enabled: true
--     rules:
--     - type: file
--       stage: CAT_CQ_DEMO.DOCS.ONTOLOGY_SRC
--       file_pattern: cat_cq_definitions.md
--       user_prompt: the customer quality rules document
--   - name: business_ontology
--     type: snowflake_metadata
--     enabled: true
--     rules:
--     - type: ontology_domain
--       domain: CAT Core
--       node_count: 12
--       relationship_count: 21
--       association_count: 18
--       source_file_count: 0
--       user_prompt: the CAT Core ontology domain
--     - type: ontology_domain
--       domain: CAT Core.Global Quality
--       node_count: 8
--       relationship_count: 17
--       association_count: 13
--       source_file_count: 0
--       user_prompt: the Global Quality ontology domain
--     - type: ontology_domain
--       domain: CAT Core.Global Quality.Customer Quality
--       node_count: 12
--       relationship_count: 21
--       association_count: 16
--       source_file_count: 0
--       user_prompt: the Customer Quality ontology domain
--     - type: ontology_domain
--       domain: CAT Core.Global Quality.Supplier Quality
--       node_count: 10
--       relationship_count: 14
--       association_count: 18
--       source_file_count: 0
--       user_prompt: the Supplier Quality ontology domain
--   - name: query_history
--     type: snowflake_metadata
--     enabled: false
--   additional_instructions: []
--   in_account_instructions: []
--   updated_at: '2026-11-18T21:31:50.598059+00:00'
--   version_id: v-20261118-213150-9a74ba
--   created_at: '2026-11-18T21:31:50.598059+00:00'
--   description_synced_version: v-20261118-213150-9a74ba
-- ==============================================================
--   Then write that manifest to the context's stage with put-stage-file.
--   (Below is the real escaped YAML, so this step runs as-is.)
SELECT SYSTEM$CORTEX_AGENT_CORTEX_CONTEXT_BUILDER($$
{
  "action": "put-stage-file",
  "parameters": {
    "name": "cat_cq_demo_live",
    "database_name": "CAT_CQ_DEMO",
    "schema_name": "CORTEX_SENSE",
    "path": "scope.yaml",
    "overwrite": true,
    "content": "business_domain: cat_cq_demo_live\nstatus: active\nwarehouse: CAT_CQ_WH\nsources:\n- name: catalog_objects\n  type: snowflake_metadata\n  enabled: true\n  rules:\n  - type: pattern\n    pattern: CAT_CQ_DEMO.RAW.*\n    user_prompt: raw warranty, SIMS service, Product Link and safety tables\n  - type: pattern\n    pattern: CAT_CQ_DEMO.ATOMIC.*\n    user_prompt: atomic dims, facts, reference tables and governed views\n  - type: pattern\n    pattern: CAT_CQ_DEMO.RAW._TRUE_FAILURES\n    excluded: true\n    user_prompt: exclude the answer key table\n  - type: pattern\n    pattern: CAT_CQ_DEMO.AGENTS.*\n    excluded: true\n    user_prompt: exclude the eval questions\n- name: semantic_views\n  type: snowflake_content\n  enabled: true\n  rules:\n  - type: pattern\n    pattern: CAT_CQ_DEMO.SEMANTIC.*\n    user_prompt: the three team semantic views plus the governed view\n- name: stage_files\n  type: snowflake_content\n  enabled: true\n  rules:\n  - type: file\n    stage: CAT_CQ_DEMO.DOCS.ONTOLOGY_SRC\n    file_pattern: cat_cq_definitions.md\n    user_prompt: the customer quality rules document\n- name: business_ontology\n  type: snowflake_metadata\n  enabled: true\n  rules:\n  - type: ontology_domain\n    domain: CAT Core\n    node_count: 12\n    relationship_count: 21\n    association_count: 18\n    source_file_count: 0\n    user_prompt: the CAT Core ontology domain\n  - type: ontology_domain\n    domain: CAT Core.Global Quality\n    node_count: 8\n    relationship_count: 17\n    association_count: 13\n    source_file_count: 0\n    user_prompt: the Global Quality ontology domain\n  - type: ontology_domain\n    domain: CAT Core.Global Quality.Customer Quality\n    node_count: 12\n    relationship_count: 21\n    association_count: 16\n    source_file_count: 0\n    user_prompt: the Customer Quality ontology domain\n  - type: ontology_domain\n    domain: CAT Core.Global Quality.Supplier Quality\n    node_count: 10\n    relationship_count: 14\n    association_count: 18\n    source_file_count: 0\n    user_prompt: the Supplier Quality ontology domain\n- name: query_history\n  type: snowflake_metadata\n  enabled: false\nadditional_instructions: []\nin_account_instructions: []\nupdated_at: '2026-11-18T21:31:50.598059+00:00'\nversion_id: v-20261118-213150-9a74ba\ncreated_at: '2026-11-18T21:31:50.598059+00:00'\ndescription_synced_version: v-20261118-213150-9a74ba\n"
  }
}
$$);


-- ------------------------------------------------------------------------
-- 3)  Trigger the build  —  runs in the background (minutes)
-- ------------------------------------------------------------------------
--   Narrate this: it queues the build. We don't wait on it —
--   Step 4 looks inside the context we built earlier.
SELECT SYSTEM$CORTEX_AGENT_CORTEX_CONTEXT_BUILDER($$
{
  "action": "force-reprocess",
  "parameters": {
    "name": "cat_cq_demo_live",
    "database_name": "CAT_CQ_DEMO",
    "schema_name": "CORTEX_SENSE"
  }
}
$$);


-- ------------------------------------------------------------------------
-- 3.5) List contexts  —  find the numeric id the lookup needs
-- ------------------------------------------------------------------------
--   This role sees only the CAT contexts. The lookup in Step 4 takes the ID.
SELECT SYSTEM$CORTEX_AGENT_CORTEX_CONTEXT_BUILDER($$
{
  "action": "list-contexts"
}
$$);
--   -> id 192019312 = "CAT_CUSTOMER_QUALITY"   (built)
--   -> cat_cq_demo_live: last_processed_at 1970-01-01 = build not run yet


-- ------------------------------------------------------------------------
-- 4)  Look inside  —  the context we built earlier (CAT_CUSTOMER_QUALITY)
-- ------------------------------------------------------------------------
--   Sense returns the enriched METADATA documents most relevant to the
--   question (table grain, governed views, ontology policies and metrics,
--   semantic views) -- NOT data rows. Point out in the result:
--     • V_QUALITY_EVENT_GOVERNED: "warranty cost = final-revision TOTAL_PAID, STD only"
--     • ontology nodes: Warranty Cost to CAT, Warranty Cost Population Rule,
--       Dealer Claim Amount (the team view's number) and Warranty Metric Usage
SELECT SYSTEM$CORTEX_AGENT_CORTEX_CONTEXT($$
{
  "request_structured": {
    "query": "What is Caterpillar's warranty cost for hydraulic hose failures?",
    "cortex_context_ids": [192019312]
  }
}
$$);

--   Same question to the Sense-only agent: it calls Sense, applies the rule,
--   writes and runs the SQL. Truth: $11.70M (the Warranty team view says $36.8M).
SELECT SNOWFLAKE.CORTEX.DATA_AGENT_RUN('CAT_CQ_DEMO.AGENTS.CQ_AGENT_SENSE', $$
{"messages":[{"role":"user","content":[{"type":"text","text":"What is Caterpillar's warranty cost for hydraulic hose failures?"}]}]}
$$);

--   Optional second beat: the safety gate. Truth: FM07 and FM02 first (safety),
--   then FM04 by Total Exposure. The team view ranks by cost: FM03, FM04, FM01.
SELECT SNOWFLAKE.CORTEX.DATA_AGENT_RUN('CAT_CQ_DEMO.AGENTS.CQ_AGENT_SENSE', $$
{"messages":[{"role":"user","content":[{"type":"text","text":"What are the top 3 failure modes to escalate?"}]}]}
$$);


-- ------------------------------------------------------------------------
-- 5)  Tear down the demo context  (run after the demo)
-- ------------------------------------------------------------------------
--   Removes cat_cq_demo_live only. Never touches CAT_CUSTOMER_QUALITY or the agents.
SELECT SYSTEM$CORTEX_AGENT_CORTEX_CONTEXT_BUILDER($$
{
  "action": "delete-context",
  "parameters": {
    "name": "cat_cq_demo_live",
    "database_name": "CAT_CQ_DEMO",
    "schema_name": "CORTEX_SENSE"
  }
}
$$);

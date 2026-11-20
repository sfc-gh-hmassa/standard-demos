-- 05_compare.sql  -- cost/latency comparison slide: same 500 claims, Decision vs a general-purpose LLM.
-- Read the real credits afterwards from SNOWFLAKE.ACCOUNT_USAGE.CORTEX_FUNCTIONS_USAGE_HISTORY
-- (latency up to ~1h) or from the query profile durations below. Do not hard-code numbers on slides.
USE ROLE DEMO_DECISION_MFG_ROLE;
USE WAREHOUSE ACME_DECISION_WH;
USE SCHEMA ACME_DECISION_DEMO.TRIAGE;

-- Deterministic 500-row set (fixed-size SAMPLE doesn't accept SEED, and SAMPLE must not share a query with AI_COMPLETE)
CREATE OR REPLACE TABLE COMPARE_SET AS SELECT * FROM CLAIMS ORDER BY HASH(claim_id, 7) LIMIT 500;

-- A: snowflake-decision (one choice question)
CREATE OR REPLACE TABLE COMPARE_DECISION AS
SELECT claim_id, true_fm_cd,
  PARSE_JSON(AI_COMPLETE(model => 'snowflake-decision', prompt => TO_JSON(OBJECT_CONSTRUCT(
    'state', claim_text,
    'questions', OBJECT_CONSTRUCT('defect_type', OBJECT_CONSTRUCT(
      'type','choice','instructions','Classify the primary failure mode.',
      'criteria', OBJECT_CONSTRUCT('hose_rupture','hose burst','relief_valve','relief valve failure','bearing','bearing problem',
        'seal_leak','seal leak','cooling_fan','cooling/fan','harness_chafe','wiring/electrical','estop_fault','e-stop/interlock',
        'fuel_injector','fuel/misfire','cosmetic','appearance only','install_error','installation error')))))))
    :answers:defect_type:choice::STRING AS predicted
FROM COMPARE_SET;

-- B: general-purpose LLM with structured output, same label set
CREATE OR REPLACE TABLE COMPARE_LLM AS
SELECT claim_id, true_fm_cd,
  AI_COMPLETE(model => 'claude-sonnet-4-5',
    prompt => 'Classify the primary failure mode of this claim: ' || claim_text,
    response_format => {'type':'json','schema':{'type':'object','properties':{'label':{'type':'string','enum':
      ['hose_rupture','relief_valve','bearing','seal_leak','cooling_fan','harness_chafe','estop_fault','fuel_injector','cosmetic','install_error']}},
      'required':['label']}})
    :label::STRING AS predicted
FROM COMPARE_SET;

SELECT 'snowflake-decision' AS model, ROUND(AVG(IFF(predicted = true_fm_cd,1,0)),3) AS accuracy FROM COMPARE_DECISION
UNION ALL
SELECT 'claude-sonnet-4-5', ROUND(AVG(IFF(predicted = true_fm_cd,1,0)),3) FROM COMPARE_LLM;

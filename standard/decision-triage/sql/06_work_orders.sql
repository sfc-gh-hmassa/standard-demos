-- 06_work_orders.sql  -- Act 2: maintenance work-order routing (the docs' "agent/tool routing" pattern).
-- One choice question picks the crew; one noul question decides whether to page on-call now.
USE ROLE DEMO_DECISION_MFG_ROLE;
USE WAREHOUSE ACME_DECISION_WH;
USE SCHEMA ACME_DECISION_DEMO.TRIAGE;

CREATE OR REPLACE TABLE WORK_ORDERS AS
SELECT 'WO-' || LPAD(SEQ4() + 1, 6, '0') AS wo_id,
       DECODE(UNIFORM(1, 5, RANDOM(31)), 1,'Line 1 press',2,'Line 2 CNC',3,'Line 3 press',4,'Paint booth','Compressor house') AS asset,
       DECODE(UNIFORM(1, 8, RANDOM(37)),
         1,'Hydraulic oil puddle under the press, pressure dropping slowly',
         2,'Spindle vibration alarm on CNC, parts out of tolerance',
         3,'Light curtain not tripping when hand passes through',
         4,'Booth exhaust fan noisy, still running',
         5,'Compressor tripped on high temp, plant air low',
         6,'HMI screen flickering, operators can still run',
         7,'Guard door interlock bypassed with zip tie found on walkdown',
         'Grease points overdue on conveyor bearings') AS wo_text
FROM TABLE(GENERATOR(ROWCOUNT => 20000));

-- Materialize the 1,000-row sample first (SAMPLE in the same query as snowflake-decision fails; see 03_triage.sql)
CREATE OR REPLACE TABLE WORK_ORDERS_SAMPLE AS SELECT * FROM WORK_ORDERS ORDER BY HASH(wo_id, 5) LIMIT 1000;

CREATE OR REPLACE TABLE WORK_ORDERS_ROUTED AS
SELECT w.*,
  PARSE_JSON(AI_COMPLETE(model => 'snowflake-decision', prompt => TO_JSON(OBJECT_CONSTRUCT(
    'state', w.asset || ': ' || w.wo_text,
    'questions', OBJECT_CONSTRUCT(
      'crew', OBJECT_CONSTRUCT('type','choice','instructions','Which maintenance crew should take this work order?',
        'criteria', OBJECT_CONSTRUCT(
          'hydraulics','hydraulic leaks, pressure, hoses, cylinders',
          'mechanical','bearings, spindles, vibration, lubrication, fans',
          'controls_electrical','HMI, sensors, PLC, wiring',
          'ehs_safety','guarding, interlocks, light curtains, any operator safety risk',
          'utilities','plant air, compressors, cooling water')),
      'page_now', OBJECT_CONSTRUCT('type','noul',
        'instructions','This needs an on-call technician within the hour (safety risk or line down).')))))) AS decision
FROM WORK_ORDERS_SAMPLE w;

CREATE OR REPLACE VIEW WORK_ORDER_QUEUE AS
SELECT wo_id, asset, wo_text,
       decision:answers:crew:choice::STRING     AS crew,
       decision:answers:crew:confidence::FLOAT  AS crew_conf,
       decision:answers:page_now:noul::FLOAT    AS p_page_now,
       IFF(decision:answers:page_now:noul::FLOAT >= 0.70, 'PAGE_ON_CALL',
           IFF(decision:answers:crew:confidence::FLOAT < 0.80, 'PLANNER_REVIEW', 'CREW_BACKLOG')) AS action
FROM WORK_ORDERS_ROUTED;

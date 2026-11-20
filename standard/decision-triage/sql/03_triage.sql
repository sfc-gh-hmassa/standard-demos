-- 03_triage.sql  -- the live demo step: one snowflake-decision call per claim, four questions.
-- Output keys (verified 2026-11-20):
--   choice : :answers:<q>:choice, :confidence, :probabilities{<option>}
--   score  : :answers:<q>:score (0..n-1, fractional), :confidence, :probabilities{"0".."n-1"}, :legend
--   noul   : :answers:<q>:noul  (probability the statement is true; no confidence field)
-- AI_COMPLETE returns a JSON *string* -> PARSE_JSON. A malformed prompt returns NULL, not an error.
USE ROLE DEMO_DECISION_MFG_ROLE;
USE WAREHOUSE ACME_DECISION_WH;
USE SCHEMA ACME_DECISION_DEMO.TRIAGE;

-- Live demo size is 5,000 rows (change the LIMIT below; use the full table for the pre-staged run).
-- Materialize the sample FIRST: TABLESAMPLE in the same query as a snowflake-decision call fails with
-- "SQL execution internal error ... 300010:558931247" even for 1 row (verified 2026-11-20). HASH order is
-- deterministic, so the same 5,000 claims come back on every run.
CREATE OR REPLACE TABLE CLAIMS_SAMPLE AS
SELECT * FROM CLAIMS ORDER BY HASH(claim_id, 3) LIMIT 5000;

CREATE OR REPLACE TABLE CLAIMS_TRIAGED AS
SELECT
  c.*,
  PARSE_JSON(AI_COMPLETE(
    model  => 'snowflake-decision',
    prompt => TO_JSON(OBJECT_CONSTRUCT(
      'state', c.claim_text,
      'questions', OBJECT_CONSTRUCT(
        'defect_type', OBJECT_CONSTRUCT(
          'type', 'choice',
          'instructions', 'Classify the primary failure mode described in this warranty claim or nonconformance report.',
          'criteria', OBJECT_CONSTRUCT(
            'hose_rupture',  'hydraulic or discharge hose burst, rupture or fitting blow-off',
            'relief_valve',  'pressure relief or safety valve failed to open or close',
            'bearing',       'bearing overheating, noise, vibration or seizure',
            'seal_leak',     'oil or fluid leak at a seal or gasket',
            'cooling_fan',   'cooling fan or thermal derate problem',
            'harness_chafe', 'wiring harness damage or intermittent electrical/sensor fault',
            'estop_fault',   'emergency stop or safety interlock did not work',
            'fuel_injector', 'fuel injection, misfire or combustion problem',
            'cosmetic',      'paint, finish or appearance only; no functional impact',
            'install_error', 'problem caused by incorrect installation, not the product')),
        'severity', OBJECT_CONSTRUCT(
          'type', 'score',
          'instructions', 'Rate the severity of the reported issue for the customer.',
          'criteria', ARRAY_CONSTRUCT('Cosmetic', 'Minor function loss', 'Major function loss / unit down', 'Safety critical')),
        'is_safety', OBJECT_CONSTRUCT(
          'type', 'noul',
          'instructions', 'The issue described could injure an operator or bystander.'),
        'supplier_at_fault', OBJECT_CONSTRUCT(
          'type', 'noul',
          'instructions', 'The root cause is a defective purchased component rather than installation, misuse or normal wear.'))
    ))
  )) AS decision
FROM CLAIMS_SAMPLE c;

-- Flatten to columns the routing logic and dashboard use
CREATE OR REPLACE VIEW CLAIMS_DECIDED AS
SELECT
  claim_id, source, reported_on, model, part_no, supplier_id, lot_no, claim_text, true_fm_cd,
  decision:answers:defect_type:choice::STRING            AS defect_type,
  decision:answers:defect_type:confidence::FLOAT         AS defect_conf,
  decision:answers:severity:score::FLOAT                 AS severity_score,     -- 0..3
  decision:answers:severity:confidence::FLOAT            AS severity_conf,
  decision:answers:is_safety:noul::FLOAT                 AS p_safety,
  decision:answers:supplier_at_fault:noul::FLOAT         AS p_supplier_fault,
  decision IS NULL                                       AS call_failed
FROM CLAIMS_TRIAGED;

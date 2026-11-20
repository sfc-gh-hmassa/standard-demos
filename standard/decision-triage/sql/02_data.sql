-- 02_data.sql  -- synthetic ACME warranty claims / NCRs and maintenance work orders.
-- Deterministic (seeded RANDOM) so the planted Brightline L-5150 story is reproducible.
USE ROLE DEMO_DECISION_MFG_ROLE;
USE WAREHOUSE ACME_DECISION_WH;
USE SCHEMA ACME_DECISION_DEMO.TRIAGE;

-- Reference: failure modes with narrative fragments (same world as standard/semantic-layer)
CREATE OR REPLACE TABLE FAILURE_MODES AS
SELECT * FROM VALUES
 (1,'hose_rupture',     'HS-5150','SUP_BRIGHTLINE','discharge hose burst under normal operating pressure',     'oil sprayed across the walkway near the operator station'),
 (2,'relief_valve',     'RV-2210','SUP_TORQUE',    'pressure relief valve stuck closed during overpressure',   'tank pressure exceeded the rated limit before manual shutdown'),
 (3,'bearing',          'BR-0450','SUP_ORBIT',     'main bearing running hot with grinding noise',             'vibration alarm tripped twice on the shift'),
 (4,'seal_leak',        'GS-8812','SUP_SEALCO',    'gearbox seal weeping oil at the output shaft',             'drip tray had to be emptied every few hours'),
 (5,'cooling_fan',      'FN-6610','SUP_FROST',     'cooling fan stopped intermittently',                       'unit derated on high temperature in the afternoon'),
 (6,'harness_chafe',    'CH-5501','SUP_VOLTA',     'control harness insulation chafed against the frame',      'intermittent sensor faults on the HMI'),
 (7,'estop_fault',      'ES-3307','SUP_TORQUE',    'emergency stop button did not cut power on first press',   'operator had to use the main disconnect'),
 (8,'fuel_injector',    'FI-9921','SUP_VOLTA',     'fuel injector misfire under load',                         'rough running and black smoke at start-up'),
 (9,'cosmetic',         'PNT-001','SUP_INTERNAL',  'paint blistering on the enclosure door',                   'customer asked for a touch-up kit'),
 (10,'install_error',   'NA',     'SUP_INTERNAL',  'unit installed without the supplied isolation mounts',     'dealer noted the mounts still in the crate')
 AS t(fm_id, fm_cd, part_no, supplier_id, symptom, consequence);

CREATE OR REPLACE TABLE CLAIMS AS
WITH g AS (
  SELECT SEQ4() AS n,
         UNIFORM(1, 100, RANDOM(42)) AS r_fm,
         UNIFORM(1, 100, RANDOM(7))  AS r_lot,
         UNIFORM(1, 6,   RANDOM(11)) AS r_model,
         UNIFORM(1, 5,   RANDOM(13)) AS r_src,
         UNIFORM(1, 4,   RANDOM(17)) AS r_tpl,
         UNIFORM(0, 700, RANDOM(19)) AS r_day
  FROM TABLE(GENERATOR(ROWCOUNT => 100000))
), m AS (
  SELECT g.*,
    CASE WHEN r_fm <= 14 THEN 1 WHEN r_fm <= 20 THEN 2 WHEN r_fm <= 32 THEN 3 WHEN r_fm <= 45 THEN 4
         WHEN r_fm <= 57 THEN 5 WHEN r_fm <= 69 THEN 6 WHEN r_fm <= 74 THEN 7 WHEN r_fm <= 84 THEN 8
         WHEN r_fm <= 94 THEN 9 ELSE 10 END AS fm_id,
    DECODE(r_model, 1,'C-700',2,'C-400',3,'G-900',4,'G-250',5,'P-300','P-120') AS model
  FROM g
)
SELECT
  'CLM-' || LPAD(n + 1, 7, '0')                                           AS claim_id,
  DECODE(r_src, 1,'WARRANTY', 2,'WARRANTY', 3,'DEALER', 4,'NCR', 5,'FIELD')  AS source,
  DATEADD(day, r_day, '2025-01-01')::DATE                                 AS reported_on,
  model,
  f.part_no,
  f.supplier_id,
  -- Planted story: 70% of hose ruptures come from lot L-5150
  IFF(f.fm_id = 1 AND r_lot <= 70, 'L-5150',
      'L-' || LPAD(UNIFORM(1000, 9999, RANDOM(23)), 4, '0'))              AS lot_no,
  f.fm_cd                                                                 AS true_fm_cd,   -- label, hidden from the model
  DECODE(r_tpl,
    1, 'Customer reports ' || f.symptom || ' on ' || model || '; ' || f.consequence || '.',
    2, 'Tech note: ' || UPPER(LEFT(f.symptom,1)) || SUBSTR(f.symptom,2) || '. ' || f.consequence || '. Part ' || f.part_no || ' replaced.',
    3, 'Dealer claim - unit down. ' || f.consequence || ', inspection found ' || f.symptom || '.',
       'NCR at receiving/field: ' || f.symptom || '. Impact: ' || f.consequence || '. Lot under review.')
                                                                          AS claim_text
FROM m JOIN FAILURE_MODES f USING (fm_id);

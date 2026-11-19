-- Supplier Quality synthetic data, governed views and semantic views (run as CAT_CQ_DEMO_ROLE).
-- Adds new tables only; no existing table changes, so the 20 original ground truths are unaffected.
USE WAREHOUSE CAT_CQ_WH;

-- Supplier master and recovery terms
CREATE OR REPLACE TABLE CAT_CQ_DEMO.ATOMIC.DIM_SUPPLIER (SUPPLIER_ID STRING, SUPPLIER_NAME STRING, SUPPLIER_REGION STRING, COMMODITY STRING)
COMMENT = 'Supplier master: one row per component supplier';
INSERT INTO CAT_CQ_DEMO.ATOMIC.DIM_SUPPLIER VALUES
 ('SUP_PARKLINE','Parkline Fluid Systems','NA','Hydraulics & steering'),
 ('SUP_MERIT','Merit Braking','EAME','Brakes'),
 ('SUP_GARRET','Garret Turbo','NA','Turbochargers'),
 ('SUP_SKFIN','SKF Industrial Seals','EAME','Seals'),
 ('SUP_HORTEN','Horten Cooling','APAC','Cooling'),
 ('SUP_DELFI','Delfi Electronics','EAME','Fuel & electrical');

CREATE OR REPLACE TABLE CAT_CQ_DEMO.ATOMIC.REF_SUPPLIER_RECOVERY_TERMS (SUPPLIER_ID STRING, RECOVERY_PCT NUMBER(4,2), SUPPLIER_WARRANTY_MONTHS NUMBER)
COMMENT = 'Contracted supplier recovery: share of CAT warranty cost the supplier reimburses for failures within the supplier warranty window (months from machine build)';
INSERT INTO CAT_CQ_DEMO.ATOMIC.REF_SUPPLIER_RECOVERY_TERMS VALUES
 ('SUP_PARKLINE',0.60,12),('SUP_MERIT',0.50,24),('SUP_GARRET',0.70,18),('SUP_SKFIN',0.40,24),('SUP_HORTEN',0.50,18),('SUP_DELFI',0.50,24);

-- Which supplier lot is installed on each machine, per part (lot = part x build facility x build quarter)
CREATE OR REPLACE TABLE CAT_CQ_DEMO.RAW.RAW_MACHINE_COMPONENT_INSTALL
COMMENT = 'As-built component installs: one row per machine and part, with the supplier lot installed at the factory'
AS
WITH parts AS (SELECT DISTINCT PART_NO, PART_DESC, SYSTEM_GROUP_CD, SUPPLIER_ID FROM CAT_CQ_DEMO.ATOMIC.DIM_COMPONENT),
lotkeys AS (
  SELECT p.PART_NO, m.BUILD_FACILITY_CD, DATE_TRUNC('quarter', m.BUILD_DT) BQ,
         DENSE_RANK() OVER (ORDER BY p.PART_NO, m.BUILD_FACILITY_CD, DATE_TRUNC('quarter', m.BUILD_DT)) rk
  FROM parts p CROSS JOIN (SELECT DISTINCT BUILD_FACILITY_CD, BUILD_DT FROM CAT_CQ_DEMO.ATOMIC.DIM_MACHINE) m
  GROUP BY 1,2,3)
SELECT m.PRIME_PRODUCT_SN, p.PART_NO, p.PART_DESC, p.SYSTEM_GROUP_CD, p.SUPPLIER_ID,
       CASE WHEN p.PART_NO='4T-2417' AND m.BUILD_FACILITY_CD='FAC_DCE' AND DATE_TRUNC('quarter',m.BUILD_DT)='2024-04-01' THEN 'L-2417'
            ELSE LEFT(p.SYSTEM_GROUP_CD,1)||'-'||TO_CHAR(3000+k.rk) END AS SUPPLIER_LOT_NO,
       m.BUILD_DT AS INSTALL_DT
FROM CAT_CQ_DEMO.ATOMIC.DIM_MACHINE m
CROSS JOIN parts p
JOIN lotkeys k ON k.PART_NO=p.PART_NO AND k.BUILD_FACILITY_CD=m.BUILD_FACILITY_CD AND k.BQ=DATE_TRUNC('quarter',m.BUILD_DT);

-- Lot receipts and incoming inspection (the supplier team's view of quality)
CREATE OR REPLACE TABLE CAT_CQ_DEMO.RAW.RAW_SUPPLIER_LOT_RECEIPT
COMMENT = 'Supplier lot receipts at the build facility'
AS SELECT SUPPLIER_LOT_NO, ANY_VALUE(SUPPLIER_ID) SUPPLIER_ID, ANY_VALUE(PART_NO) PART_NO,
          CEIL(COUNT(*)*1.08) QTY_RECEIVED, DATEADD(day,-10,MIN(INSTALL_DT)) RECEIPT_DT
   FROM CAT_CQ_DEMO.RAW.RAW_MACHINE_COMPONENT_INSTALL GROUP BY 1;

CREATE OR REPLACE TABLE CAT_CQ_DEMO.RAW.RAW_INCOMING_INSPECTION
COMMENT = 'Incoming inspection sample per lot: units inspected and rejected at receiving'
AS SELECT SUPPLIER_LOT_NO, SUPPLIER_ID, PART_NO, 200 AS QTY_INSPECTED,
          IFF(SUPPLIER_LOT_NO='L-2417', 0, MOD(ABS(HASH(SUPPLIER_LOT_NO)),4)) AS QTY_REJECTED,
          DATEADD(day,2,RECEIPT_DT) AS INSPECTION_DT
   FROM CAT_CQ_DEMO.RAW.RAW_SUPPLIER_LOT_RECEIPT;

-- Supplier corrective action requests
CREATE OR REPLACE TABLE CAT_CQ_DEMO.RAW.RAW_SCAR (SCAR_ID STRING, SUPPLIER_ID STRING, PART_NO STRING, SUPPLIER_LOT_NO STRING, OPENED_DT DATE, STATUS STRING, ROOT_CAUSE STRING)
COMMENT = 'Supplier Corrective Action Requests (SCAR)';
INSERT INTO CAT_CQ_DEMO.RAW.RAW_SCAR VALUES
 ('SCAR-1042','SUP_PARKLINE','4T-2417','L-2417','2025-09-15','OPEN','Crimp ferrule undersize on hose assembly; under investigation'),
 ('SCAR-0987','SUP_MERIT','9B-1102',NULL,'2024-11-02','CLOSED','Actuator seal material change; corrected'),
 ('SCAR-1011','SUP_DELFI','2E-5530',NULL,'2025-03-20','CLOSED','Connector plating thickness; corrected'),
 ('SCAR-1030','SUP_GARRET','7N-0450',NULL,'2025-06-11','CLOSED','Bearing cage tolerance; corrected');

-- Governed: field quality per supplier lot (events attributed to the lot installed in the failed system)
CREATE OR REPLACE VIEW CAT_CQ_DEMO.ATOMIC.V_SUPPLIER_LOT_QUALITY
COMMENT = 'Governed supplier lot quality: governed quality events attributed to the supplier lot installed in the failed system group, with field failure rate per 1K installed machines, CAT warranty cost, and contracted supplier recovery (failures within the supplier warranty window x recovery pct). Incoming inspection PPM shown for comparison only.'
AS
WITH inst AS (SELECT * FROM CAT_CQ_DEMO.RAW.RAW_MACHINE_COMPONENT_INSTALL),
ev AS (
  SELECT i.SUPPLIER_LOT_NO, e.PRIME_PRODUCT_SN, e.WARRANTY_COST_TO_CAT_USD,
         IFF(e.EVENT_DATE <= DATEADD(month, t.SUPPLIER_WARRANTY_MONTHS, i.INSTALL_DT), e.WARRANTY_COST_TO_CAT_USD, 0) AS COST_IN_WINDOW
  FROM CAT_CQ_DEMO.ATOMIC.V_QUALITY_EVENT_ENRICHED e
  JOIN inst i ON i.PRIME_PRODUCT_SN=e.PRIME_PRODUCT_SN AND i.SYSTEM_GROUP_CD=e.SYSTEM_GROUP_CD
  JOIN CAT_CQ_DEMO.ATOMIC.REF_SUPPLIER_RECOVERY_TERMS t ON t.SUPPLIER_ID=i.SUPPLIER_ID),
lot AS (
  SELECT SUPPLIER_LOT_NO, ANY_VALUE(SUPPLIER_ID) SUPPLIER_ID, ANY_VALUE(PART_NO) PART_NO, ANY_VALUE(PART_DESC) PART_DESC,
         ANY_VALUE(SYSTEM_GROUP_CD) SYSTEM_GROUP_CD, COUNT(DISTINCT PRIME_PRODUCT_SN) MACHINES_INSTALLED, MIN(INSTALL_DT) FIRST_INSTALL_DT
  FROM inst GROUP BY 1)
SELECT l.SUPPLIER_LOT_NO, l.SUPPLIER_ID, s.SUPPLIER_NAME, l.PART_NO, l.PART_DESC, l.SYSTEM_GROUP_CD, l.FIRST_INSTALL_DT,
       l.MACHINES_INSTALLED,
       COUNT(ev.PRIME_PRODUCT_SN) AS FIELD_QUALITY_EVENTS,
       COUNT(DISTINCT ev.PRIME_PRODUCT_SN) AS MACHINES_FAILED,
       ROUND(1000*COUNT(ev.PRIME_PRODUCT_SN)/l.MACHINES_INSTALLED,1) AS FIELD_FAILURE_RATE_PER_1K,
       COALESCE(SUM(ev.WARRANTY_COST_TO_CAT_USD),0) AS WARRANTY_COST_TO_CAT_USD,
       ROUND(COALESCE(SUM(ev.COST_IN_WINDOW),0)*t.RECOVERY_PCT,2) AS SUPPLIER_RECOVERY_USD,
       ROUND(1e6*ii.QTY_REJECTED/ii.QTY_INSPECTED,0) AS INCOMING_PPM,
       sc.SCAR_ID, sc.STATUS AS SCAR_STATUS
FROM lot l
JOIN CAT_CQ_DEMO.ATOMIC.DIM_SUPPLIER s ON s.SUPPLIER_ID=l.SUPPLIER_ID
JOIN CAT_CQ_DEMO.ATOMIC.REF_SUPPLIER_RECOVERY_TERMS t ON t.SUPPLIER_ID=l.SUPPLIER_ID
LEFT JOIN ev ON ev.SUPPLIER_LOT_NO=l.SUPPLIER_LOT_NO
LEFT JOIN CAT_CQ_DEMO.RAW.RAW_INCOMING_INSPECTION ii ON ii.SUPPLIER_LOT_NO=l.SUPPLIER_LOT_NO
LEFT JOIN CAT_CQ_DEMO.RAW.RAW_SCAR sc ON sc.SUPPLIER_LOT_NO=l.SUPPLIER_LOT_NO
GROUP BY l.SUPPLIER_LOT_NO, l.SUPPLIER_ID, s.SUPPLIER_NAME, l.PART_NO, l.PART_DESC, l.SYSTEM_GROUP_CD, l.FIRST_INSTALL_DT, l.MACHINES_INSTALLED, t.RECOVERY_PCT, ii.QTY_REJECTED, ii.QTY_INSPECTED, sc.SCAR_ID, sc.STATUS;

-- Governed: machines to contain (suspect lot installed, no failure in that system yet)
CREATE OR REPLACE VIEW CAT_CQ_DEMO.ATOMIC.V_LOT_CONTAINMENT
COMMENT = 'Lot containment list: machines with a suspect supplier lot installed (open SCAR, or field failure rate > 3x the part average) that have not yet had a quality event in that system group'
AS
WITH partavg AS (SELECT PART_NO, 1000*SUM(FIELD_QUALITY_EVENTS)/SUM(MACHINES_INSTALLED) AVG_RATE FROM CAT_CQ_DEMO.ATOMIC.V_SUPPLIER_LOT_QUALITY GROUP BY 1),
suspect AS (SELECT q.SUPPLIER_LOT_NO, q.PART_NO FROM CAT_CQ_DEMO.ATOMIC.V_SUPPLIER_LOT_QUALITY q JOIN partavg a USING (PART_NO)
            WHERE q.SCAR_STATUS='OPEN' OR q.FIELD_FAILURE_RATE_PER_1K > 3*a.AVG_RATE)
SELECT i.PRIME_PRODUCT_SN, m.MODEL, m.CUST_ID, m.DEALER_CD, i.SUPPLIER_LOT_NO, i.PART_NO, i.SYSTEM_GROUP_CD
FROM CAT_CQ_DEMO.RAW.RAW_MACHINE_COMPONENT_INSTALL i
JOIN suspect s ON s.SUPPLIER_LOT_NO=i.SUPPLIER_LOT_NO
JOIN CAT_CQ_DEMO.ATOMIC.DIM_MACHINE m ON m.PRIME_PRODUCT_SN=i.PRIME_PRODUCT_SN
WHERE NOT EXISTS (SELECT 1 FROM CAT_CQ_DEMO.ATOMIC.V_QUALITY_EVENT_ENRICHED e
                  WHERE e.PRIME_PRODUCT_SN=i.PRIME_PRODUCT_SN AND e.SYSTEM_GROUP_CD=i.SYSTEM_GROUP_CD);

-- Team semantic view (supplier quality team): incoming inspection only — drifts from field reality
CREATE OR REPLACE SEMANTIC VIEW CAT_CQ_DEMO.SEMANTIC.SUPPLIER_SV
  TABLES (
    insp AS CAT_CQ_DEMO.RAW.RAW_INCOMING_INSPECTION PRIMARY KEY (SUPPLIER_LOT_NO) COMMENT = 'Incoming inspection by lot',
    sup AS CAT_CQ_DEMO.ATOMIC.DIM_SUPPLIER PRIMARY KEY (SUPPLIER_ID) COMMENT = 'Suppliers',
    scar AS CAT_CQ_DEMO.RAW.RAW_SCAR PRIMARY KEY (SCAR_ID) COMMENT = 'Supplier corrective actions'
  )
  RELATIONSHIPS (
    insp_sup AS insp (SUPPLIER_ID) REFERENCES sup,
    scar_sup AS scar (SUPPLIER_ID) REFERENCES sup
  )
  DIMENSIONS (
    insp.supplier_lot_no AS insp.SUPPLIER_LOT_NO COMMENT = 'Supplier lot number',
    insp.part_no AS insp.PART_NO COMMENT = 'Part number',
    sup.supplier_name AS sup.SUPPLIER_NAME COMMENT = 'Supplier name',
    sup.supplier_id AS sup.SUPPLIER_ID COMMENT = 'Supplier ID',
    sup.commodity AS sup.COMMODITY COMMENT = 'Commodity',
    scar.scar_status AS scar.STATUS COMMENT = 'SCAR status'
  )
  METRICS (
    insp.units_inspected AS SUM(insp.QTY_INSPECTED),
    insp.units_rejected AS SUM(insp.QTY_REJECTED),
    insp.supplier_ppm AS 1000000 * insp.units_rejected / NULLIF(insp.units_inspected,0) COMMENT = 'Supplier PPM: rejected parts per million inspected',
    scar.scar_count AS COUNT(scar.SCAR_ID)
  )
  COMMENT = 'Supplier Quality team view: incoming inspection PPM and SCARs by supplier and lot';

-- Governed semantic view for supplier quality
CREATE OR REPLACE SEMANTIC VIEW CAT_CQ_DEMO.SEMANTIC.SUPPLIER_GOVERNED_SV
  TABLES (
    lots AS CAT_CQ_DEMO.ATOMIC.V_SUPPLIER_LOT_QUALITY PRIMARY KEY (SUPPLIER_LOT_NO) COMMENT = 'Governed supplier lot field quality',
    cont AS CAT_CQ_DEMO.ATOMIC.V_LOT_CONTAINMENT PRIMARY KEY (PRIME_PRODUCT_SN, PART_NO) COMMENT = 'Machines to contain'
  )
  DIMENSIONS (
    lots.supplier_lot_no AS lots.SUPPLIER_LOT_NO, lots.supplier_name AS lots.SUPPLIER_NAME, lots.supplier_id AS lots.SUPPLIER_ID,
    lots.part_no AS lots.PART_NO, lots.part_desc AS lots.PART_DESC, lots.system_group AS lots.SYSTEM_GROUP_CD, lots.scar_status AS lots.SCAR_STATUS,
    cont.containment_lot AS cont.SUPPLIER_LOT_NO, cont.model AS cont.MODEL
  )
  METRICS (
    lots.machines_installed AS SUM(lots.MACHINES_INSTALLED),
    lots.field_quality_events AS SUM(lots.FIELD_QUALITY_EVENTS),
    lots.field_failure_rate_per_1k AS 1000 * lots.field_quality_events / NULLIF(lots.machines_installed,0) COMMENT = 'Governed supplier quality: field failures per 1K installed machines',
    lots.warranty_cost_to_cat AS SUM(lots.WARRANTY_COST_TO_CAT_USD),
    lots.supplier_recovery AS SUM(lots.SUPPLIER_RECOVERY_USD) COMMENT = 'Contracted recovery from the supplier',
    lots.incoming_ppm AS AVG(lots.INCOMING_PPM) COMMENT = 'Incoming inspection PPM (reference only)',
    cont.machines_to_contain AS COUNT(DISTINCT cont.PRIME_PRODUCT_SN)
  )
  COMMENT = 'Governed supplier quality: field failure rate by supplier lot, supplier recovery, and lot containment';

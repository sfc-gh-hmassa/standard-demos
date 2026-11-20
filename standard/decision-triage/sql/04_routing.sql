-- 04_routing.sql  -- confidence-based routing: the centrepiece of the demo.
-- Thresholds are per question type (see demo.yaml routing:). Score confidence is naturally low
-- when probability splits across adjacent levels, so severity routes on the score itself.
USE ROLE DEMO_DECISION_MFG_ROLE;
USE SCHEMA ACME_DECISION_DEMO.TRIAGE;

CREATE OR REPLACE VIEW CLAIMS_ROUTED AS
SELECT d.*,
  CASE
    WHEN call_failed                                   THEN 'HUMAN_REVIEW'      -- never drop a claim
    WHEN p_safety >= 0.70 OR severity_score >= 2.5     THEN 'SAFETY_QUEUE'      -- safety first, regardless of confidence
    WHEN defect_conf < 0.80                            THEN 'HUMAN_REVIEW'      -- model unsure what it is
    WHEN defect_type IN ('cosmetic')                   THEN 'AUTO_APPROVE_GOODWILL'
    WHEN defect_type = 'install_error'                 THEN 'DEALER_CHARGEBACK'
    WHEN p_supplier_fault >= 0.70                      THEN 'SUPPLIER_RECOVERY'
    ELSE                                                    'QUALITY_ENGINEERING'
  END AS route
FROM CLAIMS_DECIDED d;

-- Queue summary (slide / dashboard tile)
CREATE OR REPLACE VIEW ROUTE_SUMMARY AS
SELECT route, COUNT(*) AS claims, ROUND(100 * RATIO_TO_REPORT(COUNT(*)) OVER (), 1) AS pct
FROM CLAIMS_ROUTED GROUP BY route;

-- Hero story: safety-flagged hose ruptures concentrate on Brightline lot L-5150
CREATE OR REPLACE VIEW LOT_WATCHLIST AS
SELECT supplier_id, part_no, lot_no,
       COUNT(*)                                        AS claims,
       COUNT_IF(route = 'SAFETY_QUEUE')                AS safety_claims,
       ROUND(AVG(p_supplier_fault), 2)                 AS avg_p_supplier_fault
FROM CLAIMS_ROUTED
WHERE defect_type = 'hose_rupture'
GROUP BY ALL
HAVING COUNT(*) >= 10
ORDER BY safety_claims DESC;

-- Accuracy vs hidden label (for the eval and the "how good is it" slide)
CREATE OR REPLACE VIEW ACCURACY AS
SELECT
  ROUND(AVG(IFF(defect_type = true_fm_cd, 1, 0)), 3)                               AS acc_all,
  ROUND(AVG(IFF(defect_conf >= 0.80, IFF(defect_type = true_fm_cd, 1, 0), NULL)), 3) AS acc_auto_routed,
  ROUND(AVG(IFF(defect_conf >= 0.80, 1, 0)), 3)                                    AS share_auto_routed
FROM CLAIMS_DECIDED WHERE NOT call_failed;

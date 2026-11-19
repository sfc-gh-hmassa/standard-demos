USE ROLE CAT_CQ_DEMO_ROLE;
USE SECONDARY ROLES NONE;
USE WAREHOUSE CAT_CQ_WH;

-- Governed, enriched quality events (rules from the CAT Customer Quality ontology applied)
CREATE OR REPLACE VIEW CAT_CQ_DEMO.ATOMIC.V_QUALITY_EVENT_ENRICHED
COMMENT = 'Governed quality events enriched with machine, customer, failure mode and uptime value. Dedup, identity, warranty population rules applied.'
AS
SELECT g.PRIME_PRODUCT_SN, g.FAILURE_MODE_CD, fm.FAILURE_MODE_NAME, q.SYSTEM_GROUP_CD, q.SAFETY_IMPLICATED,
       g.EVENT_DATE, g.WARRANTY_COST_TO_CAT_USD, COALESCE(g.DOWNTIME_HOURS,0) DOWNTIME_HOURS,
       COALESCE(g.DOWNTIME_HOURS,0) * u.USD_PER_HOUR AS VALUE_TO_CUSTOMER_USD,
       g.SIF_POTENTIAL_FLAG, g.REPEAT_REPAIR_FLAG,
       m.MODEL, m.PRODUCT_FAMILY, m.BUILD_FACILITY_CD, DATE_TRUNC(quarter, m.BUILD_DT)::DATE BUILD_QUARTER,
       m.CUST_ID, c.END_MARKET_CD, c.ACCOUNT_ARCHETYPE,
       IFF(h.CPI_NUMBER IS NOT NULL, TRUE, FALSE) CPI_COVERED
FROM CAT_CQ_DEMO.ATOMIC.V_QUALITY_EVENT_GOVERNED g
JOIN CAT_CQ_DEMO.ATOMIC.DIM_MACHINE m ON m.PRIME_PRODUCT_SN = g.PRIME_PRODUCT_SN
JOIN CAT_CQ_DEMO.ATOMIC.DIM_CUSTOMER c ON c.CUST_ID = m.CUST_ID
JOIN CAT_CQ_DEMO.ATOMIC.REF_VALUE_OF_UPTIME u ON u.END_MARKET_CD = c.END_MARKET_CD
JOIN CAT_CQ_DEMO.ATOMIC.DIM_FAILURE_MODE fm ON fm.FAILURE_MODE_CD = g.FAILURE_MODE_CD
JOIN CAT_CQ_DEMO.ATOMIC.MAP_QUALITY_DIMENSION q ON q.FAILURE_MODE_CD = g.FAILURE_MODE_CD
LEFT JOIN CAT_CQ_DEMO.ATOMIC.REF_CPI_HOLDOUT h ON h.MODEL = m.MODEL AND h.FAILURE_MODE_CD = g.FAILURE_MODE_CD;

-- Fleet in the field, by cohort (denominator for failure rate)
CREATE OR REPLACE VIEW CAT_CQ_DEMO.ATOMIC.V_FLEET_COHORT
COMMENT = 'Machines in the field by model and build cohort (facility + build quarter).'
AS
SELECT MODEL, BUILD_FACILITY_CD, DATE_TRUNC(quarter, BUILD_DT)::DATE BUILD_QUARTER, COUNT(*) MACHINES_IN_FIELD
FROM CAT_CQ_DEMO.ATOMIC.DIM_MACHINE GROUP BY 1,2,3;

-- Failure rate per 1K by model x failure mode x cohort
CREATE OR REPLACE VIEW CAT_CQ_DEMO.ATOMIC.V_COHORT_FAILURE_RATE
COMMENT = 'Governed failure rate per 1,000 machines in the field, by model, failure mode and build cohort.'
AS
SELECT f.MODEL, f.BUILD_FACILITY_CD, f.BUILD_QUARTER, fm.FAILURE_MODE_CD, fm.FAILURE_MODE_NAME,
       f.MACHINES_IN_FIELD, COUNT(e.PRIME_PRODUCT_SN) QUALITY_EVENTS
FROM CAT_CQ_DEMO.ATOMIC.V_FLEET_COHORT f
CROSS JOIN CAT_CQ_DEMO.ATOMIC.DIM_FAILURE_MODE fm
LEFT JOIN CAT_CQ_DEMO.ATOMIC.V_QUALITY_EVENT_ENRICHED e
  ON e.MODEL = f.MODEL AND e.BUILD_FACILITY_CD = f.BUILD_FACILITY_CD AND e.BUILD_QUARTER = f.BUILD_QUARTER AND e.FAILURE_MODE_CD = fm.FAILURE_MODE_CD
GROUP BY 1,2,3,4,5,6;

CREATE OR REPLACE SEMANTIC VIEW CAT_CQ_DEMO.SEMANTIC.CQ_GOVERNED_SV
  TABLES (
    events AS CAT_CQ_DEMO.ATOMIC.V_QUALITY_EVENT_ENRICHED COMMENT = 'Governed quality events: one per machine + failure mode + 60-day window',
    cohorts AS CAT_CQ_DEMO.ATOMIC.V_COHORT_FAILURE_RATE COMMENT = 'Failure rate inputs by model, failure mode and build cohort'
  )
  DIMENSIONS (
    events.model AS MODEL,
    events.product_family AS PRODUCT_FAMILY,
    events.failure_mode_code AS FAILURE_MODE_CD,
    events.failure_mode AS FAILURE_MODE_NAME,
    events.system_group AS SYSTEM_GROUP_CD,
    events.safety_implicated AS SAFETY_IMPLICATED COMMENT = 'TRUE for safety-gated failure modes (brakes, steering)',
    events.sif_potential AS SIF_POTENTIAL_FLAG,
    events.build_facility AS BUILD_FACILITY_CD,
    events.build_quarter AS BUILD_QUARTER,
    events.end_market AS END_MARKET_CD,
    events.account_archetype AS ACCOUNT_ARCHETYPE,
    events.cpi_covered AS CPI_COVERED COMMENT = 'TRUE when a CPI / field campaign already covers this model + failure mode',
    events.event_date AS EVENT_DATE,
    cohorts.cohort_model AS MODEL,
    cohorts.cohort_facility AS BUILD_FACILITY_CD,
    cohorts.cohort_build_quarter AS BUILD_QUARTER,
    cohorts.cohort_failure_mode AS FAILURE_MODE_NAME
  )
  METRICS (
    events.quality_events AS COUNT(PRIME_PRODUCT_SN) COMMENT = 'Number of governed quality events (real failures)',
    events.machines_affected AS COUNT(DISTINCT PRIME_PRODUCT_SN) COMMENT = 'Distinct machines (Prime Product SN)',
    events.customers_affected AS COUNT(DISTINCT CUST_ID) COMMENT = 'Distinct customers (CUST_ID)',
    events.warranty_cost_to_cat AS SUM(WARRANTY_COST_TO_CAT_USD) COMMENT = 'Warranty cost paid by Caterpillar: final revision TOTAL_PAID, standard coverage only',
    events.value_to_customer AS SUM(VALUE_TO_CUSTOMER_USD) COMMENT = 'Cost to customer: downtime hours x value of uptime for the end market',
    events.total_exposure AS events.warranty_cost_to_cat + events.value_to_customer COMMENT = 'Warranty cost to CAT + value to customer',
    events.downtime_hours AS SUM(DOWNTIME_HOURS),
    events.repeat_repair_rate AS AVG(IFF(REPEAT_REPAIR_FLAG,1,0)),
    cohorts.cohort_quality_events AS SUM(QUALITY_EVENTS),
    cohorts.machines_in_field AS SUM(MACHINES_IN_FIELD) COMMENT = 'Machines in the field (sum over failure modes is not meaningful; filter to one failure mode)',
    cohorts.failure_rate_per_1k AS 1000 * cohorts.cohort_quality_events / NULLIF(cohorts.machines_in_field,0) COMMENT = 'Governed failure rate per 1,000 machines in the field; filter to one failure mode'
  )
  COMMENT = 'Governed CAT Customer Quality view, generated from the CAT Customer Quality ontology rules (dedup, identity, warranty population, value to customer).';


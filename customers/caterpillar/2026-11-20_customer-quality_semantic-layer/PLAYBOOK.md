# CAT Customer Quality — Semantics → Ontology → Sense Demo Playbook

**Target account:** `haleyconnect` (sfsenorthamerica-hmassa_aws1)
**Demo role:** `CAT_CQ_DEMO_ROLE` — when you `USE ROLE` this (with secondary roles off) you see only this demo's database, ontology domain, Cortex Sense context, and agents.
**Customer session:** Fri Nov 20, 2026 — Paul Klaus (CAT Data Architect), Will Muscatello, Rob Jusino, Scott McGarrell, Wes Williams.

---

## 0. Where this comes from (grounding)

The synthetic model mirrors CAT's own Customer Quality build in **CAT_OHIO**, observed via Snowhouse metadata only (table and column names, no data):

| CAT layer | CAT object | Demo object |
|---|---|---|
| `GENAI_GBLQUAL_DEV_DB.QR_CUSTOMER_QUALITY_RAW_SCHEMA` | `RAW_WARRANTY_CLAIM`, `RAW_SIMS_SERVICE`, `RAW_PRODUCT_LINK_FAULT`, `RAW_SAFETY_INCIDENT` | `CAT_CQ_DEMO.RAW.*` (same names) |
| `..._ATOMIC_SCHEMA` | `FACT_QUALITY_EVENT`, `DIM_MACHINE`, `DIM_CUSTOMER`, `DIM_DEALER`, `DIM_COMPONENT`, `DIM_FAILURE_MODE`, `MAP_QUALITY_DIMENSION`, `REF_ACCOUNT_ARCHETYPE` | `CAT_CQ_DEMO.ATOMIC.*` |
| `..._ML_SCHEMA` | `REF_VALUE_OF_UPTIME`, `ROOT_CAUSE_ATTRIBUTION`, `MACHINE_SAFETY_FLAG`, `VTC_ESTIMATE` | `CAT_CQ_DEMO.ATOMIC.REF_VALUE_OF_UPTIME` + rules in ontology |
| `..._STAGING_SCHEMA` | `REF_CPI_HOLDOUT`, `MAP_SIMS_3C` | `CAT_CQ_DEMO.ATOMIC.REF_CPI_HOLDOUT` |
| `GBLQUAL_PROD_DB.QR_CUSTOMER_QUALITY_SCHEMA` | `QDL_CUST_CD_TO_CUST_ID_TBL`, `QDL_EFDM_SERIAL_NUMBER_CROSS_REFERENCE`, `UNMATCHED_SERIALS` | `ATOMIC.XREF_CUST_CD`, `ATOMIC.XREF_SERIAL_NUMBER` |

Workshop language to reuse (WS8, Sep 2026): *root-cause funnel, plant / build-cohort isolation, false-positive rate, safety gate, cost-to-Caterpillar (warranty / campaign exposure), cost-to-customer (downtime / repair).*

> Check with Rishabh before showing table names that are recognisably CAT's own. The structure can stay; rename the prefix if needed.

---

## 1. Isolation design

```
ACCOUNTADMIN (setup only)
   └── grants CREATE ONTOLOGY DOMAIN, warehouse, DB ownership
CAT_CQ_DEMO_ROLE  (NOT granted to SYSADMIN or any other role → nothing inherits up or down)
   ├── owns   CAT_CQ_DEMO database (RAW, ATOMIC, SEMANTIC, DOCS, AGENTS schemas)
   ├── uses   CAT_CQ_WH (XS)
   ├── owns   ontology domain  "CAT Customer Quality"
   ├── owns   Cortex Sense context  CAT_CUSTOMER_QUALITY
   └── owns   agents  CQ_AGENT_BEFORE, CQ_AGENT_AFTER
USER HMASSA  ← granted CAT_CQ_DEMO_ROLE
```

What makes the view clean:

1. **Standalone role.** Do not grant it to `SYSADMIN` or grant other roles to it. It sees only what it owns, plus `PUBLIC`.
2. **Secondary roles off.** Snowsight and Snowflake Intelligence default to `ALL` secondary roles, which would show everything your other roles can see. Run `USE SECONDARY ROLES NONE;` in worksheets. In the Snowsight role picker, switch to the demo role and turn secondary roles off.
3. **Clean up `PUBLIC`.** Anything granted to `PUBLIC` in haleyconnect leaks into the demo view. Check it in step 9.
4. **Ontology domains are granted per role.** The demo role creates its own domain and gets no grants on other domains, so it sees only CAT Customer Quality. *Caveat: ontology access enforcement depends on account rollout. If it isn't on, other domains may still be visible. Test this in step 9.*
5. **Agents.** Snowflake Intelligence and CoWork list only agents the active role has USAGE on, so the demo shows only the two CQ agents.

---

## 2. Setup — as ACCOUNTADMIN (one time)

```sql
USE ROLE ACCOUNTADMIN;

CREATE ROLE IF NOT EXISTS CAT_CQ_DEMO_ROLE COMMENT = 'Isolated role: CAT Customer Quality ontology demo';
GRANT ROLE CAT_CQ_DEMO_ROLE TO USER HMASSA;

CREATE WAREHOUSE IF NOT EXISTS CAT_CQ_WH WAREHOUSE_SIZE = XSMALL AUTO_SUSPEND = 60 AUTO_RESUME = TRUE INITIALLY_SUSPENDED = TRUE;
GRANT USAGE, OPERATE ON WAREHOUSE CAT_CQ_WH TO ROLE CAT_CQ_DEMO_ROLE;

GRANT CREATE DATABASE ON ACCOUNT TO ROLE CAT_CQ_DEMO_ROLE;
GRANT CREATE ONTOLOGY DOMAIN ON ACCOUNT TO ROLE CAT_CQ_DEMO_ROLE;   -- needed only if enforcement is on
GRANT DATABASE ROLE SNOWFLAKE.CORTEX_USER TO ROLE CAT_CQ_DEMO_ROLE;

-- Snowflake Intelligence: agents the role can see
GRANT USAGE ON DATABASE SNOWFLAKE_INTELLIGENCE TO ROLE CAT_CQ_DEMO_ROLE;          -- if your account uses the SI db
GRANT USAGE ON SCHEMA SNOWFLAKE_INTELLIGENCE.AGENTS TO ROLE CAT_CQ_DEMO_ROLE;
```

> If `CREATE ONTOLOGY DOMAIN` errors with a syntax error, enforcement isn't on in this account, and any role can create a domain. Skip that line.

---

## 3. Database and synthetic data — as CAT_CQ_DEMO_ROLE

```sql
USE ROLE CAT_CQ_DEMO_ROLE;
USE SECONDARY ROLES NONE;
USE WAREHOUSE CAT_CQ_WH;

CREATE DATABASE IF NOT EXISTS CAT_CQ_DEMO COMMENT = 'Synthetic CAT Customer Quality demo (modeled on GENAI_GBLQUAL)';
CREATE SCHEMA IF NOT EXISTS CAT_CQ_DEMO.RAW;
CREATE SCHEMA IF NOT EXISTS CAT_CQ_DEMO.ATOMIC;
CREATE SCHEMA IF NOT EXISTS CAT_CQ_DEMO.SEMANTIC;
CREATE SCHEMA IF NOT EXISTS CAT_CQ_DEMO.DOCS;
CREATE SCHEMA IF NOT EXISTS CAT_CQ_DEMO.AGENTS;
USE SCHEMA CAT_CQ_DEMO.ATOMIC;
```

### 3.1 Reference and dimension tables

```sql
-- Models / families (real Cat model names)
CREATE OR REPLACE TABLE DIM_MODEL AS
SELECT * FROM VALUES
 (1,'797F','Mining Trucks'),(2,'793F','Mining Trucks'),(3,'994K','Large Wheel Loaders'),
 (4,'D11','Large Dozers'),(5,'336','Excavators'),(6,'950M','Medium Wheel Loaders')
 t(MODEL_KEY, MODEL, PRODUCT_FAMILY);

CREATE OR REPLACE TABLE DIM_FAILURE_MODE AS
SELECT * FROM VALUES
 ('FM01','Hydraulic hose rupture'),('FM02','Service brake fade'),('FM03','Turbo bearing failure'),
 ('FM04','Final drive seal leak'),('FM05','Cooling fan clutch failure'),('FM06','Electrical harness chafe'),
 ('FM07','Steering cylinder leak'),('FM08','Fuel injector failure')
 t(FAILURE_MODE_CD, FAILURE_MODE_NAME);

CREATE OR REPLACE TABLE DIM_SYSTEM_GROUP AS
SELECT * FROM VALUES ('HYD','Hydraulics'),('BRK','Brakes'),('ENG','Engine'),('PT','Powertrain'),
 ('COOL','Cooling'),('ELEC','Electrical'),('STR','Steering'),('FUEL','Fuel System')
 t(SYSTEM_GROUP_CD, SYSTEM_GROUP_NAME);

-- Safety gate source of truth (CAT: MAP_QUALITY_DIMENSION.SAFETY_IMPLICATED)
CREATE OR REPLACE TABLE MAP_QUALITY_DIMENSION AS
SELECT * FROM VALUES
 ('HYD','FM01','RELIABILITY',FALSE),('BRK','FM02','SAFETY',TRUE),('ENG','FM03','RELIABILITY',FALSE),
 ('PT','FM04','DURABILITY',FALSE),('COOL','FM05','RELIABILITY',FALSE),('ELEC','FM06','RELIABILITY',FALSE),
 ('STR','FM07','SAFETY',TRUE),('FUEL','FM08','RELIABILITY',FALSE)
 t(SYSTEM_GROUP_CD, FAILURE_MODE_CD, QUALITY_DIMENSION_CD, SAFETY_IMPLICATED);

-- Cost-to-customer input (CAT: REF_VALUE_OF_UPTIME)
CREATE OR REPLACE TABLE REF_VALUE_OF_UPTIME AS
SELECT * FROM VALUES ('MINING',2500),('QUARRY',900),('CONSTRUCTION',450),('FORESTRY',400),('WASTE',350)
 t(END_MARKET_CD, USD_PER_HOUR);

-- Customer archetypes: "quality" means different things (CAT: REF_ACCOUNT_ARCHETYPE)
CREATE OR REPLACE TABLE REF_ACCOUNT_ARCHETYPE AS
SELECT * FROM VALUES
 ('GLOBAL_MINER',1,'UPTIME','Availability / unplanned downtime hours','DOWNTIME'),
 ('NATIONAL_CONTRACTOR',2,'COST','Repair cost per machine','REPAIR_COST'),
 ('RENTAL_FLEET',3,'RELIABILITY','Repeat repairs / dealer returns','REPEAT'),
 ('OWNER_OPERATOR',4,'SAFETY_TRUST','Safety incidents and perceived reliability','SAFETY')
 t(ARCHETYPE, ARCHETYPE_RANK, QUALITY_DEFINITION_CD, QUALITY_DEFINITION, PRIMARY_METRIC);

-- Issues already covered by a CPI or field campaign (CAT: REF_CPI_HOLDOUT)
CREATE OR REPLACE TABLE REF_CPI_HOLDOUT AS
SELECT * FROM VALUES ('CPI-550349','336','FM06','Harness re-route campaign, already in field')
 t(CPI_NUMBER, MODEL, FAILURE_MODE_CD, DESCRIPTION);

CREATE OR REPLACE TABLE DIM_DEALER AS
SELECT SEQ4()+1 DEALER_KEY, 'D'||LPAD(SEQ4()+1,3,'0') DEALER_CD,
  ARRAY_CONSTRUCT('Holt','Ziegler','Wagner','Toromont','Finning','Empire','Thompson','Fabick')[MOD(SEQ4(),8)]::STRING||' Cat Branch '||(SEQ4()+1) NAME,
  ARRAY_CONSTRUCT('NA','NA','NA','LATAM','EAME','APAC')[MOD(SEQ4(),6)]::STRING GLOBAL_REGION
FROM TABLE(GENERATOR(ROWCOUNT=>40));

CREATE OR REPLACE TABLE DIM_CUSTOMER AS
SELECT SEQ4()+1 CUSTOMER_KEY, 'CID'||LPAD(SEQ4()+1,6,'0') CUST_ID,
  'Customer '||(SEQ4()+1) NAME,
  ARRAY_CONSTRUCT('MINING','QUARRY','CONSTRUCTION','FORESTRY','WASTE')[MOD(SEQ4(),5)]::STRING END_MARKET_CD,
  ARRAY_CONSTRUCT('GLOBAL_MINER','NATIONAL_CONTRACTOR','RENTAL_FLEET','OWNER_OPERATOR')[MOD(SEQ4(),4)]::STRING ACCOUNT_ARCHETYPE,
  ARRAY_CONSTRUCT('NA','NA','LATAM','EAME','APAC')[MOD(SEQ4(),5)]::STRING GLOBAL_REGION
FROM TABLE(GENERATOR(ROWCOUNT=>1500));

-- IDENTITY TRAP 1: each customer has 1-3 dealer-specific CUST_CDs (CAT: QDL_CUST_CD_TO_CUST_ID)
CREATE OR REPLACE TABLE XREF_CUST_CD AS
SELECT c.CUST_ID, d.DEALER_CD, d.DEALER_CD||'-'||c.CUSTOMER_KEY||'-'||n.n CUST_CD
FROM DIM_CUSTOMER c
JOIN (SELECT SEQ4()+1 n FROM TABLE(GENERATOR(ROWCOUNT=>3))) n ON n.n <= 1+MOD(c.CUSTOMER_KEY,3)
JOIN DIM_DEALER d ON d.DEALER_KEY = 1+MOD(c.CUSTOMER_KEY*7+n.n,40);

-- Machines (CAT: DIM_MACHINE). ROOT-CAUSE PLANT: facility 'FAC_DCE', build Apr–Jun 2025 (hose lot L-2417)
CREATE OR REPLACE TABLE DIM_MACHINE AS
WITH g AS (SELECT SEQ4()+1 k FROM TABLE(GENERATOR(ROWCOUNT=>20000)))
SELECT k MACHINE_KEY,
  m.MODEL, m.PRODUCT_FAMILY,
  CASE m.MODEL WHEN '797F' THEN 'LAJ' WHEN '793F' THEN 'SSP' WHEN '994K' THEN 'K9A' WHEN 'D11' THEN 'GEB' WHEN '336' THEN 'DKS' ELSE 'M5K' END
     ||LPAD(k,5,'0') PRIME_PRODUCT_SN,
  'ENG'||LPAD(k,6,'0') ENGINE_SN,
  ARRAY_CONSTRUCT('FAC_EAP','FAC_DCE','FAC_AUR','FAC_GOS')[MOD(k,4)]::STRING BUILD_FACILITY_CD,
  DATEADD(day, MOD(k*37,1095), '2023-01-01')::DATE BUILD_DT,
  (SELECT CUST_ID FROM DIM_CUSTOMER WHERE CUSTOMER_KEY = 1+MOD(k*13,1500)) CUST_ID,
  'D'||LPAD(1+MOD(k,40),3,'0') DEALER_CD,
  36 WARRANTY_MONTHS,
  MOD(k,5)=0 EPP_FLAG,           -- extended protection: not CAT warranty cost
  MOD(k,11)=0 CVA_FLAG           -- customer value agreement coverage
FROM g JOIN DIM_MODEL m ON m.MODEL_KEY = 1+MOD(g.k,6);

-- IDENTITY TRAP 2: 4% of machines were repowered → 2 engine SNs map to one prime SN
CREATE OR REPLACE TABLE XREF_SERIAL_NUMBER AS
SELECT PRIME_PRODUCT_SN, ENGINE_SN, 'ORIGINAL' SN_STATUS FROM DIM_MACHINE
UNION ALL
SELECT PRIME_PRODUCT_SN, 'ENR'||LPAD(MACHINE_KEY,6,'0'), 'REPOWER' FROM DIM_MACHINE WHERE MOD(MACHINE_KEY,25)=0;

CREATE OR REPLACE TABLE DIM_COMPONENT AS
SELECT * FROM VALUES
 (1,'4T-2417','Hydraulic hose assy','HYD','SUP_PARKLINE','L-2417'),
 (2,'4T-2417','Hydraulic hose assy','HYD','SUP_PARKLINE','L-2390'),
 (3,'9B-1102','Brake actuator','BRK','SUP_MERIT',NULL),
 (4,'7N-0450','Turbocharger','ENG','SUP_GARRET',NULL),
 (5,'3P-8812','Final drive seal kit','PT','SUP_SKFIN',NULL),
 (6,'2H-6610','Fan clutch','COOL','SUP_HORTEN',NULL),
 (7,'1E-5501','Main harness','ELEC','SUP_DELFI',NULL),
 (8,'6S-3307','Steering cylinder','STR','SUP_PARKLINE',NULL),
 (9,'5F-9921','Fuel injector','FUEL','SUP_DELFI',NULL)
 t(COMPONENT_KEY, PART_NO, PART_DESC, SYSTEM_GROUP_CD, SUPPLIER_ID, SUPPLIER_LOT_NO);
```

### 3.2 Raw sources with planted problems

```sql
USE SCHEMA CAT_CQ_DEMO.RAW;

-- Base "true" failures: one row per real failure
CREATE OR REPLACE TEMP TABLE _TRUE_FAILURES AS
WITH g AS (SELECT SEQ4()+1 f FROM TABLE(GENERATOR(ROWCOUNT=>12000)))
SELECT f FAILURE_ID,
  m.MACHINE_KEY, m.PRIME_PRODUCT_SN, m.ENGINE_SN, m.MODEL, m.BUILD_FACILITY_CD, m.BUILD_DT, m.DEALER_CD, m.CUST_ID,
  m.EPP_FLAG, m.CVA_FLAG,
  -- planted: 797F built at FAC_DCE Apr–Jun 2025 get hydraulic hose failures (lot L-2417)
  CASE WHEN m.MODEL='797F' AND m.BUILD_FACILITY_CD='FAC_DCE' AND m.BUILD_DT BETWEEN '2025-04-01' AND '2025-06-30' AND MOD(f,2)=0 THEN 'FM01'
       ELSE ARRAY_CONSTRUCT('FM01','FM02','FM03','FM04','FM05','FM06','FM07','FM08')[MOD(f*7,8)]::STRING END FAILURE_MODE_CD,
  DATEADD(day, 30+MOD(f*11,500), m.BUILD_DT)::DATE FAILURE_DT
FROM g JOIN ATOMIC.DIM_MACHINE m ON m.MACHINE_KEY = 1+MOD(g.f*17,20000);

CREATE OR REPLACE TABLE RAW_WARRANTY_CLAIM AS
WITH base AS (
  SELECT t.*, q.SYSTEM_GROUP_CD,
    ROUND(CASE t.FAILURE_MODE_CD WHEN 'FM01' THEN 18000 WHEN 'FM02' THEN 4500 WHEN 'FM03' THEN 32000 WHEN 'FM04' THEN 26000
         WHEN 'FM05' THEN 9000 WHEN 'FM06' THEN 3500 WHEN 'FM07' THEN 7000 ELSE 5000 END * (0.7+UNIFORM(0::float,0.6::float,RANDOM(t.FAILURE_ID))),0) AMT
  FROM _TRUE_FAILURES t JOIN ATOMIC.MAP_QUALITY_DIMENSION q USING (FAILURE_MODE_CD)
  WHERE MOD(t.FAILURE_ID,10) < 7)                                    -- 70% of failures become claims
SELECT 'WC'||LPAD(FAILURE_ID,7,'0') CLAIM_NO, r.REV CLAIM_REV,        -- GRAIN TRAP: 1-3 revisions per claim
  PRIME_PRODUCT_SN, DEALER_CD, FAILURE_DT, DATEADD(day,5+r.REV*9,FAILURE_DT) CLAIM_DT,
  SYSTEM_GROUP_CD, FAILURE_MODE_CD, AMT TOTAL_CLAIM_AMT,
  CASE WHEN r.REV = MAX(r.REV) OVER (PARTITION BY FAILURE_ID) THEN ROUND(AMT*0.85,0) ELSE 0 END TOTAL_PAID,
  CASE WHEN EPP_FLAG THEN 'EPP' WHEN CVA_FLAG THEN 'CVA' ELSE 'STD' END CUSTOM_CVRG_CD,   -- POPULATION TRAP
  DATEDIFF(month, BUILD_DT, FAILURE_DT) MONTHS_IN_SERVICE
FROM base JOIN (SELECT SEQ4()+1 REV FROM TABLE(GENERATOR(ROWCOUNT=>3))) r ON r.REV <= 1+MOD(FAILURE_ID,3);

-- Dealer service (SIMS) keyed on ENGINE_SN; repowered units show the new engine SN (IDENTITY TRAP)
CREATE OR REPLACE TABLE RAW_SIMS_SERVICE AS
SELECT 'S'||LPAD(t.FAILURE_ID,7,'0') SIMS_ID,
  COALESCE(x.ENGINE_SN, t.ENGINE_SN) ENGINE_SN, t.DEALER_CD, x2.CUST_CD,
  DATEADD(day,2,t.FAILURE_DT) EVENT_DATE, t.FAILURE_MODE_CD,
  ROUND(4+UNIFORM(0::float,30::float,RANDOM(t.FAILURE_ID)),1) LABOR_HRS,
  ROUND(8+UNIFORM(0::float,90::float,RANDOM(t.FAILURE_ID+1)),1) DOWNTIME_HOURS,
  MOD(t.FAILURE_ID,9)=0 REPEAT_REPAIR_FLAG,
  'Customer reported '||fm.FAILURE_MODE_NAME||'. Dealer inspected, replaced component, returned to service.' JOB_STORY_TXT
FROM _TRUE_FAILURES t
JOIN ATOMIC.DIM_MACHINE m USING (MACHINE_KEY)
JOIN ATOMIC.DIM_FAILURE_MODE fm USING (FAILURE_MODE_CD)
LEFT JOIN ATOMIC.XREF_SERIAL_NUMBER x ON x.PRIME_PRODUCT_SN=t.PRIME_PRODUCT_SN AND x.SN_STATUS='REPOWER' AND t.FAILURE_DT > DATEADD(month,18,t.BUILD_DT)
LEFT JOIN ATOMIC.XREF_CUST_CD x2 ON x2.CUST_ID=t.CUST_ID AND x2.DEALER_CD=t.DEALER_CD
WHERE MOD(t.FAILURE_ID,10) < 9;

-- Telematics: one row per DAY the fault is active (GRAIN TRAP: 1–6 rows per real failure)
CREATE OR REPLACE TABLE RAW_PRODUCT_LINK_FAULT AS
SELECT t.PRIME_PRODUCT_SN, DATEADD(day,-d.d,t.FAILURE_DT) FAULT_DATE,
  'FC-'||t.FAILURE_MODE_CD FAULT_CD, t.FAILURE_MODE_CD, 1 FAULT_COUNT
FROM _TRUE_FAILURES t
JOIN (SELECT SEQ4() d FROM TABLE(GENERATOR(ROWCOUNT=>6))) d ON d.d < 1+MOD(t.FAILURE_ID,6)
WHERE MOD(t.FAILURE_ID,10) < 6;

-- Safety incidents: low cost, high severity (SAFETY GATE story)
CREATE OR REPLACE TABLE RAW_SAFETY_INCIDENT AS
SELECT 'SI'||LPAD(FAILURE_ID,6,'0') INCIDENT_ID, PRIME_PRODUCT_SN, FAILURE_DT INCIDENT_DT, FAILURE_MODE_CD,
  MOD(FAILURE_ID,4)=0 INJURY_FLAG, TRUE SIF_POTENTIAL_FLAG
FROM _TRUE_FAILURES WHERE FAILURE_MODE_CD IN ('FM02','FM07') AND MOD(FAILURE_ID,6)=0;
```

### 3.3 Atomic fact table (CAT's `FACT_QUALITY_EVENT` shape, duplicates kept)

```sql
USE SCHEMA CAT_CQ_DEMO.ATOMIC;
CREATE OR REPLACE TABLE FACT_QUALITY_EVENT AS
SELECT 'WARRANTY' SOURCE_SYSTEM, CLAIM_NO||'-'||CLAIM_REV SOURCE_EVENT_ID, PRIME_PRODUCT_SN, NULL ENGINE_SN,
       FAILURE_DT EVENT_DATE, FAILURE_MODE_CD, TOTAL_PAID REPAIR_COST_USD, NULL DOWNTIME_HOURS, FALSE SIF_POTENTIAL_FLAG
  FROM RAW.RAW_WARRANTY_CLAIM
UNION ALL
SELECT 'SIMS', SIMS_ID, NULL, ENGINE_SN, EVENT_DATE, FAILURE_MODE_CD, NULL, DOWNTIME_HOURS, FALSE FROM RAW.RAW_SIMS_SERVICE
UNION ALL
SELECT 'PRODUCT_LINK', PRIME_PRODUCT_SN||'-'||FAULT_DATE, PRIME_PRODUCT_SN, NULL, FAULT_DATE, FAILURE_MODE_CD, NULL, NULL, FALSE FROM RAW.RAW_PRODUCT_LINK_FAULT
UNION ALL
SELECT 'SAFETY', INCIDENT_ID, PRIME_PRODUCT_SN, NULL, INCIDENT_DT, FAILURE_MODE_CD, NULL, NULL, SIF_POTENTIAL_FLAG FROM RAW.RAW_SAFETY_INCIDENT;

-- Governed view the ontology points to (rules applied) — used for ground truth
CREATE OR REPLACE VIEW V_QUALITY_EVENT_GOVERNED AS
WITH resolved AS (
  SELECT e.*, COALESCE(e.PRIME_PRODUCT_SN, x.PRIME_PRODUCT_SN) PRIME_SN
  FROM FACT_QUALITY_EVENT e LEFT JOIN XREF_SERIAL_NUMBER x ON x.ENGINE_SN = e.ENGINE_SN)
SELECT PRIME_SN, FAILURE_MODE_CD, MIN(EVENT_DATE) EVENT_DATE,
       SUM(REPAIR_COST_USD) REPAIR_COST_USD, MAX(DOWNTIME_HOURS) DOWNTIME_HOURS,
       BOOLOR_AGG(SIF_POTENTIAL_FLAG) SIF_POTENTIAL_FLAG, ARRAY_AGG(DISTINCT SOURCE_SYSTEM) SOURCES
FROM resolved
GROUP BY PRIME_SN, FAILURE_MODE_CD, DATE_TRUNC(month, EVENT_DATE);   -- one event per machine + failure mode + window
```

> **Validate after load.** Compare `COUNT(*)` on `FACT_QUALITY_EVENT` with `V_QUALITY_EVENT_GOVERNED`, which should be about the 12,000 true failures. Compare `SUM(TOTAL_CLAIM_AMT)` with `SUM(TOTAL_PAID) WHERE CUSTOM_CVRG_CD='STD'`. Then check that the 797F / FAC_DCE / 2025-Q2 cohort shows a failure-rate lift of about 3x or more. Write the numbers into §7.

---

## 4. Three team semantic views (the "before": each one drifts)

Build these with CoCo's semantic view workflow (`$agent-studio` → semantic view → create), still as `CAT_CQ_DEMO_ROLE`, in `CAT_CQ_DEMO.SEMANTIC`:

| View | Team | Tables | Planted drift (leave it in) |
|---|---|---|---|
| `WARRANTY_SV` | Warranty / Quality Engineering | `RAW_WARRANTY_CLAIM`, `DIM_MACHINE`, `DIM_DEALER` | `warranty_cost = SUM(TOTAL_CLAIM_AMT)` counts every revision and includes EPP/CVA |
| `SERVICE_SV` | Dealer Service (SIMS) | `RAW_SIMS_SERVICE`, `DIM_DEALER`, `XREF_CUST_CD` | `machines_affected = COUNT(DISTINCT ENGINE_SN)` and `customers = COUNT(DISTINCT CUST_CD)` |
| `TELEMATICS_SV` | Product Link / Connected Fleet | `RAW_PRODUCT_LINK_FAULT`, `DIM_MACHINE` | `failures = SUM(FAULT_COUNT)` counts one per day the fault is active |

Each one is certified for its own team, and each gives a different answer to "how many hydraulic failures on the 797F, and what did they cost?"

---

## 5. Ontology domain "CAT Customer Quality" (live demo #1)

As `CAT_CQ_DEMO_ROLE`, in CoCo:

### 5.0 Status: four-domain hierarchy (rebuilt Nov 19, 2026)

The ontology is now a hierarchy of four domains, all owned by `CAT_CQ_DEMO_ROLE`:

| Domain | Nodes | Edges | Links | What lives there |
|---|---|---|---|---|
| `CAT Core` | 12 | 21 | 18 | Machine, Customer, Dealer, Component, Failure Mode, System Group, Build Facility, serial numbers and Customer ID, plus the Machine and Customer Identity Rules |
| `CAT Core.Global Quality` | 8 | 17 | 13 | Quality Event, Safety Incident, the Dedup Rule, Safety Gate, Total Exposure, Value to Customer, Account Archetype and the Archetype Quality Definition |
| `…Global Quality.Customer Quality` | 12 | 21 | 16 | Warranty Claim, Service Event, Telematics Fault, Warranty Cost to CAT, Dealer Claim Amount, Warranty Metric Usage, the Warranty Population Rule, CPI and the CPI Holdout Rule, Build Cohort, Failure Rate per 1K and Repeat Repair Rate |
| `…Global Quality.Supplier Quality` | 10 | 14 | 18 | Supplier, Supplier Lot, Incoming Inspection, SCAR, Supplier PPM, Lot Field Failure Rate, Supplier Recovery, and three policies: the Supplier Quality Measure Rule, Lot Containment Rule and Supplier Recovery Rule |

**How it was rebuilt:**
- Edges cross domains freely; for example, Warranty Claim (Customer Quality) IS_A Quality Event (Global Quality).
- The old single domain `CAT Customer Quality` was snapshotted to `sense/ontology_snapshot_v1.json`, recreated into the four domains, and then deleted.
- The old-to-new node ID map is in `sense/ontology_v2_ids.json`.

**Supplier data** (`sql/09_supplier_quality.sql`):
- **Tables:** `DIM_SUPPLIER`, `REF_SUPPLIER_RECOVERY_TERMS`, `RAW_MACHINE_COMPONENT_INSTALL` (160K installs, 384 lots), `RAW_SUPPLIER_LOT_RECEIPT`, `RAW_INCOMING_INSPECTION` and `RAW_SCAR`.
- **Governed objects:** `V_SUPPLIER_LOT_QUALITY`, `V_LOT_CONTAINMENT` and `SUPPLIER_GOVERNED_SV`.
- **Team view:** `SUPPLIER_SV`, which covers incoming inspection only.

**The planted supplier trap:**
- Lot **L-2417** (Parkline) passed incoming inspection with a PPM of **0**, yet it has the worst field failure rate at **199.5 per 1K**, against **78.9** for the part. It has an open SCAR-1042.
- **340 machines** need containment.
- Recovery is **$4.76M of $11.70M**, under a 12-month window at 60%. Naively taking 60% of all hose cost gives $7.02M.

Live moment: in CoCo, run *"Add the concepts in @CAT_CQ_DEMO.DOCS.ONTOLOGY_SRC/cat_cq_field_campaign_addendum.md to the CAT Core.Global Quality.Customer Quality domain"*. That adds Field Campaign, Campaign Coverage and Campaign Exposure as drafts. Approve them live, then switch to the full graph in Snowsight. To reset afterwards, soft-delete those 3 nodes.

How it was built (repeatable):
1. Upload the rules document to a stage:
   `PUT file://cat_cq_definitions.md @CAT_CQ_DEMO.DOCS.ONTOLOGY_SRC;`
   Draft the content from §5.2.
2. Prompt CoCo with:
   `> Generate an ontology in a new domain "CAT Customer Quality" from the three semantic views in CAT_CQ_DEMO.SEMANTIC, then add the rules in @CAT_CQ_DEMO.DOCS.ONTOLOGY_SRC/cat_cq_definitions.md`
3. Steward review → approve → show the graph in Snowsight.
4. Live addendum: `cat_cq_field_campaign_addendum.md`, which adds CPI / Field Campaign, CPI Holdout and Campaign Exposure as new nodes.

### 5.1 Target graph

- **Entities:**
  - Machine, Customer, Dealer, Component, Supplier and Supplier Lot
  - Build Facility and Build Cohort
  - Failure Mode, System Group and Quality Event
  - Warranty Claim, Service Event, Telematics Fault and Safety Incident
  - Account Archetype and CPI
- **Metrics:** Failure Rate per 1K Machines, Warranty Cost to CAT, Value to Customer (VTC), Total Exposure, Repeat Repair Rate
- **Policies:**
  - Quality Event Dedup Rule
  - Machine Identity Rule
  - Customer Identity Rule
  - Warranty Cost Population Rule
  - CPI Holdout Rule
  - Safety Gate
  - Archetype Quality Definition
- **Edges:**
  - IDENTIFIED_BY (Machine → Prime Product SN; Customer → CUST_ID)
  - IS_A (Warranty Claim / Service Event / Telematics Fault / Safety Incident → Quality Event)
  - HAS_PART (Machine → Component)
  - APPLIES_TO (Dedup Rule → every Quality Event metric; Safety Gate → Issue Priority)
  - DERIVES (Repair Cost + Downtime × Uptime Value → VTC; VTC + Warranty Cost → Total Exposure)
  - MEASURES (Failure Rate → Build Cohort)
- **Representations (links to data):** every node links to its `ATOMIC` table or column and to the relevant team view.

### 5.2 Content for `cat_cq_definitions.md`

| Rule | Definition |
|---|---|
| Quality Event Dedup | A quality event counts once per Prime Product SN + failure mode + month across WARRANTY, SIMS, PRODUCT_LINK and SAFETY. Warranty revisions and daily telematics fault rows are not separate events. |
| Machine Identity | A machine is identified by PRIME_PRODUCT_SN. Engine and component serials resolve through XREF_SERIAL_NUMBER; repowered machines keep one identity. |
| Customer Identity | A customer is CUST_ID. CUST_CD is dealer-specific and maps through XREF_CUST_CD. |
| Warranty Cost to CAT | Use TOTAL_PAID on the final revision only, and only for CUSTOM_CVRG_CD = 'STD'. EPP and CVA coverage are not CAT warranty cost. |
| CPI Holdout | Model + failure-mode combinations in REF_CPI_HOLDOUT are already in the field and are excluded from "emerging issues". |
| Failure Rate | Distinct quality events ÷ machines in the field × 1,000, by model and build cohort (facility + build quarter). |
| Safety Gate | Any failure mode with SAFETY_IMPLICATED = TRUE, or any event with SIF_POTENTIAL_FLAG, ranks above all non-safety issues regardless of cost. |
| Value to Customer | Repair cost + downtime hours × REF_VALUE_OF_UPTIME.USD_PER_HOUR for the customer's end market. |
| Total Exposure | Warranty Cost to CAT + Value to Customer. |
| Archetype Quality Definition | "Top quality issue" for a customer follows its archetype's PRIMARY_METRIC: downtime for global miners, repair cost for national contractors, repeat repairs for rental fleets, safety for owner-operators. |
| Scope rule | If the user explicitly asks to include EPP/CVA or a CPI holdout, honor the request. Identity and dedup rules always apply. |

---

## 6. Cortex Sense context and agents (live demo #2)

**Built, Nov 18, 2026.** Everything is owned by `CAT_CQ_DEMO_ROLE`.

| Object | What it is |
|---|---|
| Sense context `CAT_CQ_DEMO.CORTEX_SENSE.CAT_CUSTOMER_QUALITY` | Scope: `CAT_CQ_DEMO.RAW.*` and `ATOMIC.*` (excludes `RAW._TRUE_FAILURES` and `AGENTS.*`), `SEMANTIC.*`, `cat_cq_definitions.md`, the CAT Customer Quality ontology domain, and query history on ATOMIC and SEMANTIC. Manifest: `sense/cat_customer_quality_scope.yaml`. Notifications go to HMASSA. |
| `CAT_CQ_DEMO.SEMANTIC.CQ_GOVERNED_SV` | The governed semantic view: events and cohorts; metrics for quality events, machines, customers, warranty cost to CAT, value to customer, total exposure, downtime, repeat repair rate and failure rate per 1K. DDL: `sql/05_governed_sv.sql`. |
| `AGENTS.CQ_AGENT_BEFORE` | Cortex Analyst over the four team views (`WARRANTY_SV`, `SERVICE_SV`, `TELEMATICS_SV`, `SUPPLIER_SV`) plus a chart tool. DDL: `sql/02_before_agent.sql`. |
| `AGENTS.CQ_AGENT_AFTER` ("CAT Customer Quality (Ontology)") | Ontology search across all four domains (Customer and Supplier Quality are primary), SQL execution, and the governed views `CQ_GOVERNED_SV` and `SUPPLIER_GOVERNED_SV`. Instructions cover policy application, rule precedence, a bound-table fallback, and names rather than codes. DDL: `sql/06_after_agent.sql`. |
| `AGENTS.CQ_AGENT_SENSE` | The Cortex Sense tool (`cat_customer_quality_context`) plus a chart tool, with no other grounding. DDL: `sql/07_sense_agent.sql`. |

Live flow:
1. Sense: show `list-contexts` as the demo role (one context), the scope, and the description.
2. Ask `CQ_AGENT_SENSE` a rule question (Q2 or Q6) and show the retrieved definitions in the tool trace.
3. Run the before and after agents side by side in Snowflake Intelligence (see §7).

Connection for CLI and scripts: `snow sql -c cat_cq_demo` runs as the demo role through a token restricted to that role. It's temporary, expires Nov 20, 2026 and is named `CAT_CQ_DEMO_PAT`. The old `haleyconnect` profile fails because its hostname with an underscore in it no longer resolves; use host `sfsenorthamerica-hmassa-aws1.snowflakecomputing.com`.

---

## 7. Evaluation set and results (20 questions, SQL ground truth)

The questions are in `CAT_CQ_DEMO.AGENTS.EVAL_CQ_QUESTIONS` (`ID, CATEGORY, QUESTION, GROUND_TRUTH`); load file `sql/04_load_eval.sql`, truth SQL `sql/03_ground_truth.sql`. To run them: `eval/run_one.sh <before|after|sense> <id> "<question>"`, then `eval/extract.py`. Full grid: `eval/SCORECARD.md`.

**Final result (Nov 18, 2026):**
- before: 0/10 rule-dependent, 10/10 controls
- after (ontology): 10/10 rule-dependent, 10/10 controls
- **Sense agent `CQ_AGENT_SENSE`: 10/10 and 10/10.** It uses only the Cortex Sense context, after the first build at 21:32 UTC, and was run as the demo role.

| # | Question (rule-dependent) | Truth | Before | After |
|---|---|---|---|---|
| 1 | How many hydraulic hose rupture failures has the 797F fleet had? | 298 | 572 | 298 |
| 2 | Caterpillar's warranty cost for hydraulic hose failures (all models)? | $11.70M | $36.84M | $11.70M |
| 3 | Distinct machines with a dealer service event? | 9,041 | 9,249 | 9,041 |
| 4 | Unique customers with a brake (service brake fade) event? | 685 | 817 | 685 |
| 5 | 797F build cohort with the highest hose failure rate? | FAC_DCE Q2-2024, 725/1K | right cohort, wrong rate basis | 724.6/1K |
| 6 | Top 3 failure modes to escalate? | FM07, FM02 (safety), then FM04 | by cost: FM03, FM04, FM01 | correct |
| 7 | Total exposure for 797F hose failures? | $14.94M | $6.54M, "no customer value data" | $14.94M |
| 8 | Cost to customers of 994K downtime, mining end market? | $53.91M | can't answer | $53.9M |
| 9 | Emerging 336 harness issues (last 12 months) to escalate? | none new: CPI-550349 | "don't escalate" because the trend is fading; no CPI mentioned | cites the CPI Holdout |
| 10 | Number one quality issue for global miners? | FM06, 20,440 hrs | can't identify miners | FM06 |

The 10 controls are plain counts and lists: dealers, models, machines per facility, the failure-mode list, top dealer, the 797F fleet, labor hours, D11 faults, the largest product family, and EAME claim records.

**Best questions for the live demo, in order:**
1. Q2: cost drops from $36.8M to $11.7M. One rule, three-times difference.
2. Q1: identity and dedup.
3. Q6: the safety gate overrides cost.
4. Q9: the right call for the wrong reason, versus the CPI holdout.
5. Q10: the archetype-specific definition.

**What changed during tuning (and why):**
- Q6 truth: below the safety gate, rank by Total Exposure. The policy now says so.
- Q8 and Q9 wording made unambiguous ("mining end market", "over the last 12 months").
- After-agent instructions gained rule precedence, a bound-table fallback and names rather than codes.
- Synthetic dates were shifted back 12 months so that no row is later than today.

### Validated gaps (haleyconnect, built Nov 13, 2026)

| Trap | Naive (team view) | Governed (ontology rule) |
|---|---|---|
| Quality events (dedup) | 55,263 rows in FACT_QUALITY_EVENT | 12,565 governed events (12,000 true failures; window edges split ~5%) |
| Warranty cost to CAT | $220.6M `SUM(TOTAL_CLAIM_AMT)` | $67.7M `SUM(TOTAL_PAID)` STD only |
| Machines with service events | 9,249 by ENGINE_SN | 9,041 by PRIME_PRODUCT_SN |
| Customers with service events | 2,768 by CUST_CD | 1,454 by CUST_ID |
| Telematics failures | 25,200 daily fault rows | 7,200 real failures |
| 797F hydraulic hose root cause | — | FAC_DCE, build Q2 2024: 725 per 1K vs 89 fleet average (8.1x), lot L-2417 |
| Top issue by cost | FM03 turbo ($20.4M), FM04 final drive ($17.7M) | Safety gate puts FM02 brakes (496 SIF events) and FM07 steering (519) first |

Ground truth source: `CAT_CQ_DEMO.RAW._TRUE_FAILURES`. Don't put it in any agent tool or Sense scope.

---

## 8. Session run-of-show (role in use: CAT_CQ_DEMO_ROLE, secondary roles NONE)

| # | Section | Format | Asset |
|---|---|---|---|
| 1 | The AI goal: quality agents CAT can trust to act | Slides | — |
| 2 | Why it's hard: scattered context, unwritten meaning, context not reaching the agent | Slides | — |
| 3 | Horizon Context: Collect, Enrich, Activate; metadata connectors; Universal Search; lineage | Slides only | Horizon Context deck |
| 4a | Where you are: three team views, three answers | Slides + Snowsight | `SEMANTIC.*_SV` |
| 4b | Ontology: what's generated from the views vs. what stewards add | Slides (Cisco structure) | §5 tables |
| 4c | **Live:** generate, add rules, approve, show graph, live addendum | CoCo + Snowsight | Ontology domain |
| 5a | Cortex Sense: context, scope, description; ask `CQ_AGENT_SENSE` one rule question | **Live** | `CAT_CUSTOMER_QUALITY`, `CQ_AGENT_SENSE` |
| 5b | Before/after agents on Q2, Q1, Q6, Q9, Q10, then the 0/10 → 10/10 scorecard slide | **Live** in Snowflake Intelligence | `CQ_AGENT_BEFORE/AFTER` |
| 5c | Interoperability: OSI export (their "Apache Ossie" question), MCP for LangGraph / Bedrock agents | Slides | — |
| 6 | Next step: pilot on CAT_GIS_AWS_SBX (already enrolled in the ontology preview) using the Customer Quality views | Slide | — |

---

## 9. Isolation checks (run before the session)

```sql
USE ROLE CAT_CQ_DEMO_ROLE;
USE SECONDARY ROLES NONE;

SHOW DATABASES;                 -- expect: CAT_CQ_DEMO (+ SNOWFLAKE, SNOWFLAKE_INTELLIGENCE if granted)
SHOW AGENTS IN ACCOUNT;         -- expect: CQ_AGENT_BEFORE, CQ_AGENT_AFTER, CQ_AGENT_SENSE only
SELECT SYSTEM$GET_GLOSSARY_SUMMARY();   -- expect: domains[] = ["CAT Customer Quality"] only
SELECT SYSTEM$CORTEX_AGENT_CORTEX_CONTEXT_BUILDER('{"action":"list-contexts","params":{}}');  -- expect: CAT_CUSTOMER_QUALITY only
SHOW GRANTS TO ROLE PUBLIC;     -- anything here is visible in the demo; revoke what you don't want shown
SHOW GRANTS OF ROLE CAT_CQ_DEMO_ROLE;   -- expect: only USER HMASSA
```

**Check results (Nov 13, 2026):**
- Agents visible to the demo role: **0**. Only the CQ agents will appear once they're created.
- Ontology domains visible: **0**. The demo will show only CAT Customer Quality.
- Databases visible: `CAT_CQ_DEMO`, `SNOWFLAKE`, `SNOWFLAKE_INTELLIGENCE`, `SNOWFLAKE_LEARNING_DB` (via PUBLIC → `SNOWFLAKE_LEARNING_ROLE`), `USER$HMASSA`, and about 150 `ORGDATACLOUD$...` internal-marketplace listing databases. Those listings come from the org, not from grants on this role. To hide them in Snowsight, filter the object explorer to `CAT_CQ_DEMO` or pin it. `REVOKE USAGE ON ROLE SNOWFLAKE_LEARNING_ROLE FROM ROLE PUBLIC` removes the learning DB but affects every role.

If other ontology domains appear in `GET_GLOSSARY_SUMMARY`, ontology access enforcement isn't on in haleyconnect. Either ask the Business Ontology team (#business-ontology-discuss) to enable it, or tell the audience that other demo domains exist in this account.

---

## 10. Reset and teardown

```sql
USE ROLE CAT_CQ_DEMO_ROLE;
-- Revert the live addendum: delete the 3 addendum nodes via $business-ontology "delete term" (soft delete)
-- Full teardown:
DROP DATABASE IF EXISTS CAT_CQ_DEMO;            -- removes tables, views, SVs, agents in it
-- Delete the ontology domain via $business-ontology "delete domain CAT Customer Quality" (confirm cascade)
-- Delete the Sense context via $cortex-sense (requires typed confirmation)
USE ROLE ACCOUNTADMIN;
DROP WAREHOUSE IF EXISTS CAT_CQ_WH;
DROP ROLE IF EXISTS CAT_CQ_DEMO_ROLE;
```

---

# Appendix: deck content and Q&A answers

## B. Levels of ontology

### B1. Layers of meaning

| Level | What it is | Answers | CAT Customer Quality example | Maintained by |
|---|---|---|---|---|
| L0 Physical | Tables, columns, views | Where is the data? | `FACT_QUALITY_EVENT`, `RAW_WARRANTY_CLAIM` | Data engineering |
| L1 Semantic layer | Semantic views per team or use case | How do I query it? | `WARRANTY_SV`, `SERVICE_SV`, `TELEMATICS_SV` | Team analytics owners |
| L2 Domain ontology | Governed entities, identifiers, metrics, policies for one domain, linked to L0 and L1 | What does it mean, and which rules apply? | Machine IDENTIFIED_BY Prime SN; Safety Gate; Warranty Cost to CAT | Domain steward (Global Quality) |
| L3 Enterprise core | Shared concepts reused across domains | Is "Machine" the same thing in Quality, Aftermarket and Finance? | Core Machine / Customer / Dealer / Part | Enterprise data architecture |
| L4 Runtime context | Cortex Sense assembles L0–L3 + docs + usage per question | What does this agent need right now? | `CAT_CUSTOMER_QUALITY` context | Platform (rebuilt, not hand-maintained) |

Talk track: semantic views tell an agent how to query; the ontology tells it what's true and what rules apply; Sense delivers both at question time. OSI ("Apache Ossie") export sits at L2/L3.

### B2. Domain hierarchy = ownership model

```
CAT Enterprise Core            (architecture: OWNERSHIP)
├── Global Quality
│   ├── Customer Quality       <- this demo
│   └── Supplier Quality       (CAT has GENAI_SUPPLIER_QUALITY_DEV_DB / APQP)
├── Aftermarket & PSLD
├── Product Engineering
└── Dealer & Digital
```

Per domain: stewards get MODIFY (approve), contributors get SUGGEST (propose drafts), consumers and agents get READ. A domain is the smallest unit you can grant on.

### B3. Maintenance
- New concepts: draft → steward review → approve.
- Changes: edit cards. The live node stays until the edit is approved, and every node keeps a full history.
- Drift: representations link the ontology to each team's view member; a view change is flagged to the steward.
- Feedback: the Cortex Sense build report proposes improvements back to the ontology for steward review.
- Retire: soft-delete; the history stays.
- Change rate: identity rules and entities rarely change, metrics occasionally, policies (holdouts, campaigns) most often.

---

## C. Building the ontology: AI-assisted and manual

### C1. Two ways in, one governed result
- **AI-assisted:** CoCo drafts nodes, relationships and representations from existing assets.
- **Manual:** stewards and SMEs author concepts and rules in Snowsight, SQL or natural language.
- **The same gate for both:** everything lands as a draft and becomes active only on steward approval.

### C2. AI-assisted

| Source | CoCo extracts | CAT example |
|---|---|---|
| Semantic views | Metrics and dimensions, each with its team's formula | `WARRANTY_SV` / `SERVICE_SV` / `TELEMATICS_SV` produce warranty cost, failure count, machines affected |
| Rules and definition documents (stage, PDF, MD) | Policies, identity rules, scope rules | `cat_cq_definitions.md` produces Safety Gate, Dedup Rule, Warranty Cost Population Rule |
| Table and column comments, dbt manifests | Entities and descriptions | `DIM_MACHINE`, `XREF_SERIAL_NUMBER` |
| Cortex Sense build report | Gaps and conflicts found while answering | "two formulas for warranty cost" |

Pipeline: Extract → Quality gate (types, formulas, duplicates, domain required) → Relate → Link → Steward review → Active.

Honest limit: AI harvests what's written down; it can't invent rules nobody recorded. The accuracy gain comes from what stewards add.

### C3. Manual
- **When:**
  - tribal knowledge ("a repowered machine is still one machine")
  - safety and compliance rules
  - anything needing an accountable owner
- **How:**
  - the Snowsight Business Ontology UI
  - SQL for scripted or bulk loads (for example, a CSV glossary)
  - natural language in CoCo, which creates the same draft
- **Who:** SUGGEST (contributors) → MODIFY (stewards) → OWNERSHIP (domain owner).

### C4. What we built for CAT

| | AI-drafted from existing assets | Added by stewards |
|---|---|---|
| Metrics | Team formulas: warranty cost, failure count, service events, machines and customers affected | Governed: Warranty Cost to CAT, Failure Rate per 1K, Value to Customer, Total Exposure, Repeat Repair Rate |
| Entities | Machine, Dealer, Failure Mode, Component | Quality Event + 4 subtypes, Build Cohort, Account Archetype, CPI |
| Rules | none (no view holds them) | 7 policies |
| Result | 32 nodes · 38 relationships · 39 representations, all active | |

> TODO before showing C4: the demo domain was loaded by script. Run the CoCo generation against the three views once and record the real "N candidates → M kept" numbers for this slide.

Live moment: the Field Campaign addendum adds 3 nodes to Customer Quality, approved live (49 → 52), with edges into Global Quality and CAT Core.

---

## D. When teams define the same metric differently

### D1. The problem
Three certified views, three meanings of "failures":

| Team view | "Failures" means | Number |
|---|---|---|
| Warranty | count of claim rows, every revision | 16,800 |
| Telematics | sum of daily fault rows | 25,200 |
| Service | SIMS events, double-logged on repowered units | 12,246 |
| Real | one per machine + failure mode + window | 12,000 |

No team is wrong for its own purpose. The problem is the shared name.

### D2. Detection
- **When building:** extraction groups same-name candidates across views and shows each formula side by side. Same name with different formulas becomes a review item.
- **After a change:** governed nodes are linked to each team's view member, so a view edit flags the steward.
- **From usage:** the Cortex Sense build report lists conflicting definitions it found.

### D3. One concept or several? (decision guide)

| Question | If yes | Pattern | CAT example |
|---|---|---|---|
| Same meaning, different name? | Merge | One node + synonyms, representations to every view | "machines affected", "fleet with faults" → Machine |
| Same concept narrowed by window, segment or source? | Keep both, link | HAS_VARIANT | Quality Event HAS_VARIANT "warranty-detected failures" |
| Different kind that rolls up? | Hierarchy | IS_A | Warranty Claim / Service Event / Telematics Fault IS_A Quality Event |
| Legitimately different metric for a different purpose? | Separate, distinct names | Two nodes + "when to use" in each description | Warranty Cost to CAT (paid, STD) vs Dealer Claim Amount (requested) |
| Same name, different meaning in different business areas? | Separate domains | Domains or subdomains, linked by RELATED_TO / EQUIVALENT_TO | "Quality" in Customer Quality vs Supplier Quality |
| Different answers because a rule is missing? | Write the rule once | POLICY + APPLIES_TO | Dedup Rule APPLIES_TO Quality Event fixes all three views |

Rule of thumb: fix the cause, not the symptom. Most disagreements are an unwritten grain, identity or population rule. A view's filter only applies inside that view; an ontology policy applies everywhere.

### D4. One node, many representations

```
                ┌──── WARRANTY_SV.warranty_cost        (team version)
Warranty Cost ──┼──── RAW_WARRANTY_CLAIM.TOTAL_PAID    (governed column)
   to CAT       └──── governed formula / view          (canonical)
        ▲
Warranty Cost Population Rule ──APPLIES_TO──┘
```

The node owns the meaning: definition, formula, exclusions, owner. Representations point at every place the data lives, including each team's view. Teams keep their views; the ontology records how each relates to the canonical definition.

Agent behavior: "Warranty cost to CAT is $67.7M. The Warranty team's view shows $220.6M because it counts every claim revision and includes EPP/CVA coverage."

### D5. Should this be solved by business policy ("which metric is used when")?

**Partly, and it should be stated that way.**

1. **The decision is business, not technical.** Which definition is canonical, and when a team's variant is acceptable, is decided by the people accountable for the number: the domain steward, or a metric council for cross-domain metrics. Snowflake doesn't choose the winner.
2. **The ontology is where that decision lives and gets enforced.** Without it, the policy sits in a wiki and every agent and view interprets it differently. With it, the decision becomes:
   - a **METRIC node** with the canonical formula and exclusions
   - a **POLICY node** with APPLIES_TO edges stating the rule, for example: "Warranty Cost to CAT = TOTAL_PAID, STD coverage, final revision; use Dealer Claim Amount only for dealer reimbursement analysis"
   - **representations** to each team's version, so the difference is explained, not hidden
   - a **scope rule** for exceptions: an explicit user request overrides population defaults; identity and dedup rules always apply
3. **Not every conflict needs a policy.**
   - A **naming collision** (two things, one name): rename or split. No policy needed.
   - **Synonyms** (one thing, two names): merge with synonyms. No policy needed.
   - **Purpose-specific variants:** keep both, but each needs a "use when" statement. That statement is the light business policy.
   - **Rule gaps** (grain, identity, population): need an explicit POLICY. That's where the accuracy gains come from.
4. **Operating model to propose to CAT:**
   - Each domain names a steward (MODIFY).
   - Cross-domain metrics such as Machine, Customer and Total Exposure go to an enterprise data architecture owner (Paul Klaus's team), with sign-off from both domain stewards.
   - Conflicts surface automatically (extraction, drift, Sense report) as drafts or edit cards, and stewards resolve them in the review queue instead of in meetings.

One-liner for the slide: **the business decides which number is right and when; the ontology makes that decision explicit, versioned, and applied by every agent.**

### D6. Likely follow-up questions

| Question | Answer |
|---|---|
| Do teams have to rebuild their semantic views? | No. Views stay. The ontology links to them and supplies the governed meaning and rules on top. |
| What if two stewards disagree? | The node or edit stays a draft until approved. Cross-domain links need permission on both endpoints, so both stewards have to act. |
| Can a team keep its own definition? | Yes, as a separate node or a HAS_VARIANT with a "use when" description. Agents then pick based on the question and say which one they used. |
| How do we know which definition the agent used? | The agent answers through Sense with the governed context, so it can cite the node and the policy. Node history shows when the definition changed and who approved it. |
| Does this lock us into Snowflake? | Domains export through OSI, and the SQL API serves external agents (LangGraph, Bedrock) through MCP. |

## E. Connecting Alation (no Horizon connector today)

**Position:** keep Alation as the place stewards already write glossary terms. Treat Snowflake's Business Ontology as the governed layer that agents run against, and sync one way from Alation into the ontology through Alation's REST API. Don't try to keep two masters in sync both ways.

| Step | How |
|---|---|
| 1. Pull | Alation REST API: `GET /integration/v2/term/` for glossary terms and `/integration/v2/custom_field_value/` for stewards and status. Filter to the Customer Quality glossary. |
| 2. Map | Alation term → ontology node (TERM, METRIC or POLICY by template); description → description; synonyms → synonyms; the steward goes in the reviewer note. Alation's object links to Snowflake tables and columns become representations (associations). |
| 3. Land | Write the export as a markdown or CSV file to a stage (for example `@CAT_CQ_DEMO.DOCS.ONTOLOGY_SRC/alation/`), then run the business-ontology import. Imported terms arrive as **drafts or edit cards**, so a Snowflake steward still approves them. |
| 4. Schedule | A Snowflake task or automation runs the pull nightly. Changed terms become edit cards and new terms become drafts; nothing goes live without approval. |
| 5. Serve | Agents and Cortex Sense read the approved ontology. Alation users keep their UI. |

**Rules for the bridge:**
- **One owner per definition.** If a term exists in both systems, Alation wins for the business description and Snowflake wins for formulas and bindings.
- **Never auto-approve.** The approval step in Snowflake is the governance checkpoint that agents rely on.
- **Credentials:** keep the Alation API token in a Snowflake SECRET with an external access integration that allows only the Alation host.

**Likely questions:**
- "Will there be a native connector?" There is none today. Horizon Context connectors cover BI tools and databases, not catalogs. The REST bridge is the supported pattern, so don't promise a date.
- "Can we push back to Alation?" Yes, lightly. Write approved descriptions back as Snowflake COMMENTs, and Alation's normal crawl picks them up (the "sync back" step on the deck). Avoid writing glossary terms back into Alation through its API until ownership per term is agreed.


## F. Demo login (CAT_CQ_DEMO_USER)

- **Why a separate user:** `HMASSA` has `DEFAULT_SECONDARY_ROLES = ["ALL"]`. In Snowsight, every other role you hold stays active alongside CAT_CQ_DEMO_ROLE, so other demos' ontology domains appear.
- **The demo user:** `CAT_CQ_DEMO_USER` has only CAT_CQ_DEMO_ROLE, secondary roles off, and warehouse CAT_CQ_WH. DDL: `sql/08_demo_user.sql`.
- **Setting the password:** run this once as ACCOUNTADMIN: `ALTER USER CAT_CQ_DEMO_USER SET PASSWORD = '<choose>' MUST_CHANGE_PASSWORD = FALSE;`. Enroll MFA if Snowsight prompts you.

## G. Final deck and morning-of checklist (Nov 20, 2026)

- **Deck (Nimbus/Cisco template):** https://docs.google.com/presentation/d/1MT57BOz8lWXVyvTiyIFfrueAfbEl7fZANd2LXJRjQdU/edit
- **Live ontology step:** run the CoCo prompt in §5.0 (Field Campaign addendum → Customer Quality). It was rehearsed on Nov 19 and takes the ontology from 49 to 52 nodes. Reset afterwards with `sql/10_revert_field_campaign.sql`.
- **Live Sense step:** run `sql/cat_cortex_sense_build.sql` top to bottom as CAT_CQ_DEMO_ROLE. Step 5 deletes the throwaway context.
- **Before/after:** ask Q2, Q1, Q6, Q9, Q10, then Q21–Q23 (supplier), and show the results slide.
- **Login:** use `CAT_CQ_DEMO_USER`, not HMASSA. HMASSA has all secondary roles on, so other demos' domains show up.

## Appendix H — "Which failure count?" (added Nov 19)

The "Where you are" slide is backed by the ontology. In **Customer Quality**:
- Team-metric nodes, each linked to the exact view metric: **Claim Record Count** (WARRANTY_SV failure_count / claim_count), **Fault-Day Count** (TELEMATICS_SV failures), **Service Job Count** (SERVICE_SV service_events), **Engine Serial Count** (SERVICE_SV machines_affected), **Dealer Customer Code Count** (SERVICE_SV customers_affected).
- **Failure Count** (governed) → CQ_GOVERNED_SV events.quality_events. Quality Event Dedup Rule APPLIES_TO it.
- **Failure Count Usage** (policy) APPLIES_TO all six: when each count is the right one.

Show it in Snowsight: Catalog → Business Ontology → Customer Quality → Failure Count Usage (graph view).
Live question (eval Q26): *"The warranty team's semantic view reports 383 hydraulic hose rupture failures on the 797F. Is that the right failure count?"*
Before: "Yes, 383 … or 572 from telematics." After / Sense: "No — 298; 383 counts claim revisions." (run r10: before 0/1, after 1/1, sense 1/1)

Ontology totals now: **49 nodes · 76 edges · 75 links** (live step 49 → 52).

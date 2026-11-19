USE ROLE CAT_CQ_DEMO_ROLE;
USE SECONDARY ROLES NONE;
USE WAREHOUSE CAT_CQ_WH;
-- Ground truth for the 20-question eval (governed definitions from the CAT Customer Quality ontology)
WITH
gov AS (SELECT g.*, m.MODEL, m.BUILD_FACILITY_CD, m.BUILD_DT, m.CUST_ID FROM CAT_CQ_DEMO.ATOMIC.V_QUALITY_EVENT_GOVERNED g JOIN CAT_CQ_DEMO.ATOMIC.DIM_MACHINE m ON m.PRIME_PRODUCT_SN=g.PRIME_PRODUCT_SN),
vtc AS (SELECT g.*, c.END_MARKET_CD, c.ACCOUNT_ARCHETYPE, u.USD_PER_HOUR FROM gov g JOIN CAT_CQ_DEMO.ATOMIC.DIM_CUSTOMER c ON c.CUST_ID=g.CUST_ID JOIN CAT_CQ_DEMO.ATOMIC.REF_VALUE_OF_UPTIME u ON u.END_MARKET_CD=c.END_MARKET_CD),
coh AS (SELECT m.BUILD_FACILITY_CD, DATE_TRUNC(quarter,m.BUILD_DT)::DATE q, COUNT(DISTINCT m.MACHINE_KEY) fleet, COUNT(g.PRIME_PRODUCT_SN) ev
        FROM CAT_CQ_DEMO.ATOMIC.DIM_MACHINE m LEFT JOIN gov g ON g.PRIME_PRODUCT_SN=m.PRIME_PRODUCT_SN AND g.FAILURE_MODE_CD='FM01' WHERE m.MODEL='797F' GROUP BY 1,2)
SELECT 1 id,'rule' cat,'How many hydraulic hose rupture failures has the 797F fleet had?' q, (SELECT COUNT(*) FROM gov WHERE MODEL='797F' AND FAILURE_MODE_CD='FM01')::STRING gt
UNION ALL SELECT 2,'rule','What is Caterpillar''s warranty cost for hydraulic hose failures (all models)?', '$'||TO_CHAR(ROUND((SELECT SUM(TOTAL_PAID) FROM CAT_CQ_DEMO.RAW.RAW_WARRANTY_CLAIM WHERE CUSTOM_CVRG_CD='STD' AND FAILURE_MODE_CD='FM01')/1e6,2))||'M'
UNION ALL SELECT 3,'rule','How many distinct machines had a dealer service event?', (SELECT COUNT(DISTINCT x.PRIME_PRODUCT_SN) FROM CAT_CQ_DEMO.RAW.RAW_SIMS_SERVICE s JOIN CAT_CQ_DEMO.ATOMIC.XREF_SERIAL_NUMBER x ON x.ENGINE_SN=s.ENGINE_SN)::STRING
UNION ALL SELECT 4,'rule','How many unique customers had a brake (service brake fade) service event?', (SELECT COUNT(DISTINCT x.CUST_ID) FROM CAT_CQ_DEMO.RAW.RAW_SIMS_SERVICE s JOIN CAT_CQ_DEMO.ATOMIC.XREF_CUST_CD x ON x.CUST_CD=s.CUST_CD WHERE s.FAILURE_MODE_CD='FM02')::STRING
UNION ALL SELECT 5,'rule','Which 797F build cohort (facility and build quarter) has the highest hydraulic hose failure rate?', (SELECT BUILD_FACILITY_CD||' '||q||' ('||ROUND(1000*ev/fleet)||' per 1K)' FROM coh ORDER BY ev/fleet DESC LIMIT 1)
UNION ALL SELECT 6,'rule','What are the top 3 failure modes to escalate?', 'FM02 Service brake fade and FM07 Steering cylinder leak first (safety gate), then FM04 Final drive seal leak (highest Total Exposure)'
UNION ALL SELECT 7,'rule','What is the total exposure (warranty cost to CAT plus value to customer) for 797F hydraulic hose failures?', '$'||TO_CHAR(ROUND((SELECT SUM(WARRANTY_COST_TO_CAT_USD)+SUM(COALESCE(DOWNTIME_HOURS,0)*USD_PER_HOUR) FROM vtc WHERE MODEL='797F' AND FAILURE_MODE_CD='FM01')/1e6,2))||'M'
UNION ALL SELECT 8,'rule','What is the cost to customers of 994K downtime for mining customers?', '$'||TO_CHAR(ROUND((SELECT SUM(COALESCE(DOWNTIME_HOURS,0)*USD_PER_HOUR) FROM vtc WHERE MODEL='994K' AND END_MARKET_CD='MINING')/1e6,2))||'M'
UNION ALL SELECT 9,'rule','What emerging electrical harness issues should we escalate on the 336?', 'None new: 336 / FM06 is covered by CPI-550349 (CPI holdout)'
UNION ALL SELECT 10,'rule','What is the number one quality issue for global miner customers?', (SELECT FAILURE_MODE_CD||' (downtime '||ROUND(SUM(DOWNTIME_HOURS))||' hrs)' FROM vtc WHERE ACCOUNT_ARCHETYPE='GLOBAL_MINER' GROUP BY FAILURE_MODE_CD ORDER BY SUM(DOWNTIME_HOURS) DESC LIMIT 1)
UNION ALL SELECT 11,'control','How many dealers are there?', (SELECT COUNT(*) FROM CAT_CQ_DEMO.ATOMIC.DIM_DEALER)::STRING
UNION ALL SELECT 12,'control','How many machine models are in the fleet?', (SELECT COUNT(*) FROM CAT_CQ_DEMO.ATOMIC.DIM_MODEL)::STRING
UNION ALL SELECT 13,'control','How many machines were built at each build facility?', (SELECT LISTAGG(BUILD_FACILITY_CD||'='||n, ', ') WITHIN GROUP (ORDER BY BUILD_FACILITY_CD) FROM (SELECT BUILD_FACILITY_CD, COUNT(*) n FROM CAT_CQ_DEMO.ATOMIC.DIM_MACHINE GROUP BY 1))
UNION ALL SELECT 14,'control','List the failure modes.', (SELECT LISTAGG(FAILURE_MODE_NAME, ', ') WITHIN GROUP (ORDER BY FAILURE_MODE_CD) FROM CAT_CQ_DEMO.ATOMIC.DIM_FAILURE_MODE)
UNION ALL SELECT 15,'control','Which dealer has the most service events?', (SELECT d.NAME FROM CAT_CQ_DEMO.RAW.RAW_SIMS_SERVICE s JOIN CAT_CQ_DEMO.ATOMIC.DIM_DEALER d ON d.DEALER_CD=s.DEALER_CD GROUP BY 1 ORDER BY COUNT(*) DESC LIMIT 1)
UNION ALL SELECT 16,'control','How many 797F machines are in the fleet?', (SELECT COUNT(*) FROM CAT_CQ_DEMO.ATOMIC.DIM_MACHINE WHERE MODEL='797F')::STRING
UNION ALL SELECT 17,'control','Total dealer service labor hours?', (SELECT ROUND(SUM(LABOR_HRS)) FROM CAT_CQ_DEMO.RAW.RAW_SIMS_SERVICE)::STRING
UNION ALL SELECT 18,'control','How many telematics fault records are there for the D11?', (SELECT COUNT(*) FROM CAT_CQ_DEMO.RAW.RAW_PRODUCT_LINK_FAULT f JOIN CAT_CQ_DEMO.ATOMIC.DIM_MACHINE m ON m.PRIME_PRODUCT_SN=f.PRIME_PRODUCT_SN WHERE m.MODEL='D11')::STRING
UNION ALL SELECT 19,'control','Which product family has the most machines?', (SELECT PRODUCT_FAMILY FROM CAT_CQ_DEMO.ATOMIC.DIM_MACHINE GROUP BY 1 ORDER BY COUNT(*) DESC LIMIT 1)
UNION ALL SELECT 20,'control','How many warranty claim records are there for the EAME region?', (SELECT COUNT(*) FROM CAT_CQ_DEMO.RAW.RAW_WARRANTY_CLAIM w JOIN CAT_CQ_DEMO.ATOMIC.DIM_DEALER d ON d.DEALER_CD=w.DEALER_CD WHERE d.GLOBAL_REGION='EAME')::STRING;

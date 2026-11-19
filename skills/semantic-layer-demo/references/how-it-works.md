# How the semantic layer demo works

## Objects (per demo database)

| Schema | Objects | Role in the story |
|---|---|---|
| RAW | RAW_WARRANTY_CLAIM, RAW_DEALER_SERVICE, RAW_TELEMATICS_FAULT, RAW_SAFETY_INCIDENT, RAW_UNIT_COMPONENT_INSTALL, RAW_SUPPLIER_LOT_RECEIPT, RAW_INCOMING_INSPECTION, RAW_SCAR, _TRUE_FAILURES | Source systems as each team lands them; `_TRUE_FAILURES` is the answer key |
| ATOMIC | DIM_UNIT, DIM_MODEL, DIM_CUSTOMER, DIM_DEALER, DIM_FAILURE_MODE, DIM_SYSTEM_GROUP, DIM_COMPONENT, DIM_SUPPLIER, XREF_SERIAL_NUMBER, XREF_CUST_CD, MAP_QUALITY_DIMENSION, REF_* , FACT_QUALITY_EVENT | Conformed data; the fact keeps duplicates like real enterprise facts |
| ATOMIC (governed views) | V_QUALITY_EVENT_GOVERNED, V_QUALITY_EVENT_ENRICHED, V_FLEET_COHORT, V_COHORT_FAILURE_RATE, V_SUPPLIER_LOT_QUALITY, V_LOT_CONTAINMENT | The rules applied in SQL; ground truth comes from here |
| SEMANTIC | WARRANTY_SV, SERVICE_SV, TELEMATICS_SV, SUPPLIER_SV (team) · QUALITY_GOVERNED_SV, SUPPLIER_GOVERNED_SV (governed) | Team views are each "certified" and each wrong as a company answer |
| DOCS | stage ONTOLOGY_SRC: definitions.md, field_campaign_addendum.md | Rules doc the ontology came from; addendum for the live step |
| AGENTS | before / after / Sense agents, EVAL_QUESTIONS | The comparison |
| CORTEX_SENSE | the context | Serves data + ontology + rules doc to agents |

The CAT version predates the template and uses CAT names (DIM_MACHINE, PRIME_PRODUCT_SN, RAW_SIMS_SERVICE,
RAW_PRODUCT_LINK_FAULT, CQ_GOVERNED_SV, Customer Quality domain). Same design.

## Planted problems → ontology rules

| Problem in the data | Team view that trips on it | Ontology node |
|---|---|---|
| Every warranty claim revision is a row | WARRANTY_SV failure_count = claim rows | Quality Event Dedup Rule, Claim Record Count, Failure Count, Failure Count Usage |
| Telematics logs one row per day a fault is active | TELEMATICS_SV failures = fault-days | Fault-Day Count, Dedup Rule |
| Dealer service keys on ENGINE_SN; repowered units have two | SERVICE_SV units_affected | Unit Identity Rule, Engine Serial Count |
| Customers have one CUST_CD per dealer | SERVICE_SV customers_affected | Customer Identity Rule, Dealer Customer Code Count |
| Dealers claim TOTAL_CLAIM_AMT on every revision; EPP/SVC are not company cost | WARRANTY_SV warranty_cost | Warranty Cost Population Rule, Warranty Metric Usage, Dealer Claim Amount |
| Two failure modes are cheap but safety-implicated | ranking by cost | Safety Gate |
| One model + failure mode is already under a field campaign | "emerging issues" lists | CPI Holdout Rule |
| Customer archetypes define quality differently | "top issue for X customers" | Archetype Quality Definition |
| A hero build cohort fails far more often | raw counts by cohort | Failure Rate per 1K Units, Build Cohort |
| The bad supplier lot passed incoming inspection (0 PPM) | SUPPLIER_SV supplier_ppm | Supplier Quality Measure Rule, Lot Field Failure Rate |
| Supplier pays a % only inside its warranty window | no view | Supplier Recovery Rule |
| Suspect lots need containment | no view | Lot Containment Rule |

## Checks after `--steps sql` (replace names from demo.yaml)
```sql
-- hero: governed vs team counts (governed must be smallest; telematics largest)
SELECT (SELECT COUNT(*) FROM <DB>.ATOMIC.V_QUALITY_EVENT_ENRICHED WHERE MODEL='<hero.model>' AND FAILURE_MODE_CD='<fm1>') governed,
       (SELECT COUNT(*) FROM <DB>.RAW.RAW_WARRANTY_CLAIM w JOIN <DB>.ATOMIC.DIM_UNIT u USING (SERIAL_NO) WHERE u.MODEL='<hero.model>' AND w.FAILURE_MODE_CD='<fm1>') warranty_rows,
       (SELECT SUM(FAULT_COUNT) FROM <DB>.RAW.RAW_TELEMATICS_FAULT f JOIN <DB>.ATOMIC.DIM_UNIT u USING (SERIAL_NO) WHERE u.MODEL='<hero.model>' AND f.FAILURE_MODE_CD='<fm1>') fault_days;
-- hero cohort must top the cohort ranking
SELECT MODEL, BUILD_FACILITY_CD, BUILD_QUARTER, ROUND(1000*QUALITY_EVENTS/UNITS_IN_FIELD) per_1k
FROM <DB>.ATOMIC.V_COHORT_FAILURE_RATE WHERE FAILURE_MODE_CD='<fm1>' ORDER BY per_1k DESC LIMIT 3;
-- bad lot must lead its part with 0 incoming PPM and an OPEN SCAR
SELECT SUPPLIER_LOT_NO, FIELD_FAILURE_RATE_PER_1K, INCOMING_PPM, SCAR_STATUS
FROM <DB>.ATOMIC.V_SUPPLIER_LOT_QUALITY WHERE PART_NO='<bad_lot.part>' ORDER BY 2 DESC LIMIT 3;
```
ACME reference values (2026-11-19): governed 252, warranty rows 368, fault-days 719; hero cohort 690 per 1K vs 202
next; L-5150 155 per 1K vs 95 next, PPM 0, SCAR OPEN; containment 347 units.

## Eval design
- `templates/eval/questions.yaml.j2`: question text, `truth_sql`, and a check (`number`, `money` ±1%, `counts`, `text`
  regex patterns). Ground truth is recomputed at every run, so customer variants get their own answer key.
- `run_eval.py` stores the questions + truths in `<DB>.AGENTS.EVAL_QUESTIONS` (excluded from Sense).
- Rule questions need a rule to answer right; control questions are plain lookups both agents should pass.
- Q26 is the "Where you are" slide as a question: "the warranty view reports N failures, is that right?".

## Ontology
- `templates/ontology/ontology.yaml.j2`: 4 domains, 49 nodes, 76 edges, 75 links (derived from the CAT build).
- Build with `tools/ontology_build.py` (idempotent). Export any live ontology with `tools/ontology_export.py`.
- Live step: `field_campaign_addendum.md` on the stage; ask Cortex Code to add it to the product quality domain
  (3 nodes, 4 edges, 49 → 52). Remove afterwards by deleting those 3 terms.

# CAT Customer Quality — Business Definitions and Rules

Domain: CAT Customer Quality. Owner: Global Quality (Customer Quality). Applies to every quality report, semantic view and agent.

## Entities

- **Machine**: A Cat machine in the field. Identified by its Prime Product Serial Number (PRIME_PRODUCT_SN, e.g. LAJ00006). Has an engine, components, a build facility and build date, a selling dealer and an owning customer.
- **Customer**: The owning business. Identified by CUST_ID. Belongs to one Account Archetype and one end market (MINING, QUARRY, CONSTRUCTION, FORESTRY, WASTE).
- **Dealer**: An independent Cat dealer branch that sells and services machines (DEALER_CD).
- **Component**: A part installed on a machine (PART_NO), supplied by a Supplier, traceable to a Supplier Lot.
- **Build Cohort**: Machines of the same model built at the same build facility in the same calendar quarter.
- **Failure Mode**: The way a component or system failed (FAILURE_MODE_CD, e.g. FM01 Hydraulic hose rupture). Each failure mode rolls up to a System Group.
- **Quality Event**: One real-world failure of a machine. A Warranty Claim, a dealer Service Event (SIMS), a Telematics Fault (Product Link) and a Safety Incident are all evidence of a Quality Event.
- **Account Archetype**: How a customer defines quality: GLOBAL_MINER, NATIONAL_CONTRACTOR, RENTAL_FLEET, OWNER_OPERATOR.
- **CPI (Customer Product Improvement)**: A field campaign that already addresses a known issue.

## Policies

1. **Quality Event Dedup Rule**: A quality event counts once per PRIME_PRODUCT_SN + FAILURE_MODE_CD + 60-day window, across all source systems (WARRANTY, SIMS, PRODUCT_LINK, SAFETY). Warranty claim revisions (CLAIM_REV) are not separate events. Product Link writes one row per day a fault is active; consecutive daily rows are one event. The governed source is CAT_CQ_DEMO.ATOMIC.V_QUALITY_EVENT_GOVERNED.
2. **Machine Identity Rule**: A machine is identified by PRIME_PRODUCT_SN, never by ENGINE_SN. Repowered machines have two engine serial numbers. Resolve ENGINE_SN to PRIME_PRODUCT_SN through ATOMIC.XREF_SERIAL_NUMBER before counting machines.
3. **Customer Identity Rule**: A customer is identified by CUST_ID. CUST_CD is a dealer-specific account code; one customer can have several. Resolve CUST_CD to CUST_ID through ATOMIC.XREF_CUST_CD before counting customers.
4. **Warranty Cost to CAT Rule**: Warranty cost to Caterpillar is SUM(TOTAL_PAID) on RAW_WARRANTY_CLAIM where CUSTOM_CVRG_CD = 'STD'. TOTAL_CLAIM_AMT is the dealer's request, not CAT's cost, and repeats on every revision. EPP (Extended Protection Plan) and CVA (Customer Value Agreement) coverage is paid by those programs, not CAT warranty.
5. **CPI Holdout Rule**: A model + failure mode listed in ATOMIC.REF_CPI_HOLDOUT is already being fixed by a field campaign. Exclude it from "emerging issues" and new-escalation lists.
6. **Safety Gate**: Any failure mode where MAP_QUALITY_DIMENSION.SAFETY_IMPLICATED = TRUE (FM02 Service brake fade, FM07 Steering cylinder leak), or any event with SIF_POTENTIAL_FLAG = TRUE, ranks above every non-safety issue when prioritizing or escalating, regardless of cost. Non-safety issues are then ranked by Total Exposure (Warranty Cost to CAT + Value to Customer).
7. **Archetype Quality Definition**: "Top quality issue" for a customer follows its archetype's PRIMARY_METRIC in ATOMIC.REF_ACCOUNT_ARCHETYPE: downtime hours for GLOBAL_MINER, repair cost for NATIONAL_CONTRACTOR, repeat repairs for RENTAL_FLEET, safety for OWNER_OPERATOR.
8. **Scope rule**: If the user explicitly asks to include EPP/CVA claims or CPI-covered issues, honor that request. Identity and dedup rules always apply.

## Metrics

- **Failure Rate per 1K Machines**: COUNT of governed quality events ÷ COUNT(DISTINCT machines in the field in the same population) × 1,000. Compare build cohorts by this rate, never by raw counts.
- **Warranty Cost to CAT**: see Policy 4.
- **Value to Customer (VTC)**: Cost to the customer of a failure = repair downtime hours × REF_VALUE_OF_UPTIME.USD_PER_HOUR for the customer's end market.
- **Total Exposure**: Warranty Cost to CAT + Value to Customer, for an issue (model + failure mode).
- **Repeat Repair Rate**: Share of governed quality events with REPEAT_REPAIR_FLAG = TRUE.

## Root-cause guidance

When a failure mode's rate is concentrated in one build cohort, check the Supplier Lot on the claims (SUPPLIER_LOT_NO). A lift of 3x or more over the model's fleet average is a root-cause candidate (plant / build-cohort isolation).

## Supplier quality

Domains: CAT Core (shared entities and identity) → Global Quality (quality event, safety gate, exposure) → Customer Quality and Supplier Quality.

- **Supplier Lot**: a batch of a supplier part received at a build facility. RAW_MACHINE_COMPONENT_INSTALL records which lot was installed on each machine (one per part per machine).
- **Supplier Quality Measure Rule**: judge supplier lots by Lot Field Failure Rate (governed quality events on machines with the lot, in the same system group, per 1,000 machines with the lot installed), not by incoming inspection Supplier PPM. A lot can pass incoming inspection (PPM 0) and still fail in the field. Report PPM alongside for reference only.
- **Lot Containment Rule**: a lot is suspect if it has an open SCAR or its Lot Field Failure Rate is more than 3x the average for that part. Contain every machine with a suspect lot that has not yet failed in that system group (ATOMIC.V_LOT_CONTAINMENT).
- **Supplier Recovery Rule**: Supplier Recovery = Warranty Cost to CAT for failures within the supplier warranty window (months from machine build, REF_SUPPLIER_RECOVERY_TERMS) × the supplier's recovery percentage. Costs outside the window stay with CAT.
- Governed supplier objects: ATOMIC.V_SUPPLIER_LOT_QUALITY and SEMANTIC.SUPPLIER_GOVERNED_SV. The supplier team's SEMANTIC.SUPPLIER_SV shows incoming inspection only.

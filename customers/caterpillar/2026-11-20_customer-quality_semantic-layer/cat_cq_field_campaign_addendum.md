# CAT Customer Quality — Field Campaign Addendum

Adds field campaign concepts to the Customer Quality domain (CAT Core.Global Quality.Customer Quality). The relationships reach across domains: Total Exposure lives in Global Quality, and Failure Mode lives in CAT Core.

- **Field Campaign** (ENTITY): A Caterpillar-initiated program to inspect, repair or retrofit a defined population of machines for a known issue (model + failure mode + serial range). A CPI is one kind of field campaign.
- **Campaign Coverage** (POLICY): A machine is covered by a field campaign when its model and build date fall within the campaign's population. Quality events on covered machines for the campaign's failure mode are campaign events, not new warranty events, and are excluded from emerging-issue detection.
- **Campaign Exposure** (METRIC): Estimated cost to complete a field campaign = machines in the campaign population not yet remediated × average remediation cost (parts + labor). Campaign Exposure adds to Total Exposure for the issue.

Relationships:
- CPI IS_A Field Campaign
- Campaign Coverage APPLIES_TO Field Campaign
- Campaign Exposure DERIVES Total Exposure (Global Quality)
- Field Campaign RELATED_TO Failure Mode (CAT Core)

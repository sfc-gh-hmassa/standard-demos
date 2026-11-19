-- Reset after the live Field Campaign step (run as CAT_CQ_DEMO_ROLE). Removes the 3 addendum nodes and their edges.
-- Uses names, so it works whatever IDs the live run created.
SELECT SYSTEM$DELETE_ONTOLOGY_RELATIONSHIP('CAT Core.Global Quality.Customer Quality.CPI','CAT Core.Global Quality.Customer Quality.Field Campaign');
SELECT SYSTEM$DELETE_ONTOLOGY_RELATIONSHIP('CAT Core.Global Quality.Customer Quality.Campaign Coverage','CAT Core.Global Quality.Customer Quality.Field Campaign');
SELECT SYSTEM$DELETE_ONTOLOGY_RELATIONSHIP('CAT Core.Global Quality.Customer Quality.Campaign Exposure','CAT Core.Global Quality.Total Exposure');
SELECT SYSTEM$DELETE_ONTOLOGY_RELATIONSHIP('CAT Core.Global Quality.Customer Quality.Field Campaign','CAT Core.Failure Mode');
SELECT SYSTEM$UPDATE_ONTOLOGY_TERM('CAT Core.Global Quality.Customer Quality.Field Campaign', '{"status":"DELETED"}');
SELECT SYSTEM$UPDATE_ONTOLOGY_TERM('CAT Core.Global Quality.Customer Quality.Campaign Coverage', '{"status":"DELETED"}');
SELECT SYSTEM$UPDATE_ONTOLOGY_TERM('CAT Core.Global Quality.Customer Quality.Campaign Exposure', '{"status":"DELETED"}');
SELECT SYSTEM$GET_ONTOLOGY_SUMMARY();  -- expect 49 terms, 76 relationships

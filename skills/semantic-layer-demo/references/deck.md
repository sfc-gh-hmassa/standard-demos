# Deck

Reference deck (CAT version, final): https://docs.google.com/presentation/d/1MT57BOz8lWXVyvTiyIFfrueAfbEl7fZANd2LXJRjQdU
Flow source: the "Business Ontology & AI Context" deck (goal → struggles → three capabilities → Horizon Context →
enrichment: semantic views then ontology across the data landscape → Sense → proof).

## Main flow (26 slides in the CAT version)
1. Title · what you want · AI struggles with enterprise context · three problems → three capabilities
2. Horizon Context (collect) · metadata connectors · Alation (if the customer uses it)
3. Semantic views · **Where you are: one question, three answers** (team numbers vs governed)
4. Ontology: from how data is stored to what it means · shared meaning across agents (real agent names) ·
   four domains with owners and node counts · building it with Cortex Code · rules beyond the semantic view ·
   live extension (N → N+3 nodes)
5. Cortex Sense · live Sense worksheet · the demo: same agent before and after
6. Proof: accuracy and tool calls (from SCORECARD.md) · why the ontology fixed it · pilot · thank you
7. Appendix (hide or keep after "Thank you")

## Customizing
- Copy the reference deck (Drive `copy_file`), then change text with `replaceAllText` scoped by `pageObjectIds`, so
  the template styling stays. Reorder one slide per `updateSlidesPosition` request.
- Numbers to refresh from the deployed demo: the "Where you are" cards (warranty rows, fault-days, governed),
  ontology totals (nodes / edges / links, per-domain node counts), live step N → N+3, scorecard percentages and
  tool-call averages, question count.
- Audit: every agent, view, node and link named on a slide must exist. Render thumbnails (`get_page_thumbnail`) and
  look at each changed slide for overflow.

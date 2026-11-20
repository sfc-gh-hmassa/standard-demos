# Deck

**Standard deck (ACME, start every customer deck from this):** https://docs.google.com/presentation/d/1uS6crH7d5sge6PQsIEh_HoqCiNlPKLK2OTtjfHwvTGE
Slide flow, optional slides and every customer-specific fact with its source: `standard/semantic-layer/deck/deck.yaml`.
Example customer version (CAT, delivered 2026-11-20; do not copy it): https://docs.google.com/presentation/d/1MT57BOz8lWXVyvTiyIFfrueAfbEl7fZANd2LXJRjQdU
Flow source: the "Business Ontology & AI Context" deck (goal → struggles → three capabilities → Horizon Context →
enrichment: semantic views then ontology across the data landscape → Sense → proof).

## Main flow (24 core + 2 optional + appendix; see deck.yaml)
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
- Copy the **ACME standard deck** (Drive `copy_file`) into the customer's folder, then change text with `replaceAllText` scoped by `pageObjectIds`, so
  the template styling stays. Reorder one slide per `updateSlidesPosition` request.
- Recompute every entry in `deck.yaml` `facts` from the customer's deployed demo (never reuse ACME's values). Numbers to refresh: the "Where you are" cards (warranty rows, fault-days, governed),
  ontology totals (nodes / edges / links, per-domain node counts), live step N → N+3, scorecard percentages and
  tool-call averages, question count.
- Audit: every agent, view, node and link named on a slide must exist. Render thumbnails (`get_page_thumbnail`) and
  look at each changed slide for overflow.
- Proof slide bars are drawn shapes: rescale with `updatePageElementTransform` (widths in `deck.yaml` `proof_bars`) and move each value label to the bar end.
- If the customer has a different agent line-up than before / after / sense, delete or relabel the matching rows rather than leaving unverified numbers.
- Optional slides (`cat_alation`, `cat_pilot`): delete them when they don't apply.

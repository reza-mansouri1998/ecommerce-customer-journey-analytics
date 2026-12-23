# Business Findings

## Acquisition Channel Performance

The overall observed session purchase conversion rate was 1.35%, based on 4,848 purchasing sessions out of 360,129 identifiable sessions.

| Recorded acquisition category | Sessions | Purchasing sessions | Purchase rate |
|---|---:|---:|---:|
| Unknown or masked | 119,526 | 1,781 | 1.49% |
| Google organic | 112,678 | 1,250 | 1.11% |
| Direct | 83,459 | 1,079 | 1.29% |
| Store-domain referral | 28,849 | 585 | 2.03% |
| Google CPC | 15,617 | 153 | 0.98% |

### Key Observations

- Google organic is the largest identifiable source-and-medium category, but its purchase conversion rate is below the overall benchmark.
- Store-domain referral has the highest observed purchase rate among identified acquisition categories. Its attribution context requires further investigation.
- Google CPC has the lowest observed purchase rate. Advertising profitability cannot be evaluated without marketing costs and reliable attribution.
- Unknown or masked acquisition records account for 33.19% of sessions and 36.74% of purchasing sessions.

### Device Performance

| Device | Sessions | Purchasing sessions | Purchase rate |
|---|---:|---:|---:|
| Desktop | 208,942 | 2,749 | 1.32% |
| Mobile | 143,185 | 1,995 | 1.39% |
| Tablet | 8,002 | 104 | 1.30% |

Desktop represents the largest traffic volume, while mobile has a slightly higher observed purchase conversion rate.

These findings are descriptive associations. They do not establish causal marketing effectiveness, and the recorded traffic-source fields represent original user acquisition rather than verified individual session attribution.



Across visitor IDs, 20,224 (7.49%) had more than one usable acquisition pair in different observed sessions; those visitors account for 74,439 sessions (20.67%). This does not imply each of those sessions is incorrect. Another coverage diagnostic found 27,810 visitor IDs with both usable and unknown/masked sessions (these groups can overlap). Retain the recorded session classification; do not infer a single lifetime source, reassign unknown values, or treat recorded acquisition as verified session attribution.

## Customer Behavior and Segmentation

| Visitor segment | Sessions | Product-view sessions | Purchasing sessions | Session purchase rate | Strict view-to-purchase rate |
|---|---:|---:|---:|---:|---:|
| First observed | 270,154 | 55,414 | 2,090 | 0.77% | 2.17% |
| Returning | 89,975 | 21,606 | 2,758 | 3.07% | 7.30% |

Returning sessions account for 24.98% of sessions and 56.89% of purchasing sessions. Their observed general session purchase rate is 3.96 times that of first-observed sessions. Returning sessions also show more view events per session (1.40 vs 0.96) and more viewed IDs per covered view session (21.38 vs 17.29). These associations motivate investigating repeat-visit experience and retention, but do not establish that returning itself causes conversion.

Only 59,830 of 77,020 view sessions (77.68%) and 241,876 of 386,068 view events (62.65%) have usable viewed IDs. Product engagement counts reflect observed item IDs, not reliably identified products across stages. The 270,154 observed visitor IDs and 1.33 sessions per observed ID are fixed-period SQL statistics, not dynamic distinct-visitor measures in the aggregated CSVs. The earliest observed visit need not be the person's first-ever visit.

## Product Performance Analysis

### Product Data Coverage

Across the four ecommerce funnel stages, the dataset
contained 3,509,655 item entries.

After excluding 2,534 entries with unusable product
identifiers, 3,507,121 item entries were retained.

The analytical dataset contained 1,392 distinct raw
product identifiers and 2,836 stage-specific product keys.

### Product Popularity

The most viewed products, ranked by distinct viewing
sessions, were:

- Super G Unisex Joggers: 18,243 sessions.
- Google Navy Speckled Tee: 17,591 sessions.
- Google Zip Hoodie F/C: 17,159 sessions.
- YouTube Icon Tee Grey: 14,205 sessions.
- Google Campus Bike Eco Tee Navy: 14,179 sessions.

Apparel products demonstrated strong representation
among the highest-ranked products by observed viewing
and add-to-cart activity.

Google Navy Speckled Tee recorded the highest number
of add-to-cart sessions, with 4,182 sessions.

### Purchasing Performance

The products with the highest number of observed
purchasing sessions were:

- Google Camp Mug Ivory: 181 sessions.
- Google Heathered Pom Beanie: 177 sessions.
- Google Clear Pen 4-Pack: 141 sessions.
- Google Laptop and Cell Phone Stickers: 141 sessions.
- Google Crew Socks: 136 sessions.

Product rankings were calculated independently for
each ecommerce event stage.

### Product Identifier Limitations

Only four raw product identifiers appeared in both
product viewing and purchasing events.

This represented approximately 0.49% of the 809
distinct purchased product identifiers.

Due to inconsistent identifiers across event stages,
reliable same-product view-to-purchase conversion
could not be established.

Products were therefore evaluated using stage-specific
engagement and purchasing metrics rather than
unsupported product-level conversion rates.

### Product Metadata Quality

Product category inconsistencies were particularly
pronounced in viewing and add-to-cart events.

Of the 426 observed viewing-stage product identifiers,
414 had conflicting category values, representing 97.18%.

Ambiguous category metadata affects 414 of 426 viewing-stage keys (97.18%) and 1,108,422 of 1,108,615 viewing session-product pairs (99.98%); cart-stage ambiguity affects 288,033 of 292,484 pairs (98.48%). Retain the category fields for quality reporting; exclude viewing-stage category rankings and cross-stage category comparisons from the main dashboard.

There are 1,393 distinct product labels versus 2,836 stage-specific keys. Within each individual stage, product labels (including case-insensitive comparison) uniquely identify stage keys, and metadata is consistent per key. Use a single selected stage for product rankings; use product_stage_key as the identity, not product_label across stages.

Ambiguous and missing metadata remain explicit quality classifications.

### Purchase Quantity Coverage

Of 15,555 retained purchase item entries, 12,213
satisfied conservative purchase quantity eligibility
criteria.

The eligible subset represented 78.51% of retained
purchase item entries and contained 18,087 recorded units.

These quantities do not represent total verified units
sold because records with unusable or repeated
transaction identifiers and conflicting item duplication
were excluded from quantity calculations.

### Business Recommendations

- Investigate product merchandising opportunities
  using observed product popularity rankings.
- Review product availability and merchandising for
  frequently purchased products.
- Improve product identifier consistency across
  ecommerce tracking events.
- Standardize product category classifications.
- Improve transaction identifier quality and
  duplicate purchase event prevention.
- Establish reliable same-product tracking before
  evaluating product-level conversion performance.

### Analytical Limitations

Product-level session counts represent session-product
pairs when aggregated across multiple products.

They must not be interpreted as unique shopping
sessions.

Product-event occurrences are distinct event-product
combinations and are not directly comparable with
raw event counts.

Product rankings measure observed activity within
individual stages, not verified sales performance,
profitability or chronological product conversion.



## Conversion Funnel Analysis

A strict session-level chronological funnel was reconstructed using product view, add-to-cart, begin checkout, and purchase events.

### Key Findings

- 77,020 of 360,129 sessions contained a product-view event.
- 14,380 sessions progressed from product view to add-to-cart.
- 5,187 sessions reached checkout in the required chronological order.
- 2,778 sessions completed the strict conversion funnel.
- The observed view-to-purchase conversion rate was 3.61%.
- The largest observed post-view drop-off occurred between product view and add-to-cart (81.33%).
- Returning visitors achieved a 7.30% funnel conversion rate, compared with 2.17% for first-observed visitors.
- Of 4,848 purchasing sessions, 2,778 (57.30%) completed the strict observed funnel.

### Timestamp Sensitivity Analysis

Allowing identical timestamps between product-view and add-to-cart events increased completed funnels from 2,778 to 2,834. The conversion rate increased from 3.61% to 3.68%.

The strict chronological definition was retained as the primary funnel methodology.

### Data Coverage Limitation

No add-to-cart events were recorded in the retained session data during November 2–15 and November 21–24, 2020, despite continued checkout and purchase activity.

These 18 session dates accounted for 61,758 sessions, 14,658 product-view sessions, and 814 purchasing sessions.

Consequently, observed funnel abandonment may be overstated, particularly during November. Monthly conversion differences cannot be attributed entirely to changes in customer behavior.

All observation dates were retained, and missing events were not artificially reconstructed.

The raw-source diagnostic found zero add_to_cart events on all 18 affected event dates and zero mapped to those session dates. November event-date counts matched raw and clean data (7,674 each); session-date mapped and retained counts also matched (7,678 each), with zero unmapped raw November cart events. The reason for the gaps is unknown. Affected sessions include 2,542 with unsequenced checkout events and 814 with purchase events.

Excluding only the 18 known zero-cart session dates as a sensitivity comparison leaves 62,362 views and 2,778 strict completions: 4.45% view-to-purchase versus 3.61% full-period. Observed view-to-cart drop-off becomes 76.94% versus 81.33%. The restricted result is not a corrected conversion rate; the remaining dates are not certified complete.

### Business Recommendations

- Audit add-to-cart event instrumentation and tracking completeness before drawing conclusions about funnel abandonment.
- Investigate potential friction between product viewing and cart addition after validating event coverage.
- Explore retention and remarketing strategies for returning visitors.
- Monitor general session purchase rates separately from strict chronological funnel conversion.


## Integrated Interpretation and Priorities

- **Measurement quality first:** the missing cart events, unreliable cross-stage product identity and acquisition conflicts limit conclusions. Audit tracking completeness before interpreting abandonment, campaign effectiveness or product conversion.
- **Visitor experience:** returning sessions have higher observed purchase and funnel completion rates. Investigate onboarding, repeat-visit experience and retention opportunities, without treating group differences as causal.
- **Acquisition:** Google organic has the largest identifiable acquisition volume; store-domain referral has the highest observed identified-group purchase rate. Investigate attribution and referral context before budget decisions. Costs and verified revenue are unavailable.
- **Merchandising:** use independent stage-specific product rankings to identify candidates for further investigation. Do not equate products across stages or present ambiguous viewing categories, subset quantities or purchase events as total sales.
- **Funnel:** monitor general purchasing-session rate alongside strict completion. Prioritize verifying product-view-to-cart instrumentation, then investigate friction if supported by reliable tracking. November comparisons require the explicit coverage caution.

The four analytical components reconcile on shared metrics and compatible grains; they do not establish acquisition-by-visitor-segment, product-by-device or other unavailable intersections. All 13 Phase 9 outputs passed their validation checks with the expected cart-coverage warning. See [KPI definitions](kpi_definitions.md) and [SQL audit](sql_audit.md) for precise definitions and reference tests. The four-page Power BI report has now been implemented and the reference scenarios were checked against the visible dashboard results. See [dashboard validation](dashboard_validation.md) for test evidence and remaining release checks.

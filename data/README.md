# Data

## Source and observation period

The four CSV files in this directory are derived from the Google Analytics 4 obfuscated e-commerce sample in BigQuery:

`bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`

Source table suffixes: 20201101–20210131. The 92-day observation period runs from 2020-11-01 through 2021-01-31, inclusive. All daily analytical dates represent the first observed event date of the reconstructed session, not necessarily the date of each individual event.

The SQL scripts in `../sql/` build reusable views in `ecommerce_analytics`. CSV files contain aggregated data, not raw user or session identifiers.

## Dataset inventory

| File | Source view (in ecommerce_analytics) | Row grain | Rows | Columns |
|---|---|---|---:|---:|
| channel_performance.csv | v_channel_performance_daily | Date × acquisition source × acquisition medium × acquisition status × device | 1,376 | 8 |
| customer_behavior.csv | v_customer_behavior_daily | Date × device × visitor segment | 552 | 10 |
| product_performance.csv | v_product_performance_daily | Date × event stage × observed product ID | 83,275 | 14 |
| conversion_funnel.csv | v_conversion_funnel_daily | Date × device × visitor segment | 552 | 9 |

The four datasets contain 85,755 rows in total. Each covers 92 observation dates. This row total is an inventory count, not a business KPI.

## 1. channel_performance.csv

Produced by `../sql/04_channel_performance.sql`. Acquisition fields represent recorded user acquisition rather than verified session-level attribution. Unknown or masked values remain included.

| Column | Type | Definition |
|---|---|---|
| date | Date | First observed session event date |
| acquisition_source | Text | Normalized recorded acquisition source |
| acquisition_medium | Text | Normalized recorded acquisition medium |
| acquisition_status | Text | Quality classification of the recorded pair |
| device | Text | Session device category |
| sessions | Whole number | Reconstructed sessions |
| product_view_sessions | Whole number | Sessions containing at least one view_item event |
| purchasing_sessions | Whole number | Sessions containing at least one purchase event |

Validation totals: sessions 360,129; product-view sessions 77,020; purchasing sessions 4,848. Acquisition status: usable 240,603; unknown_or_masked 119,526; ambiguous 0.

Across visitor IDs, 20,224 (7.49%) had more than one usable acquisition pair in different observed sessions; those visitors account for 74,439 sessions (20.67%). This does not imply each of those sessions is incorrect. Another coverage diagnostic found 27,810 visitor IDs with both usable and unknown/masked sessions (these groups can overlap). Retain the recorded session classification; do not infer a single lifetime source, reassign unknown values, or treat recorded acquisition as verified session attribution.

## 2. customer_behavior.csv

Produced by `../sql/05_customer_behavior.sql`. The two session segments are first_observed and returning, based on the ordered history of each observed visitor ID within the dataset. A first-observed session is not necessarily a person's first-ever visit.

| Column | Type | Definition |
|---|---|---|
| date | Date | First observed session event date |
| device | Text | Session device category |
| visitor_segment | Text | First-observed or returning session |
| sessions | Whole number | Reconstructed sessions |
| product_view_events | Whole number | Retained view_item events |
| product_view_sessions | Whole number | Sessions containing a view_item event |
| purchasing_sessions | Whole number | Sessions containing a purchase event |
| sum_distinct_observed_viewed_product_ids | Whole number | Sum of distinct usable viewed IDs counted separately within each session; equivalent to viewed session-product pairs |
| sessions_with_usable_viewed_product_ids | Whole number | Sessions with at least one usable viewed product ID |
| view_events_with_usable_product_id | Whole number | View events containing at least one usable product ID |

Validation totals: sessions 360,129; product-view events 386,068; product-view sessions 77,020; purchasing sessions 4,848; viewed session-product pairs 1,108,615; covered view sessions 59,830; covered view events 241,876.

## 3. product_performance.csv

Produced by `../sql/06_product_performance.sql`. Each stage has its own observed product identity. Do not equate the same-looking IDs or product names across stages with verified matched products.

| Column | Type | Definition |
|---|---|---|
| date | Date | First observed session event date |
| event_name | Text | view_item, add_to_cart, begin_checkout, or purchase |
| product_id | Text | Observed, trimmed usable item ID; preserve its original case |
| product_stage_key | Text | event_name + colon + product_id; stage-specific key |
| product_name | Text | Normalized stage-specific name or explicit ambiguity/missing label |
| product_label | Text | Product name plus observed ID for display |
| product_name_status | Text | usable, ambiguous, or unknown_or_masked |
| product_category | Text | Normalized stage-specific category or explicit ambiguity/missing label |
| product_category_status | Text | usable, ambiguous, or unknown_or_masked |
| product_sessions | Whole number | Distinct sessions containing this stage-product pair |
| product_event_count | Whole number | Distinct event occurrences for this stage-product pair |
| item_entries | Whole number | Retained item-array entries for this stage-product pair |
| eligible_purchase_item_entries | Whole number | Purchase entries satisfying the conservative quantity eligibility rules |
| recorded_units_eligible_purchase_subset | Whole number | Recorded positive quantity in the eligible purchase subset only |

| Stage | Stage-specific IDs | Session-product pairs | Event-product occurrences | Item entries |
|---|---:|---:|---:|---:|
| view_item | 426 | 1,108,615 | 2,655,624 | 2,748,237 |
| add_to_cart | 805 | 292,484 | 667,279 | 667,282 |
| begin_checkout | 796 | 18,287 | 75,742 | 76,047 |
| purchase | 809 | 14,072 | 15,509 | 15,555 |
| Total | 2,836 stage-specific keys | 1,433,458 | 3,414,154 | 3,507,121 |

There are 1,392 distinct raw IDs across the four stages. Only four raw IDs appear in both the view and purchase populations; this is insufficient to infer reliable matched-product conversion. The view and cart arrays may contain numerous products, and product-event occurrence counts can exceed event counts because one event can include multiple IDs. Summing product_sessions across products or stages counts pairs, not unique shopping sessions.

Ambiguous category metadata affects 414 of 426 viewing-stage keys (97.18%) and 1,108,422 of 1,108,615 viewing session-product pairs (99.98%); cart-stage ambiguity affects 288,033 of 292,484 pairs (98.48%). Retain the category fields for quality reporting; exclude viewing-stage category rankings and cross-stage category comparisons from the main dashboard.

There are 1,393 distinct product labels versus 2,836 stage-specific keys. Within each individual stage, product labels (including case-insensitive comparison) uniquely identify stage keys, and metadata is consistent per key. Use a single selected stage for product rankings; use product_stage_key as the identity, not product_label across stages.

Quantity eligibility requires a purchase event with a usable transaction ID appearing on exactly one purchase event, positive recorded quantity, and exactly one entry for the product ID within that event. 12,213 of the 15,555 retained purchase item entries qualify, representing 18,087 recorded units in this subset, not total verified units sold. Non-purchase stages have zero eligible quantities.

## 4. conversion_funnel.csv

Produced by `../sql/07_conversion_funnel.sql`. A strict chronological journey requires view_item → add_to_cart → begin_checkout → purchase within a reconstructed session, with each qualifying event timestamp strictly increasing. The first qualifying event at each stage is used; stages are not matched at product level.

| Column | Type | Definition |
|---|---|---|
| date | Date | First observed session event date |
| device | Text | Session device category |
| visitor_segment | Text | First-observed or returning session |
| sessions | Whole number | All reconstructed sessions |
| views | Whole number | Sessions containing a product-view event |
| carts | Whole number | Sessions with a qualifying cart event after view |
| checkouts | Whole number | Sessions with a qualifying checkout event after cart |
| purchases | Whole number | Sessions completing the strict ordered journey |
| purchasing_sessions | Whole number | Sessions with any observed purchase event, regardless of preceding stages |

Validation totals: sessions 360,129; views 77,020; carts 14,380; checkouts 5,187; purchases 2,778; purchasing_sessions 4,848. Strict stage counts are nested; each stage can count a session at most once.

The sensitivity variant allowing equal timestamps for view and cart is diagnostic only (2,834 completed funnels compared with 2,778 strict). It is not exported as a separate KPI.

## Reproduction and validation

1. Execute SQL files 01–07 in chronological order in BigQuery (use the project's dataset location and project context).
2. Export each final SELECT from scripts 04–07 as CSV. If exporting product performance by month, use non-overlapping monthly date ranges and concatenate rows with one header; verify 20,067 November, 35,340 December and 27,868 January rows.
3. Execute `../sql/08_data_validation.sql` and review all PASS/FAIL checks plus the expected coverage warning. All 13 Phase 9 result sets were reviewed: 102 PASS validation rows, one additional PASS coverage-baseline flag, zero failures, and the expected coverage WARN. All 354 numeric comparisons for Steps 9.10–9.13 matched the analytical CSVs.
4. Compare CSV row counts, column names, data types, date coverage, duplicate keys and additive metrics with the benchmarks above. The four supplied export copies matched the stated row counts and additive metric totals.
5. Import only the four CSVs into Power BI. Refer to `../reports/kpi_definitions.md` for KPI semantics. Validate measures against SQL Steps 9.9–9.13 before publishing or interpreting reports.

CSV data types: parse dates as ISO dates, all counts as whole numbers, and all dimensions (including numeric-looking product IDs) as text. Use UTF-8. Leave unknown or ambiguous dimension labels intact. Do not sum the same session metric across separate fact tables.

## Modeling and filtering

Use shared Date, Device and Visitor Segment dimensions only where their keys exist in the relevant fact table: Date filters all four; Device filters channel, customer and funnel; Visitor Segment filters customer and funnel only. Acquisition filters channel only; product and stage filters product only. Scope page slicers and visuals accordingly. Never join these fact tables directly. Aggregate to a compatible grain for SQL reconciliation.

## Known limitations

- The source is an obfuscated sample, not a complete customer or transaction ledger.
- Observed pseudonymous visitor IDs are not verified people; unique visitors and sessions per visitor are fixed-period SQL metrics, not dynamic measures supported by these exports.
- Session reconstruction uses a composite observed user/session key and retained event records. Missing session_start events and observation boundaries may truncate journeys. Do not infer cross-session or lifetime paths.
- Recorded acquisition is user-level; 33.19% of sessions have unknown or masked acquisition. Do not present source metrics as causal channel attribution.
- November 2–15 and November 21–24 (18 session-start dates) have no recorded add_to_cart events in retained sessions despite checkout and purchasing activity. This affects 61,758 sessions, 14,658 view sessions and 814 purchasing sessions. The cause cannot be established from the available data. Retain all dates, do not impute missing events, and treat observed abandonment and monthly comparisons cautiously. Step 9.8 returns WARN and a passing coverage-baseline check. The raw-source diagnostic found zero add_to_cart events on all 18 affected event dates and zero mapped to those session dates. November event-date counts matched raw and clean data (7,674 each); session-date mapped and retained counts also matched (7,678 each), with zero unmapped raw November cart events. The reason for the gaps is unknown. Affected sessions include 2,542 with unsequenced checkout events and 814 with purchase events. Excluding only the 18 known zero-cart session dates as a sensitivity comparison leaves 62,362 views and 2,778 strict completions: 4.45% view-to-purchase versus 3.61% full-period. Observed view-to-cart drop-off becomes 76.94% versus 81.33%. The restricted result is not a corrected conversion rate; the remaining dates are not certified complete.
- Purchase-event counts, purchasing sessions, complete funnel journeys, product-session pairs and item quantities are distinct metrics. Transaction IDs and product metadata are incomplete or ambiguous. Do not infer verified orders, revenue, total units sold, same-product conversion or causal effects.

See the KPI definitions, business findings and [SQL audit report](../reports/sql_audit.md) in `../reports/`.

# KPI Definitions

## Scope and calculation conventions

E-Commerce Customer Journey & Conversion Analytics — GA4 obfuscated sample, 2020-11-01 to 2021-01-31 (92 days). Use the four daily exports documented in `../data/README.md`. These definitions are the contract for the upcoming Power BI measures; no DAX implementation has been validated yet.

In the tables below, sum means SUM over the applicable fact table in the current valid filter context. Rates use aggregated numerators and denominators, not averages of daily percentages. SQL reference rates use SAFE_DIVIDE and multiply by 100. DAX should use DIVIDE without multiplying by 100, followed by percentage formatting. A zero denominator returns blank, not 0%. Counts are whole numbers; rate display uses two decimal places unless a more precise comparison is needed.

## 1. Acquisition and customer acquisition metrics

Source: channel_performance.csv, at date × recorded acquisition pair/status × device. These are recorded user-acquisition groups, not session-level attribution.

| KPI | Calculation | Full-period result | Interpretation |
|---|---|---:|---|
| Total sessions | sum(sessions) | 360,129 | Reconstructed sessions, not visitors |
| Product-view sessions | sum(product_view_sessions) | 77,020 | Sessions containing a view_item event |
| Purchasing sessions | sum(purchasing_sessions) | 4,848 | Sessions containing a purchase event, not transactions |
| Traffic share | Group sessions / total sessions across acquisition groups, retaining allowed date/device filters | 100% overall | Includes unknown/masked group |
| Session-to-view rate | Product-view sessions / sessions | 21.39% | Share with observed product-view activity |
| Session purchase conversion | Purchasing sessions / sessions | 1.35% | Includes all observed purchasing sessions regardless of funnel order |
| Unknown acquisition share | Sessions with acquisition_status = unknown_or_masked / total sessions | 33.19% | Acquisition quality indicator |

| Recorded acquisition group | Sessions | Traffic share | Purchasing sessions | Purchase conversion |
|---|---:|---:|---:|---:|
| Unknown or masked | 119,526 | 33.19% | 1,781 | 1.49% |
| google / organic | 112,678 | 31.29% | 1,250 | 1.11% |
| (direct) / (none) | 83,459 | 23.17% | 1,079 | 1.29% |
| shop.googlemerchandisestore.com / referral | 28,849 | 8.01% | 585 | 2.03% |
| google / cpc | 15,617 | 4.34% | 153 | 0.98% |

Across visitor IDs, 20,224 (7.49%) had more than one usable acquisition pair in different observed sessions; those visitors account for 74,439 sessions (20.67%). This does not imply each of those sessions is incorrect. Another coverage diagnostic found 27,810 visitor IDs with both usable and unknown/masked sessions (these groups can overlap). Retain the recorded session classification; do not infer a single lifetime source, reassign unknown values, or treat recorded acquisition as verified session attribution.

Unique identifiable visitor counts by acquisition group are available only in the earlier full-period SQL analysis where the source grouping supports distinct ID counting. They are non-additive across groups and dates. They cannot be recreated from the four CSVs under arbitrary filters; omit a dynamic visitor-by-source KPI.

## 2. Customer behavior

Source: customer_behavior.csv, at date × device × visitor segment.

| KPI | Calculation | Full-period result |
|---|---|---:|
| Sessions | sum(sessions) | 360,129 |
| Product-view events | sum(product_view_events) | 386,068 |
| Product-view sessions | sum(product_view_sessions) | 77,020 |
| Purchasing sessions | sum(purchasing_sessions) | 4,848 |
| Session purchase rate | Purchasing sessions / sessions | 1.35% |
| View events per session | Product-view events / all sessions | 1.07 |
| Viewed session-product pairs | sum(sum_distinct_observed_viewed_product_ids) | 1,108,615 |
| Covered view sessions | sum(sessions_with_usable_viewed_product_ids) | 59,830 |
| Covered view events | sum(view_events_with_usable_product_id) | 241,876 |
| Usable viewed IDs per covered view session | Viewed session-product pairs / covered view sessions | 18.53 |
| View-session ID coverage | Covered view sessions / product-view sessions | 77.68% |
| View-event ID coverage | Covered view events / view events | 62.65% |
| First-observed session share | First-observed sessions / all sessions | 75.02% |
| Returning session share | Returning sessions / all sessions | 24.98% |

The average of observed distinct product IDs is defined for sessions with usable IDs; it is not the true average product count for every visitor. Obfuscated arrays can include many IDs per event. The 1,108,615 sum is not a globally distinct product count.

The first-observed and returning shares remove the visitor-segment filter from the denominator while retaining appropriate date/device filters. When comparing conversion by device or segment, both numerator and denominator use the same selected subgroup.

| Visitor segment | Sessions | View sessions | Purchasing sessions | Session purchase rate | View events/session | Observed IDs/covered session |
|---|---:|---:|---:|---:|---:|---:|
| First observed | 270,154 | 55,414 | 2,090 | 0.77% | 0.96 | 17.29 |
| Returning | 89,975 | 21,606 | 2,758 | 3.07% | 1.40 | 21.38 |

| Device | Sessions | Purchasing sessions | Session purchase rate |
|---|---:|---:|---:|
| Desktop | 208,942 | 2,749 | 1.32% |
| Mobile | 143,185 | 1,995 | 1.39% |
| Tablet | 8,002 | 104 | 1.30% |

### Fixed-period visitor metrics (SQL only)

- Observed unique visitor IDs: COUNT(DISTINCT user_pseudo_id) on the reconstructed session population = 270,154.
- Sessions per observed visitor ID: 360,129 / 270,154 = 1.33.
- These are full-period reference figures only. The CSVs exclude user IDs. Do not calculate dynamic distinct visitors or sessions per visitor from daily/session counts. first_observed identifies the earliest observed visit, not necessarily the true first-ever visit.

## 3. Product performance

Source: product_performance.csv, at date × stage × observed product ID. Use product_stage_key for stage-specific identity; category and name metadata may be ambiguous. A stage is not a strict matched-product journey.

| KPI | Calculation | Full-period result |
|---|---|---:|
| Observed stage-specific IDs | DISTINCTCOUNT(product_stage_key) | 2,836 |
| Viewed product IDs | DISTINCTCOUNT(product_stage_key), stage = view_item | 426 |
| Product-view session pairs | sum(product_sessions), stage = view_item | 1,108,615 |
| Product-view event occurrences | sum(product_event_count), stage = view_item | 2,655,624 |
| Product cart session pairs | sum(product_sessions), stage = add_to_cart | 292,484 |
| Product checkout session pairs | sum(product_sessions), stage = begin_checkout | 18,287 |
| Product purchase session pairs | sum(product_sessions), stage = purchase | 14,072 |
| All stage-specific session-product pairs | sum(product_sessions) | 1,433,458 |
| All event-product occurrences | sum(product_event_count) | 3,414,154 |
| Retained item-array entries | sum(item_entries) | 3,507,121 |
| Eligible purchase item entries | sum(eligible_purchase_item_entries), stage = purchase | 12,213 |
| Recorded units, eligible purchase subset | sum(recorded_units_eligible_purchase_subset), stage = purchase | 18,087 |
| Purchase item quantity coverage | Eligible purchase item entries / purchase-stage retained item entries | 78.51% |
| Product popularity rank | Rank stage-specific products by summed product_sessions descending within selected stage/date filters | Filter-dependent |

Stage-specific product session counts for a single product are additive across its dates (one session start date). Across multiple products they are session-product pairs, not unique sessions. Product event counts are event-product occurrences; they are not overall event counts because an event can contain multiple observed product IDs. Distinct product keys are non-additive; recalculate with DISTINCTCOUNT in each valid filter context.

Ambiguous category metadata affects 414 of 426 viewing-stage keys (97.18%) and 1,108,422 of 1,108,615 viewing session-product pairs (99.98%); cart-stage ambiguity affects 288,033 of 292,484 pairs (98.48%). Retain the category fields for quality reporting; exclude viewing-stage category rankings and cross-stage category comparisons from the main dashboard.

There are 1,393 distinct product labels versus 2,836 stage-specific keys. Within each individual stage, product labels (including case-insensitive comparison) uniquely identify stage keys, and metadata is consistent per key. Use a single selected stage for product rankings; use product_stage_key as the identity, not product_label across stages.

The quantity KPI includes only positive recorded quantities from purchase events with a usable transaction ID occurring once and one entry per observed product ID within that event. It is not verified total units sold, sales revenue, or order count.

Same-product view-to-cart and view-to-purchase rates are intentionally excluded: only four raw IDs overlap between view and purchase stages, and raw identifier compatibility is not established. Do not divide independent product-stage totals to produce product conversion or abandonment. Use stage-specific rankings and the separate session funnel.

## 4. Strict chronological conversion funnel

Source: conversion_funnel.csv, at date × device × visitor segment. Qualified timestamps strictly increase within a session. The cart, checkout and purchase stages are nested; no stage can include a session that did not qualify for the prior stage.

| KPI | Calculation | Full-period result |
|---|---|---:|
| Total sessions | sum(sessions) | 360,129 |
| Views | sum(views) | 77,020 |
| Carts | sum(carts) | 14,380 |
| Checkouts | sum(checkouts) | 5,187 |
| Completed funnels | sum(purchases) | 2,778 |
| All observed purchasing sessions | sum(purchasing_sessions) | 4,848 |
| Session-to-view rate | Views / total sessions | 21.39% |
| View-to-cart rate | Carts / views | 18.67% |
| Cart-to-checkout rate | Checkouts / carts | 36.07% |
| Checkout completion rate | Completed funnels / checkouts | 53.56% |
| Strict view-to-purchase conversion | Completed funnels / views | 3.61% |
| Strict completed funnels per all sessions | Completed funnels / total sessions | 0.77% |
| General session purchase conversion | All purchasing sessions / total sessions | 1.35% |
| Lost before cart | Views − carts | 62,640 |
| Lost before checkout | Carts − checkouts | 9,193 |
| Lost during checkout | Checkouts − completed funnels | 2,409 |
| View-to-cart observed drop-off rate | Lost before cart / views | 81.33% |
| Cart-to-checkout observed drop-off rate | Lost before checkout / carts | 63.93% |
| Checkout observed drop-off rate | Lost during checkout / checkouts | 46.44% |
| Purchasing sessions outside strict funnel | All purchasing sessions − completed funnels | 2,070 |
| Share of purchasing sessions outside strict funnel | Purchasing sessions outside strict funnel / all purchasing sessions | 42.70% |

Reconciliation: 62,640 + 9,193 + 2,409 + 2,778 = 77,020 views. This holds for nested stage counts in every valid date/device/segment slice. "Lost" means no qualifying subsequent event was observed in the session, not proof of actual abandonment.

| Month | Sessions | Views | Carts | Checkouts | Strict completed funnels | All purchasing sessions | Strict view-to-purchase |
|---|---:|---:|---:|---:|---:|---:|---:|
| Nov 2020 | 108,401 | 25,946 | 2,100 | 841 | 424 | 1,618 | 1.63% |
| Dec 2020 | 133,351 | 27,971 | 8,057 | 2,891 | 1,543 | 2,115 | 5.52% |
| Jan 2021 | 118,377 | 23,103 | 4,223 | 1,455 | 811 | 1,115 | 3.51% |

| Visitor segment | Views | Strict completed funnels | Strict view-to-purchase |
|---|---:|---:|---:|
| First observed | 55,414 | 1,201 | 2.17% |
| Returning | 21,606 | 1,577 | 7.30% |

Returning sessions have 3.37 times the observed view-to-purchase rate of first-observed sessions. This is an observational comparison, not a causal effect.

### Sensitivity and coverage (SQL diagnostics)

Allowing identical view/cart timestamps while retaining strict ordering for later stages yields 15,167 carts, 5,416 checkouts and 2,834 completed funnels, compared with 14,380, 5,187 and 2,778 respectively under the strict rule. View-to-purchase rises from 3.6069% to 3.6796% (approximately 0.073 percentage points). The strict method remains primary; the sensitivity results are fixed-period diagnostics and not separate exported measures.

No recorded add_to_cart events appear in retained sessions assigned to Nov 2–15 or Nov 21–24. The 18 days include 61,758 sessions, 14,658 product-view sessions and 814 purchasing sessions, despite continued checkout and purchasing activity. The reason is unknown. The observed funnel therefore understates progression where cart events are missing and may overstate apparent abandonment. Monthly differences cannot be attributed entirely to real behavior. Preserve all dates and show this qualification on the funnel report.

The raw-source diagnostic found zero add_to_cart events on all 18 affected event dates and zero mapped to those session dates. November event-date counts matched raw and clean data (7,674 each); session-date mapped and retained counts also matched (7,678 each), with zero unmapped raw November cart events. The reason for the gaps is unknown. Affected sessions include 2,542 with unsequenced checkout events and 814 with purchase events. Excluding only the 18 known zero-cart session dates as a sensitivity comparison leaves 62,362 views and 2,778 strict completions: 4.45% view-to-purchase versus 3.61% full-period. Observed view-to-cart drop-off becomes 76.94% versus 81.33%. The restricted result is not a corrected conversion rate; the remaining dates are not certified complete. If needed, use a flag on the existing Date dimension for these 18 known session dates; it is a coverage caution, not a measure of completeness on other dates.

## 5. Power BI filtering and verification

- Shared Date filters all four fact tables; Device filters channel, customer and funnel; Visitor Segment filters customer and funnel. Acquisition filters channel only, and product/stage filters product only.
- Use one fact table per KPI, rather than adding session counts from the channel, customer and funnel facts. For a common session KPI, use the fact matching the intended filter context.
- When device/visitor filters do not apply to product, do not imply that they do. Likewise, do not imply acquisition filters product or chronological funnel metrics.
- For traffic share and segment share, remove just the grouping filters needed for the denominator, retaining applicable date/device filters; report the intended scope. Do not link unrelated fact tables.
- All Phase 9 outputs have been inspected; 103 passing status flags (including the coverage baseline), zero failures, one expected WARN. All 354 numeric comparisons in Steps 9.10–9.13 matched the CSVs. Filtered reference cases and known coverage-gap denominator behavior were checked in Power BI; see [dashboard validation](dashboard_validation.md) for the scope of those checks.
- KPI values shown above are full-period SQL/CSV reference figures; primary displayed KPIs were reconciled in Power BI. Rounded values are for display only. Do not treat unique people, verified orders, revenue, total units, cross-session paths, channel causal effects or same-product conversion as supported metrics.


## 6. Filtered Power BI acceptance tests

All three cases below were independently calculated from the uploaded CSVs and confirmed by BigQuery on 2026-12-22. Use December 2020 session dates for each test. These SQL/CSV reference cases were subsequently compared with DAX query output and visible report values. See the [dashboard validation report](dashboard_validation.md).

| Metric | Mobile / returning (funnel) | Mobile / all acquisition groups (channel) |
|---|---:|---:|
| Sessions | 13,545 | 52,896 |
| Product-view sessions | 3,517 | 11,037 |
| Purchasing sessions | 513 | 850 |
| Qualifying carts | 1,291 | Not supported |
| Qualifying checkouts | 558 | Not supported |
| Strict completed funnels | 361 | Not supported |
| Strict view-to-purchase conversion | 10.26% | Not supported |
| General session purchase rate | 3.79% | 1.61% |

| December 2020, purchase stage only | Expected |
|---|---:|
| Distinct stage-specific product keys | 647 |
| Session-product pairs | 6,397 |
| Event-product occurrences | 6,739 |
| Retained item entries | 6,774 |
| Eligible purchase item entries | 6,572 |
| Recorded units in eligible subset | 9,900 |

Do not apply device or visitor segment to the product fact, and do not apply visitor segment to the channel fact. Test filter scope explicitly, and verify that a filter with no valid denominator produces a blank rate.

For the audit evidence and readiness decision, see [SQL audit report](sql_audit.md).

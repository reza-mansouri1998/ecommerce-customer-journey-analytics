# Data

## Source

Google Merchandise Store GA4 Obfuscated E-commerce Sample Dataset.

Official documentation:
https://developers.google.com/analytics/bigquery/web-ecommerce-demo-dataset

## Observation Period

November 1, 2020 – January 31, 2021.

## Preliminary Data Limitations

- Obfuscated customer and acquisition information.
- Masked and deleted acquisition source values.
- Missing product information in some e-commerce events.
- Missing and placeholder transaction identifiers.
- Potential inconsistencies in visitor and session identifiers.

Further data-quality assessment is required before defining
the final analytical datasets.



## Data Quality Assessment

The Google Merchandise Store GA4 sample dataset was evaluated before session reconstruction and conversion analysis.

### Dataset Coverage

| Metric | Value |
|---|---:|
| Observation period | 2020-11-01 to 2021-01-31 |
| Observation days | 92 |
| Total events | 4,295,584 |
| Distinct pseudonymous user IDs | 270,154 |
| Identifiable sessions | 360,129 |
| Purchase events | 5,692 |
| Purchasing sessions | 4,848 |

### Data Quality Findings

- All events passed the selected session identifier, date and timestamp validity checks.
- Session IDs are not globally unique. Sessions are identified using the combination of `user_pseudo_id` and `ga_session_id`.
- A total of 5,272 sessions lack a recorded `session_start` event, while 105 contain multiple start events.
- A total of 845 sessions span multiple dates.
- There are 25,101 session-timestamp groups containing simultaneous `view_item` and `add_to_cart` events.
- Traffic acquisition fields contain masked values and attribution inconsistencies.
- Product identifiers are inconsistent across funnel stages, preventing reliable product-level conversion measurement using raw item IDs.
- Among 5,692 purchase events, 23 have missing transaction IDs and 883 have placeholder transaction IDs.
- Repeated transaction identifiers and identifiers shared across users limit the reliability of order-level metrics.

### Data Cleaning Decisions

- Retain events with valid session identifiers, dates and timestamps.
- Reconstruct sessions using a composite session key.
- Retain identifiable sessions regardless of the presence of a session-start event.
- Preserve sessions spanning multiple dates.
- Preserve unknown and masked acquisition information.
- Evaluate alternative treatments of simultaneous funnel events.
- Exclude unusable product identifiers from product-level analysis only.
- Measure purchase conversion at the session level rather than assuming purchase events represent unique orders.

### Data Retention

| Data level | Original | Retained | Excluded |
|---|---:|---:|---:|
| Events | 4,295,584 | 4,295,584 | 0 |
| Identifiable sessions | 360,129 | 360,129 | 0 |
| Item entries within the four funnel event types | 3,509,655 | 3,507,121 | 2,534 |

### Limitations

The dataset is obfuscated and contains placeholder values and internal inconsistencies. Pseudonymous user identifiers do not necessarily represent unique individuals. Session histories are limited to the available observation period.

Product-level purchasing and engagement metrics should be interpreted separately unless reliable product identity matching can be established.

All data quality checks are reproducible through `sql/02_data_quality_checks.sql`.


## Session Reconstruction and Analytical Views

The raw GA4 event data was transformed into a reusable session-level analytical layer using GoogleSQL and BigQuery logical views.

### Analytical Architecture

The analytical views are stored in the `ecommerce_analytics` dataset in the US multi-region.

| View | Granularity | Purpose |
|---|---|---|
| `v_clean_events` | Event | Extract session parameters and apply data quality rules |
| `v_sessions` | Session | Aggregate behavioural and temporal metrics |
| `v_session_dimensions` | Session | Prepare device and recorded acquisition attributes |
| `v_session_history` | Session | Combine session metrics, dimensions and visitor history |

### Reproducibility

To recreate the analytical environment:

1. Open a Google Cloud project with BigQuery access.
2. Execute `sql/03_session_reconstruction.sql` in statement order.
3. Create the `ecommerce_analytics` dataset and its four logical views.
4. Execute the validation queries and confirm that all checks pass.

The analytical views are subject to BigQuery Sandbox expiration policies and can be recreated using the version-controlled SQL script.

### Session Reconstruction Rules

- Sessions are identified using `user_pseudo_id` and `ga_session_id` together.
- Each identifiable session is represented by one record.
- Session dates are assigned using the earliest observed event date.
- Observed session duration is calculated from the earliest and latest recorded event timestamps.
- Sessions crossing midnight are not automatically split.
- Identifiable sessions without a recorded session-start event are retained.
- Sessions containing at least one purchase event are classified as purchasing sessions.
- Purchasing sessions are distinct from sessions completing the full ordered conversion funnel.

### Visitor Segmentation

Visitor histories are reconstructed using chronological session-start timestamps and SQL window functions.

- **First observed:** The first identifiable session for a visitor within the observation period.
- **Returning:** Any subsequent identifiable session for the same visitor.

These categories do not establish lifetime customer history.

### Validated Analytical Dataset

| Metric | Value |
|---|---:|
| Total events | 4,295,584 |
| Unique sessions | 360,129 |
| Distinct pseudonymous visitor IDs | 270,154 |
| Product-view sessions | 77,020 |
| Purchasing sessions | 4,848 |
| First-observed sessions | 270,154 |
| Returning sessions | 89,975 |
| Desktop sessions | 208,942 |
| Mobile sessions | 143,185 |
| Tablet sessions | 8,002 |
| Overall session purchase rate | 1.35% |

### Limitations

- Three sessions contain observed durations exceeding 24 hours and are retained with a duration flag.
- Sessions at the observation boundaries may contain incomplete histories.
- Identical event timestamps can prevent reliable chronological ordering.
- Recorded acquisition information describes original user acquisition and cannot reliably establish individual session attribution.
- Product identifier inconsistencies limit product-level conversion measurement.

### Validation

All 12 final analytical validation checks passed with zero violations. The checks cover session uniqueness, count reconciliation, visitor history consistency, dimension completeness, time intervals and preservation of individual session metrics.



## conversion_funnel.csv

Daily aggregated session-level chronological conversion funnel metrics exported from BigQuery.

**Source view:** `ecommerce_analytics.v_conversion_funnel_daily`

**Dataset dimensions:**

- Rows: 552
- Columns: 9
- Date range: 2020-11-01 to 2021-01-31
- Observation days: 92
- Grain: Date × Device × Visitor Segment

| Column | Description |
|---|---|
| date | Observed session start date |
| device | Session device category |
| visitor_segment | First-observed or returning visitor |
| sessions | Total reconstructed sessions |
| views | Sessions reaching the product-view stage |
| carts | Sessions reaching a qualifying add-to-cart stage |
| checkouts | Sessions reaching a qualifying checkout stage |
| purchases | Sessions completing the strict chronological funnel |
| purchasing_sessions | Sessions containing any purchase event |

### Validation Totals

| Metric | Total |
|---|---:|
| sessions | 360,129 |
| views | 77,020 |
| carts | 14,380 |
| checkouts | 5,187 |
| purchases | 2,778 |
| purchasing_sessions | 4,848 |

### Limitations

The strict funnel requires sequential events with strictly increasing timestamps within the same session.

Add-to-cart events are absent from retained sessions assigned to 18 November dates despite recorded checkout and purchase activity.

The dataset represents observed event progression rather than guaranteed complete customer journeys. Purchasing sessions must not be interpreted as unique transactions.

Calculate conversion rates from aggregated stage counts in Power BI rather than averaging daily conversion rates.

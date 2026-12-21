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
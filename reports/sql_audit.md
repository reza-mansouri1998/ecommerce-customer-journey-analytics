# Final SQL and Analytical Data Audit

**Audit date:** 2026-12-22  
**Scope:** Version A, 92 observed days (2020-11-01 to 2021-01-31); four analytical components, eight GoogleSQL scripts, four analytical exports.  
**Decision:** SQL and CSVs approved for Phase 10 (Power BI). No SQL rewrites, view rebuilds or CSV regeneration are required. At the time of this SQL audit, DAX, relationships and the dashboard had not yet been implemented or tested. For subsequent Power BI checks, see [dashboard validation](dashboard_validation.md).

## Evidence and verification scope

- Reviewed the eight supplied SQL scripts, documentation, actual BigQuery query outputs and four uploaded CSVs. The final project archive matches the reviewed SQL content (ignoring line endings) and the validated CSV contents (all parsed rows and columns). No new BigQuery queries were executed by the reviewer; diagnostic and validation results were supplied by the project owner.
- All 13 Phase 9 result sets (125 result rows) were inspected. There were 102 PASS validation rows and one additional PASS coverage-baseline flag, zero FAIL results and one known coverage WARN. The 354 numeric comparisons of the KPI reference outputs (9.10–9.13) against the actual exports matched.
- All four exports passed checks for analytical grain, duplicate keys, dimension/metric constraints, 92 dates and compatible metric reconciliation. Filtered December reference cases were confirmed against both SQL results and CSVs.
- SQL results are specific to this observed, obfuscated sample. They do not prove the correctness or completeness of the original store's instrumentation.

## 1. Genuine SQL or methodological errors requiring correction

None established by the evidence. The following table records the SQL review and the actual validation results. Identified limitations are not defects in the transformation logic.

| SQL file or component | Identified issue | Severity | Required correction | Validation result | Final status |
|---|---|---|---|---|---|
| 01_data_exploration.sql | None established; raw exploration is not an eligible-session metric | None | Retain | Source range and event schema reviewed | Pass |
| 02_data_quality_checks.sql | Source identifiers, metadata and transaction weaknesses | Limitation | Retain checks | Cleaned population 4,295,584 events | Pass |
| 03_session_reconstruction.sql | Missing/repeated start events, boundary cases and long sessions | Limitation | Retain composite key, first observed date and observed history | 360,129 rows/keys; zero invalid keys, session date mismatches or conflicting within-session GA numbers; 5,272 no start, 105 repeated starts, 845 cross-date; 3 >24h, zero purchasing | Pass |
| 04_channel_performance.sql | Original acquisition fields can conflict across visits | High analytical limitation | Retain classifications, document; do not impute | 240,603 usable, 119,526 unknown/masked, zero within-session ambiguous; five groups reconcile | Pass with limitation |
| 05_customer_behavior.sql | Finite observation window and incomplete product ID coverage | Limitation | Retain first-observed segmentation and covered-session denominators | 270,154 first-observed, 89,975 returning; 1,108,615 viewed pairs reconcile | Pass |
| 06_product_performance.sql | Cross-stage identity, category ambiguity and unreliable verified purchase quantities | High analytical limitation | Preserve stage-specific grain, subset quantity semantics | 2,836 stage keys, 1,392 raw IDs, only 4 view/purchase overlaps, 1,433,458 pairs; no within-stage label collisions or catalog inconsistencies | Pass with limitation |
| 07_conversion_funnel.sql | Timestamp ties and 18 zero-cart dates | High analytical limitation | Retain strict primary funnel; disclose sensitivity | 2,778 strict vs 2,834 relaxed completions, 15,167 relaxed carts, 5,416 relaxed checkouts; stage and timestamp integrity checks passed | Pass with limitation |
| 08_data_validation.sql | Expected coverage warning only | Informational | Retain validation and fixed sample baselines | 103 passing flags including coverage baseline, zero fails, one WARN | Pass |
| Analytical CSVs | No structural or numerical defects found | None | Retain all four exports | 85,755 total rows (inventory), 92 days in every file, no duplicate keys or invalid metrics | Pass |

## 2. Dataset limitations that must remain visible

| Component | Identified issue | Severity | Required correction or treatment | Validation result | Final status |
|---|---|---|---|---|---|
| Cart-event coverage | Nov 2–15 and Nov 21–24 contain no recorded cart activity | High | Retain all dates; flag known gaps, qualify abandonment and monthly comparisons | 18 dates, 61,758 sessions, 14,658 views, 2,542 unsequenced checkout sessions and 814 purchasing sessions. Raw/clean November event-date cart totals both 7,674; mapped/retained session-date totals both 7,678; zero unmapped raw November cart events | Documented WARN |
| Acquisition | Unknown/masked and conflicting usable pairs across observed visits | High | No redistribution, no causal attribution or inferred lifetime source | 33.19% sessions unknown/masked; 20,224 visitor IDs with conflicting usable pairs (7.49%); their 74,439 sessions represent 20.67% of sessions (not necessarily misclassified); 27,810 IDs with mixed coverage | Documented |
| Product identity | Only four overlapping raw view/purchase IDs | High | No matched-product conversion, name matching or cross-stage identity assumptions | 426 view keys, 805 cart keys, 796 checkout keys, 809 purchase keys | Documented |
| Product categories | Ambiguous viewing/cart categories dominate activity | High | No viewing category rankings or cross-stage category comparisons; retain quality fields | View: 414/426 keys and 1,108,422/1,108,615 pairs (99.98%); cart: 288,033/292,484 pairs (98.48%) | Documented |
| Transactions and quantity | Incomplete or repeated transaction IDs, item duplicates/quantities | High | No verified revenue/order/total-unit claims | 12,213 of 15,555 retained purchase entries eligible, 18,087 recorded units in subset | Documented |
| Visitor history and long sessions | Limited window, pseudonymous IDs, no verified lifetime identity | Medium | First observed rather than new customer; fixed-period visitors only; retain long sessions | 270,154 visitor IDs, 1.33 sessions per ID; three >24h, none with purchase | Documented |
| Funnel ordering | Ties and purchasing sessions not completing ordered stages | Medium | Separate general purchase rate and strict funnel completion; no actual abandonment claim | 2,070 purchasing sessions outside strict funnel; tie relaxation adds 56 completions | Documented |

### Coverage sensitivity

| Metric | All dates (primary) | Excluding only known 18 affected dates (diagnostic) |
|---|---:|---:|
| Product-view sessions | 77,020 | 62,362 |
| Qualifying cart sessions | 14,380 | 14,380 |
| Strict completed funnels | 2,778 | 2,778 |
| Strict view-to-purchase conversion | 3.61% | 4.45% |
| Observed view-to-cart drop-off | 81.33% | 76.94% |

The absence of cart events was verified in the supplied raw-source diagnostic; the cause remains unknown. The diagnostic restriction is not a correction, and other dates are not certified complete. The separate timestamp sensitivity raises strict completion from 2,778 to 2,834 (3.61% to 3.68%) when view/cart equality is allowed; later stages remain strictly ordered.

## 3. Power BI implementation considerations

| Component | Identified issue | Severity | Required correction or treatment | Validation result | Final status |
|---|---|---|---|---|---|
| Model | Different fact grains | High | Date filters all; Device channel/customer/funnel; Visitor Segment customer/funnel; one-to-many, single direction; no fact joins | Six cross-dataset SQL checks passed at compatible grains | Implementation pending |
| Filter scope | Unsupported analytical intersections | High | Acquisition filters channel only; product/stage filters product only; no acquisition-by-segment or product-by-device | Export grains verified | Implementation pending |
| Measures | Non-additive rates, visitor totals and distinct keys | High | DIVIDE aggregated counts, blank on zero denominator; no dynamic visitor counts; DISTINCTCOUNT stage keys in context | 354 numeric reference checks matched | DAX pending |
| Product rankings | Labels repeat across stages | Medium | Single-stage selection and stage-specific key identity; all identifiers text | 1,393 distinct labels, 2,836 keys; no stage-level case-insensitive collisions | Implementation pending |
| Date coverage flag | Known zero-cart days may mislead report readers | High | Add warning/flag to existing Date dimension or visual annotation; keep primary dates | Exact affected-date list confirmed | Implementation pending |
| Acceptance cases | SQL references must be reproduced in report | High | Check full-period and three December filters, zero-denominator and filter scope | All 18 filtered metrics matched SQL/CSV | DAX pending |

## 4. Optional improvements (not prerequisites)

- Additional automated test harness, scheduled materializations or new export tables are unnecessary for Version A. Existing validations cover current scope.
- Do not resessionize by an arbitrary inactivity threshold, reassign acquisition labels or attempt product identity repair without new evidence.
- A separate coverage dataset is unnecessary; the known 18 dates can be flagged using the existing Date dimension during Phase 10.
- No repository cleanup is needed at present. The owner's Git status output was empty; only .gitignore and README.md appeared as root files. The archive's current root and all 11 supplied main-branch commit root trees contained no unexpected filename beginning with "e product performance and validate stage-specific product metrics". Its historical origin cannot be determined; no file was removed.

## 5. Final validation inventory

| Phase 9 step | Result |
|---|---|
| 9.1 schemas | 4/4 PASS |
| 9.2 session/history | 18/18 PASS |
| 9.3 grain and constraints | 4/4 PASS |
| 9.4 reconciliations | 6/6 PASS |
| 9.5 native product grain | 13/13 PASS |
| 9.6 product-view coverage | 8/8 PASS |
| 9.7 ordered funnel | 17/17 PASS |
| 9.8 cart coverage | WARN, baseline PASS |
| 9.9 totals | 28/28 PASS |
| 9.10 session references | 15 rows verified |
| 9.11 acquisition references | 5 rows verified |
| 9.12 customer references | 2 rows verified |
| 9.13 stage references | 4/4 PASS |

| Dataset | Rows | Columns | Observation days |
|---|---:|---:|---:|
| Channel | 1,376 | 8 | 92 |
| Customer | 552 | 10 | 92 |
| Product | 83,275 | 14 | 92 |
| Funnel | 552 | 9 | 92 |

The three session exports reconcile to 360,129 sessions, 77,020 view sessions and 4,848 purchasing sessions. The strict funnel has 14,380 carts, 5,187 checkouts and 2,778 completions (3.61%/views); general session purchase rate is 1.35%. The product export has 3,414,154 event-product occurrences and 3,507,121 retained item entries. The exact filtered test cases are recorded in [KPI definitions](kpi_definitions.md).

## 6. Documentation and sign-off

Documentation updates: data README (final validation, source and metadata limitations); KPI definitions (coverage sensitivity, filter scope and confirmed filtered tests); business findings (customer behavior, integrated interpretation and limitations); root README (phase status only). No numeric SQL baselines changed. The fuller final README and dashboard details remain for the report finalization phase.

**Ready for Phase 10:** Yes. Apply these documentation changes to the existing repository. Retain the eight scripts and four validated exports, and implement Version A with the stated filter boundaries, reference tests and data-quality warnings. The observed dataset limitations remain; they are not reasons to fabricate, drop or relabel source records.

## Appendix A — Supplementary pre-Power BI audit queries

The queries below are read-only GoogleSQL diagnostics for the existing BigQuery project and `ecommerce_analytics` dataset. They must not be used to replace the eight validated SQL scripts, refresh analytical views, or change the CSVs.

**Provenance:** A2.1, A3.1 and A6.1–A6.3 reproduce the exact query text supplied during the final audit, for which the project owner provided successful BigQuery screenshots. A1.1 is a reconstructed equivalent based on the saved result CSV, the source schema and validated session key logic; its original executed text was not available to the reviewer. A1.2 reproduces the restricted-date calculation from the validated funnel CSV as SQL; prior SQL execution of this particular text is not established. These two reconstructions are explicitly distinguished from the executed text. The original A1.1 statement can be recovered from BigQuery job history and substituted here without altering the analytical pipeline. No supplementary statement was executed by the reviewer.

### A1.1 — Raw-source November cart-event reconciliation (reconstructed equivalent; not rerun)

Original evidence: `job_pPBnKKCXIxS94VdKwU5PuZYkhBiP.csv` (30 rows). The full source suffix range is intentional, so that cart events crossing a month boundary are mapped to their actual reconstructed session date. The daily calendar totals and mapped session-date totals are compared separately; never compare them as if they were the same grouping. The mapping applies the clean-event eligibility criteria, using the same composite key without modifying either view. Unmapped raw events include events that cannot be assigned to an eligible reconstructed session.

```sql
WITH raw_cart_events AS (
    SELECT
        SAFE.PARSE_DATE('%Y%m%d', event_date) AS event_day,
        user_pseudo_id,
        (
            SELECT ep.value.int_value
            FROM UNNEST(event_params) AS ep
            WHERE ep.key = 'ga_session_id'
        ) AS ga_session_id,
        event_timestamp
    FROM
        `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
    WHERE
        _TABLE_SUFFIX BETWEEN '20201101' AND '20210131'
        AND event_name = 'add_to_cart'
),
mapped_raw_cart_events AS (
    SELECT
        r.event_day,
        s.session_date,
        s.session_key
    FROM raw_cart_events AS r
    LEFT JOIN ecommerce_analytics.v_sessions AS s
        ON s.session_key = TO_JSON_STRING(
            STRUCT(r.user_pseudo_id AS user_pseudo_id,
                   r.ga_session_id AS ga_session_id)
        )
        AND LOWER(TRIM(COALESCE(r.user_pseudo_id, '')))
            NOT IN ('', '<other>', '(data deleted)', '(not set)')
        AND r.ga_session_id > 0
        AND r.event_day IS NOT NULL
        AND r.event_timestamp > 0
),
raw_by_event_date AS (
    SELECT
        event_day AS date,
        COUNT(*) AS raw_cart_events_on_event_date,
        COUNTIF(session_key IS NULL) AS unmapped_raw_cart_events
    FROM mapped_raw_cart_events
    GROUP BY event_day
),
clean_by_event_date AS (
    SELECT
        event_day AS date,
        COUNT(*) AS clean_cart_events_on_event_date
    FROM ecommerce_analytics.v_clean_events
    WHERE event_name = 'add_to_cart'
    GROUP BY event_day
),
raw_by_session_date AS (
    SELECT
        session_date AS date,
        COUNT(*) AS raw_carts_mapped_to_session_date
    FROM mapped_raw_cart_events
    WHERE session_key IS NOT NULL
    GROUP BY session_date
),
retained_by_session_date AS (
    SELECT
        session_date AS date,
        SUM(add_to_cart_events) AS retained_cart_events_on_session_date,
        COUNT(*) AS sessions,
        COUNTIF(checkout_events > 0) AS checkout_sessions,
        COUNTIF(has_purchase) AS purchasing_sessions
    FROM ecommerce_analytics.v_sessions
    GROUP BY session_date
),
november_dates AS (
    SELECT date
    FROM UNNEST(GENERATE_DATE_ARRAY(
        DATE '2020-11-01', DATE '2020-11-30'
    )) AS date
)
SELECT
    d.date,
    COALESCE(r.raw_cart_events_on_event_date, 0)
        AS raw_cart_events_on_event_date,
    COALESCE(c.clean_cart_events_on_event_date, 0)
        AS clean_cart_events_on_event_date,
    COALESCE(r.unmapped_raw_cart_events, 0)
        AS unmapped_raw_cart_events,
    COALESCE(m.raw_carts_mapped_to_session_date, 0)
        AS raw_carts_mapped_to_session_date,
    COALESCE(s.retained_cart_events_on_session_date, 0)
        AS retained_cart_events_on_session_date,
    COALESCE(s.sessions, 0) AS sessions,
    COALESCE(s.checkout_sessions, 0) AS checkout_sessions,
    COALESCE(s.purchasing_sessions, 0) AS purchasing_sessions,
    CASE
        WHEN d.date BETWEEN DATE '2020-11-02' AND DATE '2020-11-15'
          OR d.date BETWEEN DATE '2020-11-21' AND DATE '2020-11-24'
        THEN 'affected_date'
        ELSE 'other_date'
    END AS coverage_group
FROM november_dates AS d
LEFT JOIN raw_by_event_date AS r USING (date)
LEFT JOIN clean_by_event_date AS c USING (date)
LEFT JOIN raw_by_session_date AS m USING (date)
LEFT JOIN retained_by_session_date AS s USING (date)
ORDER BY d.date;
```

Expected reconciliation from the actual original CSV: November raw and clean event-date totals equal 7,674; raw mapped and retained session-date totals equal 7,678; zero unmapped November raw cart events; both pairs agree on every November date. The 18 affected dates have zero raw, clean, mapped and retained carts, 61,758 sessions, 2,542 unsequenced checkout sessions and 814 purchasing sessions. The cause is unknown.

### A1.2 — Observed funnel coverage sensitivity (SQL equivalent of CSV calculation; not rerun)

```sql
WITH flagged AS (
    SELECT
        *,
        date BETWEEN DATE '2020-11-02' AND DATE '2020-11-15'
        OR date BETWEEN DATE '2020-11-21' AND DATE '2020-11-24'
            AS affected_date
    FROM ecommerce_analytics.v_conversion_funnel_daily
),
comparison AS (
    SELECT
        'all_dates' AS scope,
        COUNT(DISTINCT date) AS observation_days,
        SUM(sessions) AS sessions,
        SUM(views) AS views,
        SUM(carts) AS carts,
        SUM(checkouts) AS checkouts,
        SUM(purchases) AS completed_funnels,
        SUM(purchasing_sessions) AS purchasing_sessions
    FROM flagged

    UNION ALL

    SELECT
        'excluding_18_affected_dates',
        COUNT(DISTINCT date),
        SUM(sessions),
        SUM(views),
        SUM(carts),
        SUM(checkouts),
        SUM(purchases),
        SUM(purchasing_sessions)
    FROM flagged
    WHERE NOT affected_date
)
SELECT
    *,
    100 * SAFE_DIVIDE(completed_funnels, views)
        AS strict_view_to_purchase_pct,
    100 * SAFE_DIVIDE(views - carts, views)
        AS observed_view_to_cart_dropoff_pct
FROM comparison
ORDER BY scope;
```

Expected: full-period 77,020 views and 2,778 completions (3.61% conversion; 81.33% observed view-to-cart drop-off); restricted 62,362 views and 2,778 completions (4.45%; 76.94%). This is a sensitivity comparison, not a corrected conversion metric.

### A2.1 — Final session integrity diagnostic (original supplied SQL)

```sql
WITH event_profiles AS (
    SELECT
        session_key,

        ARRAY_AGG(
            event_day
            ORDER BY event_timestamp, event_day
            LIMIT 1
        )[OFFSET(0)] AS earliest_event_date,

        COUNT(DISTINCT ga_session_number)
            AS distinct_ga_session_numbers

    FROM
        ecommerce_analytics.v_clean_events

    GROUP BY
        session_key
)

SELECT
    COUNT(*) AS total_sessions,

    COUNT(DISTINCT s.session_key)
        AS unique_sessions,

    COUNTIF(
        s.session_key IS DISTINCT FROM
        TO_JSON_STRING(
            STRUCT(s.user_pseudo_id, s.ga_session_id)
        )
    ) AS invalid_session_keys,

    COUNTIF(
        s.session_date IS DISTINCT FROM
        e.earliest_event_date
    ) AS session_date_mismatches,

    COUNTIF(
        e.distinct_ga_session_numbers > 1
    ) AS sessions_with_conflicting_ga_numbers,

    COUNTIF(
        s.session_start_events = 0
    ) AS sessions_without_start,

    COUNTIF(
        s.session_start_events > 1
    ) AS sessions_with_repeated_start,

    COUNTIF(
        s.last_event_date > s.session_date
    ) AS cross_date_sessions,

    COUNTIF(
        s.observed_duration_seconds > 86400
    ) AS unusually_long_sessions,

    COUNTIF(
        s.observed_duration_seconds > 86400
        AND s.has_purchase
    ) AS unusually_long_purchasing_sessions,

    COUNTIF(
        s.observed_duration_seconds > 86400
        AND f.completed_funnel
    ) AS unusually_long_completed_funnels

FROM
    ecommerce_analytics.v_session_history AS s

LEFT JOIN
    event_profiles AS e
    USING (session_key)

LEFT JOIN
    ecommerce_analytics.v_session_funnel AS f
    USING (session_key);
```

Observed results: 360,129 rows/keys; zero invalid keys, date mismatches or conflicting within-session GA numbers; 5,272 without start, 105 repeated starts, 845 cross-date, 3 unusually long, zero unusually long purchasing sessions. The final completion column was not visible, but the verified nested-funnel constraint implies zero.

### A3.1 — Visitor acquisition consistency and mixed acquisition coverage (original supplied SQL)

```sql
WITH visitor_acquisition AS (
    SELECT
        user_pseudo_id,

        COUNT(*) AS sessions,

        COUNT(
            DISTINCT IF(
                acquisition_status = 'usable',
                TO_JSON_STRING(
                    STRUCT(
                        acquisition_source,
                        acquisition_medium
                    )
                ),
                NULL
            )
        ) AS distinct_usable_pairs,

        COUNTIF(
            acquisition_status = 'usable'
        ) AS usable_sessions,

        COUNTIF(
            acquisition_status = 'unknown_or_masked'
        ) AS unknown_sessions,

        COUNTIF(
            acquisition_status = 'ambiguous'
        ) AS ambiguous_sessions

    FROM
        ecommerce_analytics.v_session_history

    GROUP BY
        user_pseudo_id
)

SELECT
    COUNT(*) AS observed_visitors,

    SUM(sessions) AS total_sessions,

    SUM(usable_sessions) AS usable_acquisition_sessions,

    SUM(unknown_sessions) AS unknown_acquisition_sessions,

    SUM(ambiguous_sessions) AS ambiguous_acquisition_sessions,

    COUNTIF(
        distinct_usable_pairs = 0
    ) AS visitors_without_usable_acquisition,

    COUNTIF(
        distinct_usable_pairs = 1
    ) AS visitors_with_one_usable_pair,

    COUNTIF(
        distinct_usable_pairs > 1
    ) AS visitors_with_conflicting_usable_pairs,

    COUNTIF(
        usable_sessions > 0
        AND unknown_sessions > 0
    ) AS visitors_with_mixed_acquisition_coverage,

    SUM(
        IF(
            distinct_usable_pairs > 1,
            sessions,
            0
        )
    ) AS sessions_of_visitors_with_conflicting_pairs

FROM
    visitor_acquisition;
```

Observed output, in column order: 270,154; 360,129; 240,603; 119,526; 0; 73,263; 176,667; 20,224; 27,810; 74,439. Mixed coverage can overlap with conflicting usable pairs; do not sum these two visitor counts. These are recorded acquisition classifications by observed session, not verified original or session attribution.

### A6.1 — December 2020, mobile, returning sessions (original supplied SQL)

```sql
SELECT
    SUM(sessions) AS sessions,
    SUM(views) AS views,
    SUM(carts) AS carts,
    SUM(checkouts) AS checkouts,
    SUM(purchases) AS completed_funnels,
    SUM(purchasing_sessions) AS purchasing_sessions,

    ROUND(
        100 * SAFE_DIVIDE(
            SUM(purchases),
            SUM(views)
        ), 2
    ) AS strict_conversion_pct,

    ROUND(
        100 * SAFE_DIVIDE(
            SUM(purchasing_sessions),
            SUM(sessions)
        ), 2
    ) AS session_purchase_pct

FROM
    ecommerce_analytics.v_conversion_funnel_daily

WHERE
    date BETWEEN DATE '2020-12-01'
             AND DATE '2020-12-31'
    AND device = 'mobile'
    AND visitor_segment = 'returning';
```

Observed: 13,545 sessions; 3,517 views; 1,291 carts; 558 checkouts; 361 completions; 513 purchasing sessions; 10.26% strict conversion; 3.79% purchase rate.

### A6.2 — December 2020, mobile, all acquisition groups (original supplied SQL)

```sql
SELECT
    SUM(sessions) AS sessions,
    SUM(product_view_sessions) AS product_view_sessions,
    SUM(purchasing_sessions) AS purchasing_sessions,

    ROUND(
        100 * SAFE_DIVIDE(
            SUM(purchasing_sessions),
            SUM(sessions)
        ), 2
    ) AS session_purchase_pct

FROM
    ecommerce_analytics.v_channel_performance_daily

WHERE
    date BETWEEN DATE '2020-12-01'
             AND DATE '2020-12-31'
    AND device = 'mobile';
```

Observed: 52,896 sessions; 11,037 view sessions; 850 purchasing sessions; 1.61% purchase rate.

### A6.3 — December 2020, purchase-stage products (original supplied SQL)

```sql
SELECT
    COUNT(DISTINCT product_stage_key) AS stage_products,

    SUM(product_sessions) AS session_product_pairs,

    SUM(product_event_count) AS product_event_occurrences,

    SUM(item_entries) AS retained_item_entries,

    SUM(eligible_purchase_item_entries)
        AS eligible_purchase_item_entries,

    SUM(recorded_units_eligible_purchase_subset)
        AS recorded_units_eligible_purchase_subset

FROM
    ecommerce_analytics.v_product_performance_daily

WHERE
    date BETWEEN DATE '2020-12-01'
             AND DATE '2020-12-31'
    AND event_name = 'purchase';
```

Observed: 647 stage products; 6,397 session-product pairs; 6,739 event-product occurrences; 6,774 item entries; 6,572 eligible entries; 9,900 recorded eligible-subset units.

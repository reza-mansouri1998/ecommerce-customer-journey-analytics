-- Phase 6: Customer Behavior and Segmentation
-- File: 05_customer_behavior.sql
--
-- Dependencies:
-- ecommerce_analytics.v_clean_events
-- ecommerce_analytics.v_sessions
-- ecommerce_analytics.v_session_history
--
-- Observation period: 2020-11-01 to 2021-01-31
-- Visitor identity: user_pseudo_id
-- Segments describe visits within the observed period, not lifetime customers.
-- Purchase conversion = purchasing sessions / eligible sessions.
-- Product view events are not the same as item array entries.


-- Step 6.1: Analyse overall customer behavior

SELECT
    COUNT(DISTINCT user_pseudo_id) AS distinct_visitor_ids,

    COUNT(*) AS total_sessions,

    SAFE_DIVIDE(
        COUNT(*),
        COUNT(DISTINCT user_pseudo_id)
    ) AS sessions_per_visitor,

    SUM(product_view_events) AS total_product_view_events,

    COUNTIF(has_product_view) AS product_view_sessions,

    SAFE_DIVIDE(
        SUM(product_view_events),
        COUNT(*)
    ) AS product_views_per_session,

    COUNTIF(has_purchase) AS purchasing_sessions,

    100 * SAFE_DIVIDE(
        COUNTIF(has_purchase),
        COUNT(*)
    ) AS purchase_conversion_pct,

    COUNTIF(visitor_segment = 'first_observed')
        AS first_observed_sessions,

    COUNTIF(visitor_segment = 'returning')
        AS returning_sessions,

    100 * SAFE_DIVIDE(
        COUNTIF(visitor_segment = 'returning'),
        COUNT(*)
    ) AS returning_session_share_pct

FROM
    ecommerce_analytics.v_session_history;


-- Step 6.2: Analyse visit frequency across identifiable visitors
-- Frequency is calculated over the full observation period.

WITH visitor_frequency AS (

    SELECT
        user_pseudo_id,

        COUNT(*) AS observed_sessions,

        COUNTIF(has_purchase) AS purchasing_sessions

    FROM
        ecommerce_analytics.v_session_history

    GROUP BY
        user_pseudo_id

),

frequency_groups AS (

    SELECT
        LEAST(observed_sessions, 5) AS frequency_order,

        CASE
            WHEN observed_sessions >= 5 THEN '5+'
            ELSE CAST(observed_sessions AS STRING)
        END AS visit_frequency,

        COUNT(*) AS distinct_visitor_ids,

        SUM(observed_sessions) AS total_sessions,

        SUM(purchasing_sessions) AS purchasing_sessions,

        COUNTIF(purchasing_sessions > 0) AS purchasing_visitor_ids

    FROM
        visitor_frequency

    GROUP BY
        frequency_order,
        visit_frequency

)

SELECT
    visit_frequency,

    distinct_visitor_ids,

    total_sessions,

    100 * SAFE_DIVIDE(
        distinct_visitor_ids,
        SUM(distinct_visitor_ids) OVER ()
    ) AS visitor_share_pct,

    SAFE_DIVIDE(
        total_sessions,
        distinct_visitor_ids
    ) AS sessions_per_visitor,

    purchasing_sessions,

    purchasing_visitor_ids,

    100 * SAFE_DIVIDE(
        purchasing_sessions,
        total_sessions
    ) AS session_purchase_conversion_pct

FROM
    frequency_groups

ORDER BY
    frequency_order;


-- Step 6.3: Create session-level product engagement view
-- Use item IDs only within view_item events.
-- Earlier checks showed that IDs can change between view and purchase.
-- LEFT JOIN retains view events without items.
-- Phase 3 found no repeated event name at the same timestamp within a session.
-- Therefore distinct view timestamps identify view events in this sample.

CREATE OR REPLACE VIEW
    ecommerce_analytics.v_session_product_engagement AS

WITH viewed_items AS (

    SELECT
        e.session_key,

        e.event_timestamp,

        CASE
            WHEN i.item_id IS NULL
                OR LOWER(TRIM(i.item_id)) IN (
                    '',
                    '(not set)',
                    '<other>',
                    '(data deleted)'
                )
                THEN NULL

            ELSE TRIM(i.item_id)
        END AS usable_product_id

    FROM
        ecommerce_analytics.v_clean_events AS e

    LEFT JOIN
        UNNEST(e.items) AS i
        ON TRUE

    WHERE
        e.event_name = 'view_item'

),

session_product_engagement AS (

    SELECT
        session_key,

        COUNT(DISTINCT event_timestamp)
            AS observed_view_events,

        COUNT(DISTINCT IF(
            usable_product_id IS NOT NULL,
            event_timestamp,
            NULL
        )) AS view_events_with_usable_product_id,

        COUNT(DISTINCT usable_product_id)
            AS distinct_observed_viewed_product_ids

    FROM
        viewed_items

    GROUP BY
        session_key

)

SELECT
    s.session_key,

    COALESCE(p.observed_view_events, 0)
        AS observed_view_events,

    COALESCE(p.view_events_with_usable_product_id, 0)
        AS view_events_with_usable_product_id,

    COALESCE(p.distinct_observed_viewed_product_ids, 0)
        AS distinct_observed_viewed_product_ids

FROM
    ecommerce_analytics.v_sessions AS s

LEFT JOIN
    session_product_engagement AS p
    ON s.session_key = p.session_key;


-- Step 6.4: Validate session-level product engagement
-- Zero observed IDs may mean no views or missing/masked item data.
-- Compare view-event counts to the original session metrics.

SELECT
    COUNT(*) AS joined_rows,

    COUNT(DISTINCT s.session_key) AS unique_sessions,

    COUNTIF(p.session_key IS NULL)
        AS sessions_without_engagement_row,

    COUNTIF(
        s.product_view_events IS DISTINCT FROM p.observed_view_events
    ) AS view_event_count_mismatches,

    SUM(s.product_view_events) AS total_product_view_events,

    SUM(p.view_events_with_usable_product_id)
        AS view_events_with_usable_product_id,

    COUNTIF(s.has_product_view)
        AS product_view_sessions,

    COUNTIF(p.distinct_observed_viewed_product_ids > 0)
        AS sessions_with_usable_viewed_product_ids,

    COUNTIF(
        s.has_product_view
        AND p.distinct_observed_viewed_product_ids = 0
    ) AS view_sessions_without_usable_product_id,

    SUM(p.distinct_observed_viewed_product_ids)
        AS sum_distinct_observed_viewed_product_ids,

    COUNTIF(
        p.view_events_with_usable_product_id > s.product_view_events
        OR (
            p.distinct_observed_viewed_product_ids > 0
            AND NOT s.has_product_view
        )
        OR (
            (p.view_events_with_usable_product_id > 0)
            IS DISTINCT FROM
            (p.distinct_observed_viewed_product_ids > 0)
        )
    ) AS invalid_engagement_rows

FROM
    ecommerce_analytics.v_session_history AS s

LEFT JOIN
    ecommerce_analytics.v_session_product_engagement AS p
    ON s.session_key = p.session_key;


-- Step 6.5: Compare first-observed and returning visits
-- Distinct visitor IDs can overlap across segments.
-- Do not sum group-level distinct visitor counts.

WITH segment_behavior AS (

    SELECT
        s.visitor_segment,

        COUNT(DISTINCT s.user_pseudo_id) AS distinct_visitor_ids,

        COUNT(*) AS total_sessions,

        COUNTIF(s.has_product_view) AS product_view_sessions,

        SUM(s.product_view_events) AS total_product_view_events,

        COUNTIF(s.has_purchase) AS purchasing_sessions,

        COUNTIF(p.distinct_observed_viewed_product_ids > 0)
            AS sessions_with_usable_viewed_product_ids,

        SUM(p.distinct_observed_viewed_product_ids)
            AS sum_distinct_observed_viewed_product_ids

    FROM
        ecommerce_analytics.v_session_history AS s

    LEFT JOIN
        ecommerce_analytics.v_session_product_engagement AS p
        ON s.session_key = p.session_key

    GROUP BY
        s.visitor_segment

)

SELECT
    *,

    100 * SAFE_DIVIDE(
        total_sessions,
        SUM(total_sessions) OVER ()
    ) AS session_share_pct,

    SAFE_DIVIDE(
        total_sessions,
        distinct_visitor_ids
    ) AS sessions_per_visitor_in_segment,

    SAFE_DIVIDE(
        total_product_view_events,
        total_sessions
    ) AS product_views_per_session,

    SAFE_DIVIDE(
        sum_distinct_observed_viewed_product_ids,
        total_sessions
    ) AS observed_distinct_viewed_ids_per_session,

    100 * SAFE_DIVIDE(
        sessions_with_usable_viewed_product_ids,
        product_view_sessions
    ) AS product_id_coverage_pct,

    100 * SAFE_DIVIDE(
        purchasing_sessions,
        total_sessions
    ) AS purchase_conversion_pct

FROM
    segment_behavior

ORDER BY
    total_sessions DESC;


-- Step 6.6: Compare visitor segments across device categories

SELECT
    s.device_category,

    s.visitor_segment,

    COUNT(DISTINCT s.user_pseudo_id) AS distinct_visitor_ids,

    COUNT(*) AS total_sessions,

    SUM(s.product_view_events) AS total_product_view_events,

    COUNTIF(s.has_product_view) AS product_view_sessions,

    COUNTIF(s.has_purchase) AS purchasing_sessions,

    COUNTIF(p.distinct_observed_viewed_product_ids > 0)
        AS sessions_with_usable_viewed_product_ids,

    SUM(p.distinct_observed_viewed_product_ids)
        AS sum_distinct_observed_viewed_product_ids,

    SAFE_DIVIDE(
        SUM(s.product_view_events),
        COUNT(*)
    ) AS product_views_per_session,

    SAFE_DIVIDE(
        SUM(p.distinct_observed_viewed_product_ids),
        COUNT(*)
    ) AS observed_distinct_viewed_ids_per_session,

    100 * SAFE_DIVIDE(
        COUNTIF(p.distinct_observed_viewed_product_ids > 0),
        COUNTIF(s.has_product_view)
    ) AS product_id_coverage_pct,

    100 * SAFE_DIVIDE(
        COUNTIF(s.has_product_view),
        COUNT(*)
    ) AS product_view_session_rate_pct,

    100 * SAFE_DIVIDE(
        COUNTIF(s.has_purchase),
        COUNT(*)
    ) AS purchase_conversion_pct

FROM
    ecommerce_analytics.v_session_history AS s

LEFT JOIN
    ecommerce_analytics.v_session_product_engagement AS p
    ON s.session_key = p.session_key

GROUP BY
    s.device_category,
    s.visitor_segment

ORDER BY
    s.device_category,
    s.visitor_segment;


-- Step 6.7: Create daily customer behavior export view
-- Grain: one row per session date, device and visitor segment.
-- Export additive metrics only, without raw visitor IDs.
-- Distinct IDs are counted within each session before summing.
-- Their sum is not the number of unique products across all sessions.

CREATE OR REPLACE VIEW
    ecommerce_analytics.v_customer_behavior_daily AS

SELECT
    s.session_date AS date,

    s.device_category AS device,

    s.visitor_segment,

    COUNT(*) AS sessions,

    SUM(s.product_view_events) AS product_view_events,

    COUNTIF(s.has_product_view) AS product_view_sessions,

    COUNTIF(s.has_purchase) AS purchasing_sessions,

    SUM(p.distinct_observed_viewed_product_ids)
        AS sum_distinct_observed_viewed_product_ids,

    COUNTIF(p.distinct_observed_viewed_product_ids > 0)
        AS sessions_with_usable_viewed_product_ids,

    SUM(p.view_events_with_usable_product_id)
        AS view_events_with_usable_product_id

FROM
    ecommerce_analytics.v_session_history AS s

LEFT JOIN
    ecommerce_analytics.v_session_product_engagement AS p
    ON s.session_key = p.session_key

GROUP BY
    date,
    device,
    visitor_segment;


-- Step 6.8: Validate the customer behavior export
-- Reconcile against validated Phase 4 totals and engagement results.

WITH export_checks AS (

    SELECT
        COUNT(*) AS export_rows,

        COUNT(DISTINCT TO_JSON_STRING(
            STRUCT(date, device, visitor_segment)
        )) AS unique_grain_rows,

        COUNT(DISTINCT date) AS observation_days,

        MIN(date) AS first_date,

        MAX(date) AS last_date,

        COALESCE(SUM(sessions), 0) AS total_sessions,

        COALESCE(SUM(product_view_events), 0)
            AS total_product_view_events,

        COALESCE(SUM(product_view_sessions), 0)
            AS total_product_view_sessions,

        COALESCE(SUM(purchasing_sessions), 0)
            AS total_purchasing_sessions,

        COALESCE(SUM(IF(visitor_segment = 'first_observed', sessions, 0)), 0)
            AS first_observed_sessions,

        COALESCE(SUM(IF(visitor_segment = 'returning', sessions, 0)), 0)
            AS returning_sessions,

        COALESCE(SUM(IF(device = 'desktop', sessions, 0)), 0)
            AS desktop_sessions,

        COALESCE(SUM(IF(device = 'mobile', sessions, 0)), 0)
            AS mobile_sessions,

        COALESCE(SUM(IF(device = 'tablet', sessions, 0)), 0)
            AS tablet_sessions,

        COALESCE(SUM(sum_distinct_observed_viewed_product_ids), 0)
            AS total_distinct_viewed_ids,

        COALESCE(SUM(sessions_with_usable_viewed_product_ids), 0)
            AS covered_sessions,

        COALESCE(SUM(view_events_with_usable_product_id), 0)
            AS covered_view_events,

        COUNTIF(
            date IS NULL
            OR device IS NULL
            OR visitor_segment IS NULL
        ) AS missing_dimension_rows,

        COUNTIF(
            device NOT IN ('desktop', 'mobile', 'tablet')
            OR visitor_segment NOT IN ('first_observed', 'returning')
        ) AS unexpected_dimension_rows,

        COUNTIF(
            sessions IS NULL
            OR product_view_events IS NULL
            OR product_view_sessions IS NULL
            OR purchasing_sessions IS NULL
            OR sum_distinct_observed_viewed_product_ids IS NULL
            OR sessions_with_usable_viewed_product_ids IS NULL
            OR view_events_with_usable_product_id IS NULL
            OR sessions <= 0
            OR product_view_sessions < 0
            OR purchasing_sessions < 0
            OR product_view_events < product_view_sessions
            OR product_view_sessions > sessions
            OR purchasing_sessions > sessions
            OR sessions_with_usable_viewed_product_ids < 0
            OR sessions_with_usable_viewed_product_ids > product_view_sessions
            OR sum_distinct_observed_viewed_product_ids
                < sessions_with_usable_viewed_product_ids
            OR view_events_with_usable_product_id
                < sessions_with_usable_viewed_product_ids
            OR view_events_with_usable_product_id > product_view_events
            OR (
                (sum_distinct_observed_viewed_product_ids > 0)
                IS DISTINCT FROM
                (sessions_with_usable_viewed_product_ids > 0)
            )
        ) AS invalid_metric_rows

    FROM
        ecommerce_analytics.v_customer_behavior_daily

),

engagement_checks AS (

    SELECT
        COUNT(*) AS engagement_rows,

        COUNT(DISTINCT session_key) AS unique_engagement_sessions,

        COALESCE(SUM(observed_view_events), 0)
            AS observed_view_events,

        COALESCE(SUM(distinct_observed_viewed_product_ids), 0)
            AS total_distinct_viewed_ids,

        COUNTIF(distinct_observed_viewed_product_ids > 0)
            AS covered_sessions,

        COALESCE(SUM(view_events_with_usable_product_id), 0)
            AS covered_view_events

    FROM
        ecommerce_analytics.v_session_product_engagement

),

validation_results AS (

    SELECT
        check_result.check_name,
        check_result.violations

    FROM
        export_checks AS e

    CROSS JOIN
        engagement_checks AS p

    CROSS JOIN UNNEST([

        STRUCT(
            'duplicate_grain_rows' AS check_name,
            e.export_rows - e.unique_grain_rows AS violations
        ),

        STRUCT('session_count_difference', ABS(e.total_sessions - 360129)),

        STRUCT('product_view_event_difference', ABS(e.total_product_view_events - 386068)),

        STRUCT('product_view_session_difference', ABS(e.total_product_view_sessions - 77020)),

        STRUCT('purchasing_session_difference', ABS(e.total_purchasing_sessions - 4848)),

        STRUCT('first_observed_session_difference', ABS(e.first_observed_sessions - 270154)),

        STRUCT('returning_session_difference', ABS(e.returning_sessions - 89975)),

        STRUCT('desktop_session_difference', ABS(e.desktop_sessions - 208942)),

        STRUCT('mobile_session_difference', ABS(e.mobile_sessions - 143185)),

        STRUCT('tablet_session_difference', ABS(e.tablet_sessions - 8002)),

        STRUCT('observation_day_difference', ABS(e.observation_days - 92)),

        STRUCT(
            'invalid_date_coverage',
            IF(
                e.first_date = DATE '2020-11-01'
                AND e.last_date = DATE '2021-01-31',
                0,
                1
            )
        ),

        STRUCT('missing_dimension_rows', e.missing_dimension_rows),

        STRUCT('unexpected_dimension_rows', e.unexpected_dimension_rows),

        STRUCT('invalid_metric_rows', e.invalid_metric_rows),

        STRUCT('engagement_session_difference', ABS(p.engagement_rows - 360129)),

        STRUCT('duplicate_engagement_rows', p.engagement_rows - p.unique_engagement_sessions),

        STRUCT('engagement_view_event_difference', ABS(p.observed_view_events - 386068)),

        STRUCT('distinct_viewed_id_sum_difference', ABS(e.total_distinct_viewed_ids - p.total_distinct_viewed_ids)),

        STRUCT('covered_session_difference', ABS(e.covered_sessions - p.covered_sessions)),

        STRUCT('covered_view_event_difference', ABS(e.covered_view_events - p.covered_view_events))

    ]) AS check_result

)

SELECT
    check_name,

    violations,

    CASE
        WHEN violations = 0 THEN 'PASS'
        ELSE 'FAIL'
    END AS validation_status

FROM
    validation_results

ORDER BY
    check_name;


-- Step 6.9: Export customer behavior dataset
-- Export only this final result as data/customer_behavior.csv.
-- Calculate filtered ratios from additive metrics in Power BI.

SELECT
    date,

    device,

    visitor_segment,

    sessions,

    product_view_events,

    product_view_sessions,

    purchasing_sessions,

    sum_distinct_observed_viewed_product_ids,

    sessions_with_usable_viewed_product_ids,

    view_events_with_usable_product_id

FROM
    ecommerce_analytics.v_customer_behavior_daily

ORDER BY
    date,
    device,
    visitor_segment;

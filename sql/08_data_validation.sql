-- Phase 9: Analytical Data Validation
-- File: 08_data_validation.sql
--
-- Run after SQL files 01-07 in the same BigQuery project.
-- Dependencies: ecommerce_analytics views created in Phases 4-8.
-- Observation window: 2020-11-01 to 2021-01-31 (92 days).
-- This script is read-only: it does not recreate views or change data.
-- All PASS/FAIL checks compare actual results with earlier observed
-- baselines or independently aggregated upstream records.
-- A baseline difference is a reason to investigate, not to discard rows.
-- WARN denotes a documented coverage limitation, not a SQL error.
-- The local CSV files are not accessible to BigQuery: compare their
-- row counts and additive metric totals with the reference results.
-- No unique visitor, order, revenue or same-product conversion KPI is
-- inferred from these session-level and stage-specific aggregates.


-- Step 9.1: Validate the four Power BI export schemas
-- Verify exact column names, data types and column positions.

WITH expected_schema AS (

    SELECT * FROM UNNEST([
        STRUCT('v_channel_performance_daily' AS table_name, 'date' AS column_name, 1 AS ordinal_position, 'DATE' AS data_type),
        STRUCT('v_channel_performance_daily', 'acquisition_source', 2, 'STRING'),
        STRUCT('v_channel_performance_daily', 'acquisition_medium', 3, 'STRING'),
        STRUCT('v_channel_performance_daily', 'acquisition_status', 4, 'STRING'),
        STRUCT('v_channel_performance_daily', 'device', 5, 'STRING'),
        STRUCT('v_channel_performance_daily', 'sessions', 6, 'INT64'),
        STRUCT('v_channel_performance_daily', 'product_view_sessions', 7, 'INT64'),
        STRUCT('v_channel_performance_daily', 'purchasing_sessions', 8, 'INT64'),
        STRUCT('v_customer_behavior_daily', 'date', 1, 'DATE'),
        STRUCT('v_customer_behavior_daily', 'device', 2, 'STRING'),
        STRUCT('v_customer_behavior_daily', 'visitor_segment', 3, 'STRING'),
        STRUCT('v_customer_behavior_daily', 'sessions', 4, 'INT64'),
        STRUCT('v_customer_behavior_daily', 'product_view_events', 5, 'INT64'),
        STRUCT('v_customer_behavior_daily', 'product_view_sessions', 6, 'INT64'),
        STRUCT('v_customer_behavior_daily', 'purchasing_sessions', 7, 'INT64'),
        STRUCT('v_customer_behavior_daily', 'sum_distinct_observed_viewed_product_ids', 8, 'INT64'),
        STRUCT('v_customer_behavior_daily', 'sessions_with_usable_viewed_product_ids', 9, 'INT64'),
        STRUCT('v_customer_behavior_daily', 'view_events_with_usable_product_id', 10, 'INT64'),
        STRUCT('v_product_performance_daily', 'date', 1, 'DATE'),
        STRUCT('v_product_performance_daily', 'event_name', 2, 'STRING'),
        STRUCT('v_product_performance_daily', 'product_id', 3, 'STRING'),
        STRUCT('v_product_performance_daily', 'product_stage_key', 4, 'STRING'),
        STRUCT('v_product_performance_daily', 'product_name', 5, 'STRING'),
        STRUCT('v_product_performance_daily', 'product_label', 6, 'STRING'),
        STRUCT('v_product_performance_daily', 'product_name_status', 7, 'STRING'),
        STRUCT('v_product_performance_daily', 'product_category', 8, 'STRING'),
        STRUCT('v_product_performance_daily', 'product_category_status', 9, 'STRING'),
        STRUCT('v_product_performance_daily', 'product_sessions', 10, 'INT64'),
        STRUCT('v_product_performance_daily', 'product_event_count', 11, 'INT64'),
        STRUCT('v_product_performance_daily', 'item_entries', 12, 'INT64'),
        STRUCT('v_product_performance_daily', 'eligible_purchase_item_entries', 13, 'INT64'),
        STRUCT('v_product_performance_daily', 'recorded_units_eligible_purchase_subset', 14, 'INT64'),
        STRUCT('v_conversion_funnel_daily', 'date', 1, 'DATE'),
        STRUCT('v_conversion_funnel_daily', 'device', 2, 'STRING'),
        STRUCT('v_conversion_funnel_daily', 'visitor_segment', 3, 'STRING'),
        STRUCT('v_conversion_funnel_daily', 'sessions', 4, 'INT64'),
        STRUCT('v_conversion_funnel_daily', 'views', 5, 'INT64'),
        STRUCT('v_conversion_funnel_daily', 'carts', 6, 'INT64'),
        STRUCT('v_conversion_funnel_daily', 'checkouts', 7, 'INT64'),
        STRUCT('v_conversion_funnel_daily', 'purchases', 8, 'INT64'),
        STRUCT('v_conversion_funnel_daily', 'purchasing_sessions', 9, 'INT64')
    ])

),

actual_schema AS (

    SELECT
        table_name,
        column_name,
        ordinal_position,
        data_type
    FROM
        ecommerce_analytics.INFORMATION_SCHEMA.COLUMNS
    WHERE
        table_name IN ('v_channel_performance_daily', 'v_customer_behavior_daily', 'v_product_performance_daily', 'v_conversion_funnel_daily')

)

SELECT
    table_name,
    COUNTIF(
        e.column_name IS NULL
        OR a.column_name IS NULL
        OR e.ordinal_position IS DISTINCT FROM a.ordinal_position
        OR e.data_type IS DISTINCT FROM a.data_type
    ) AS violations,
    IF(COUNTIF(
        e.column_name IS NULL
        OR a.column_name IS NULL
        OR e.ordinal_position IS DISTINCT FROM a.ordinal_position
        OR e.data_type IS DISTINCT FROM a.data_type
    ) = 0, 'PASS', 'FAIL') AS validation_status

FROM
    expected_schema AS e
FULL OUTER JOIN
    actual_schema AS a
    USING (table_name, column_name)

GROUP BY
    table_name
ORDER BY
    table_name;

-- Step 9.2: Validate session reconstruction and visitor history
-- Re-aggregate cleaned events by session key before comparing.
-- Cross-date sessions remain assigned to their first observed event day.
-- First observed is not necessarily the visitor's first-ever visit.

WITH event_sessions AS (

    SELECT
        session_key,
        MIN(event_day) AS session_date,
        MAX(event_day) AS last_event_date,
        COUNT(*) AS total_events,
        MIN(event_timestamp) AS session_start_timestamp,
        MAX(event_timestamp) AS session_end_timestamp,
        COUNTIF(event_name = 'view_item') AS product_view_events,
        COUNTIF(event_name = 'add_to_cart') AS add_to_cart_events,
        COUNTIF(event_name = 'begin_checkout') AS checkout_events,
        COUNTIF(event_name = 'purchase') AS purchase_events
    FROM
        ecommerce_analytics.v_clean_events
    GROUP BY
        session_key

),

session_reconciliation AS (

    SELECT
        COUNTIF(
            e.session_key IS NULL OR s.session_key IS NULL
            OR e.session_date IS DISTINCT FROM s.session_date
            OR e.last_event_date IS DISTINCT FROM s.last_event_date
            OR e.total_events IS DISTINCT FROM s.total_events
            OR e.session_start_timestamp IS DISTINCT FROM s.session_start_timestamp
            OR e.session_end_timestamp IS DISTINCT FROM s.session_end_timestamp
            OR e.product_view_events IS DISTINCT FROM s.product_view_events
            OR e.add_to_cart_events IS DISTINCT FROM s.add_to_cart_events
            OR e.checkout_events IS DISTINCT FROM s.checkout_events
            OR e.purchase_events IS DISTINCT FROM s.purchase_events
            OR s.has_product_view IS DISTINCT FROM (e.product_view_events > 0)
            OR s.has_purchase IS DISTINCT FROM (e.purchase_events > 0)
        ) AS session_mismatches
    FROM
        event_sessions AS e
    FULL OUTER JOIN
        ecommerce_analytics.v_sessions AS s
        USING (session_key)

),

history_order AS (

    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY user_pseudo_id
            ORDER BY session_start_timestamp, ga_session_id
        ) AS expected_session_number
    FROM
        ecommerce_analytics.v_session_history

),

history_summary AS (

    SELECT
        COUNT(*) AS history_rows,
        COUNT(DISTINCT session_key) AS history_keys,
        COUNT(DISTINCT user_pseudo_id) AS observed_visitors,
        COUNTIF(visitor_segment = 'first_observed') AS first_sessions,
        COUNTIF(visitor_segment = 'returning') AS returning_sessions,
        COUNTIF(device_category IS NULL OR device_category NOT IN
            ('desktop', 'mobile', 'tablet')) AS invalid_devices,
        COUNTIF(
            session_key IS NULL OR user_pseudo_id IS NULL
            OR ga_session_id IS NULL OR ga_session_id <= 0
            OR observed_session_number IS DISTINCT FROM expected_session_number
            OR visitor_segment IS DISTINCT FROM IF(
                expected_session_number = 1, 'first_observed', 'returning'
            )
        ) AS invalid_history_rows,
        SUM(total_events) AS total_events,
        SUM(product_view_events) AS view_events,
        SUM(add_to_cart_events) AS cart_events,
        SUM(checkout_events) AS checkout_events,
        SUM(purchase_events) AS purchase_events,
        COUNTIF(has_product_view) AS view_sessions,
        COUNTIF(has_purchase) AS purchasing_sessions
    FROM
        history_order

),

clean_event_summary AS (

    SELECT
        SUM(total_events) AS clean_event_count
    FROM
        event_sessions

),

session_summary AS (

    SELECT
        COUNT(*) AS session_rows,
        COUNT(DISTINCT session_key) AS session_keys
    FROM
        ecommerce_analytics.v_sessions

),

history_reconciliation AS (

    SELECT
        COUNTIF(
            s.session_key IS NULL OR h.session_key IS NULL
            OR s.session_date IS DISTINCT FROM h.session_date
            OR s.user_pseudo_id IS DISTINCT FROM h.user_pseudo_id
            OR s.ga_session_id IS DISTINCT FROM h.ga_session_id
            OR s.session_start_timestamp IS DISTINCT FROM h.session_start_timestamp
            OR s.total_events IS DISTINCT FROM h.total_events
            OR s.product_view_events IS DISTINCT FROM h.product_view_events
            OR s.add_to_cart_events IS DISTINCT FROM h.add_to_cart_events
            OR s.checkout_events IS DISTINCT FROM h.checkout_events
            OR s.purchase_events IS DISTINCT FROM h.purchase_events
        ) AS history_mismatches
    FROM
        ecommerce_analytics.v_sessions AS s
    FULL OUTER JOIN
        ecommerce_analytics.v_session_history AS h
        USING (session_key)

)

SELECT
    check_name,
    actual,
    expected,
    ABS(actual - expected) AS violations,
    IF(actual IS NOT DISTINCT FROM expected, 'PASS', 'FAIL') AS validation_status

FROM
    history_summary
CROSS JOIN session_summary
CROSS JOIN clean_event_summary
CROSS JOIN session_reconciliation
CROSS JOIN history_reconciliation
CROSS JOIN
    UNNEST([
        STRUCT('session_rows' AS check_name, session_rows AS actual, 360129 AS expected),
        STRUCT('duplicate_session_keys', session_rows - session_keys, 0),
        STRUCT('history_rows', history_rows, 360129),
        STRUCT('duplicate_history_keys', history_rows - history_keys, 0),
        STRUCT('event_to_session_mismatches', session_mismatches, 0),
        STRUCT('session_to_history_mismatches', history_mismatches, 0),
        STRUCT('invalid_history_rows', invalid_history_rows, 0),
        STRUCT('invalid_devices', invalid_devices, 0),
        STRUCT('observed_visitors', observed_visitors, 270154),
        STRUCT('first_observed_sessions', first_sessions, 270154),
        STRUCT('returning_sessions', returning_sessions, 89975),
        STRUCT('clean_event_count', total_events, clean_event_count),
        STRUCT('view_events', view_events, 386068),
        STRUCT('cart_events', cart_events, 58543),
        STRUCT('checkout_events', checkout_events, 38757),
        STRUCT('purchase_events', purchase_events, 5692),
        STRUCT('view_sessions', view_sessions, 77020),
        STRUCT('purchasing_sessions', purchasing_sessions, 4848)
    ])

ORDER BY
    check_name;

-- Step 9.3: Validate export grain, completeness and metric constraints
-- Channel and product activity tables intentionally do not contain
-- all possible dimension combinations. Only the two session-segment
-- exports have a complete 92 x 3 x 2 grid in this sample.

WITH export_profiles AS (

    SELECT
        'channel' AS dataset,
        COUNT(*) AS actual_rows,
        1376 AS expected_rows,
        COUNT(*) - COUNT(DISTINCT TO_JSON_STRING(STRUCT(date, acquisition_source, acquisition_medium, acquisition_status, device))) AS duplicate_keys,
        COUNT(DISTINCT date) AS observation_days,
        MIN(date) AS first_date,
        MAX(date) AS last_date,
        COUNTIF(date IS NULL OR date NOT BETWEEN DATE '2020-11-01' AND DATE '2021-01-31') AS invalid_dates,
        COUNTIF(date IS NULL OR acquisition_source IS NULL OR TRIM(acquisition_source) = '' OR acquisition_medium IS NULL OR TRIM(acquisition_medium) = '' OR acquisition_status IS NULL OR TRIM(acquisition_status) = '' OR device IS NULL OR TRIM(device) = ''
            OR device NOT IN ('desktop','mobile','tablet') OR acquisition_status NOT IN ('usable','unknown_or_masked','ambiguous')) AS invalid_dimensions,
        COUNTIF(sessions IS NULL OR sessions < 0 OR product_view_sessions IS NULL OR product_view_sessions < 0 OR purchasing_sessions IS NULL OR purchasing_sessions < 0
            OR sessions <= 0 OR product_view_sessions > sessions OR purchasing_sessions > sessions) AS invalid_metrics
    FROM
        ecommerce_analytics.v_channel_performance_daily

    UNION ALL

    SELECT
        'customer' AS dataset,
        COUNT(*) AS actual_rows,
        552 AS expected_rows,
        COUNT(*) - COUNT(DISTINCT TO_JSON_STRING(STRUCT(date, device, visitor_segment))) AS duplicate_keys,
        COUNT(DISTINCT date) AS observation_days,
        MIN(date) AS first_date,
        MAX(date) AS last_date,
        COUNTIF(date IS NULL OR date NOT BETWEEN DATE '2020-11-01' AND DATE '2021-01-31') AS invalid_dates,
        COUNTIF(date IS NULL OR device IS NULL OR TRIM(device) = '' OR visitor_segment IS NULL OR TRIM(visitor_segment) = ''
            OR device NOT IN ('desktop','mobile','tablet') OR visitor_segment NOT IN ('first_observed','returning')) AS invalid_dimensions,
        COUNTIF(sessions IS NULL OR sessions < 0 OR product_view_events IS NULL OR product_view_events < 0 OR product_view_sessions IS NULL OR product_view_sessions < 0 OR purchasing_sessions IS NULL OR purchasing_sessions < 0 OR sum_distinct_observed_viewed_product_ids IS NULL OR sum_distinct_observed_viewed_product_ids < 0 OR sessions_with_usable_viewed_product_ids IS NULL OR sessions_with_usable_viewed_product_ids < 0 OR view_events_with_usable_product_id IS NULL OR view_events_with_usable_product_id < 0
            OR sessions <= 0 OR product_view_sessions > sessions OR purchasing_sessions > sessions
            OR product_view_events < product_view_sessions
            OR sessions_with_usable_viewed_product_ids > product_view_sessions
            OR view_events_with_usable_product_id > product_view_events
            OR sum_distinct_observed_viewed_product_ids < sessions_with_usable_viewed_product_ids
            OR view_events_with_usable_product_id < sessions_with_usable_viewed_product_ids) AS invalid_metrics
    FROM
        ecommerce_analytics.v_customer_behavior_daily

    UNION ALL

    SELECT
        'product' AS dataset,
        COUNT(*) AS actual_rows,
        83275 AS expected_rows,
        COUNT(*) - COUNT(DISTINCT TO_JSON_STRING(STRUCT(date, event_name, product_id))) AS duplicate_keys,
        COUNT(DISTINCT date) AS observation_days,
        MIN(date) AS first_date,
        MAX(date) AS last_date,
        COUNTIF(date IS NULL OR date NOT BETWEEN DATE '2020-11-01' AND DATE '2021-01-31') AS invalid_dates,
        COUNTIF(date IS NULL OR event_name IS NULL OR TRIM(event_name) = '' OR product_id IS NULL OR TRIM(product_id) = '' OR product_stage_key IS NULL OR TRIM(product_stage_key) = '' OR product_name IS NULL OR TRIM(product_name) = '' OR product_label IS NULL OR TRIM(product_label) = '' OR product_name_status IS NULL OR TRIM(product_name_status) = '' OR product_category IS NULL OR TRIM(product_category) = '' OR product_category_status IS NULL OR TRIM(product_category_status) = ''
            OR event_name NOT IN ('view_item','add_to_cart','begin_checkout','purchase')
            OR product_stage_key <> CONCAT(event_name, ':', product_id)
            OR LOWER(TRIM(product_id)) IN ('','(not set)','<other>','(data deleted)')
            OR product_name_status NOT IN ('usable','ambiguous','unknown_or_masked')
            OR product_category_status NOT IN ('usable','ambiguous','unknown_or_masked')) AS invalid_dimensions,
        COUNTIF(product_sessions IS NULL OR product_sessions < 0 OR product_event_count IS NULL OR product_event_count < 0 OR item_entries IS NULL OR item_entries < 0 OR eligible_purchase_item_entries IS NULL OR eligible_purchase_item_entries < 0 OR recorded_units_eligible_purchase_subset IS NULL OR recorded_units_eligible_purchase_subset < 0
            OR product_sessions <= 0 OR product_event_count < product_sessions
            OR item_entries < product_event_count
            OR eligible_purchase_item_entries > item_entries
            OR recorded_units_eligible_purchase_subset < eligible_purchase_item_entries
            OR (event_name <> 'purchase' AND
                (eligible_purchase_item_entries <> 0 OR recorded_units_eligible_purchase_subset <> 0))) AS invalid_metrics
    FROM
        ecommerce_analytics.v_product_performance_daily

    UNION ALL

    SELECT
        'funnel' AS dataset,
        COUNT(*) AS actual_rows,
        552 AS expected_rows,
        COUNT(*) - COUNT(DISTINCT TO_JSON_STRING(STRUCT(date, device, visitor_segment))) AS duplicate_keys,
        COUNT(DISTINCT date) AS observation_days,
        MIN(date) AS first_date,
        MAX(date) AS last_date,
        COUNTIF(date IS NULL OR date NOT BETWEEN DATE '2020-11-01' AND DATE '2021-01-31') AS invalid_dates,
        COUNTIF(date IS NULL OR device IS NULL OR TRIM(device) = '' OR visitor_segment IS NULL OR TRIM(visitor_segment) = ''
            OR device NOT IN ('desktop','mobile','tablet') OR visitor_segment NOT IN ('first_observed','returning')) AS invalid_dimensions,
        COUNTIF(sessions IS NULL OR sessions < 0 OR views IS NULL OR views < 0 OR carts IS NULL OR carts < 0 OR checkouts IS NULL OR checkouts < 0 OR purchases IS NULL OR purchases < 0 OR purchasing_sessions IS NULL OR purchasing_sessions < 0
            OR sessions <= 0 OR views > sessions OR carts > views
            OR checkouts > carts OR purchases > checkouts
            OR purchasing_sessions > sessions OR purchases > purchasing_sessions
            OR (views - carts) + (carts - checkouts)
               + (checkouts - purchases) + purchases <> views) AS invalid_metrics
    FROM
        ecommerce_analytics.v_conversion_funnel_daily

)

SELECT
    *,
    IF(
        actual_rows = expected_rows AND duplicate_keys = 0
        AND observation_days = 92 AND first_date = DATE '2020-11-01'
        AND last_date = DATE '2021-01-31' AND invalid_dates = 0
        AND invalid_dimensions = 0 AND invalid_metrics = 0,
        'PASS', 'FAIL'
    ) AS validation_status
FROM
    export_profiles
ORDER BY
    dataset;

-- Step 9.4: Reconcile channel, customer and funnel exports
-- Compare at their own exact grains, then at shared date-device
-- and date-device-visitor grains. Never join differently grained
-- fact tables directly; aggregate first to avoid fan-out.

WITH expected_channel AS (

    SELECT
        session_date AS date,
        acquisition_source,
        acquisition_medium,
        acquisition_status,
        device_category AS device,
        COUNT(*) AS sessions,
        COUNTIF(has_product_view) AS product_view_sessions,
        COUNTIF(has_purchase) AS purchasing_sessions
    FROM
        ecommerce_analytics.v_session_history
    GROUP BY
        date, acquisition_source, acquisition_medium, acquisition_status, device

),

expected_customer AS (

    SELECT
        s.session_date AS date,
        s.device_category AS device,
        s.visitor_segment,
        COUNT(*) AS sessions,
        SUM(s.product_view_events) AS product_view_events,
        COUNTIF(s.has_product_view) AS product_view_sessions,
        COUNTIF(s.has_purchase) AS purchasing_sessions,
        SUM(p.distinct_observed_viewed_product_ids) AS sum_distinct_observed_viewed_product_ids,
        COUNTIF(p.distinct_observed_viewed_product_ids > 0) AS sessions_with_usable_viewed_product_ids,
        SUM(p.view_events_with_usable_product_id) AS view_events_with_usable_product_id
    FROM
        ecommerce_analytics.v_session_history AS s
    LEFT JOIN
        ecommerce_analytics.v_session_product_engagement AS p
        USING (session_key)
    GROUP BY
        date, device, visitor_segment

),

expected_funnel AS (

    SELECT
        session_date AS date,
        device_category AS device,
        visitor_segment,
        COUNT(*) AS sessions,
        COUNTIF(reached_view) AS views,
        COUNTIF(reached_cart) AS carts,
        COUNTIF(reached_checkout) AS checkouts,
        COUNTIF(completed_funnel) AS purchases,
        COUNTIF(has_purchase) AS purchasing_sessions
    FROM
        ecommerce_analytics.v_session_funnel
    GROUP BY
        date, device, visitor_segment

),

channel_by_device AS (

    SELECT
        date, device,
        SUM(sessions) AS sessions,
        SUM(product_view_sessions) AS product_view_sessions,
        SUM(purchasing_sessions) AS purchasing_sessions
    FROM
        ecommerce_analytics.v_channel_performance_daily
    GROUP BY date, device

),

customer_by_device AS (

    SELECT
        date, device,
        SUM(sessions) AS sessions,
        SUM(product_view_sessions) AS product_view_sessions,
        SUM(purchasing_sessions) AS purchasing_sessions
    FROM
        ecommerce_analytics.v_customer_behavior_daily
    GROUP BY date, device

),

funnel_by_device AS (

    SELECT
        date, device,
        SUM(sessions) AS sessions,
        SUM(views) AS product_view_sessions,
        SUM(purchasing_sessions) AS purchasing_sessions
    FROM
        ecommerce_analytics.v_conversion_funnel_daily
    GROUP BY date, device

),

reconciliation AS (

    SELECT
        'channel_vs_upstream_at_acquisition_grain' AS check_name,
        COUNTIF(
            a.date IS NULL OR b.date IS NULL OR
            a.sessions IS DISTINCT FROM b.sessions OR
            a.product_view_sessions IS DISTINCT FROM b.product_view_sessions OR
            a.purchasing_sessions IS DISTINCT FROM b.purchasing_sessions
        ) AS violations
    FROM
        ecommerce_analytics.v_channel_performance_daily AS a
    FULL OUTER JOIN
        expected_channel AS b
        USING (date, acquisition_source, acquisition_medium, acquisition_status, device)

    UNION ALL

    SELECT
        'customer_vs_upstream_at_segment_grain' AS check_name,
        COUNTIF(
            a.date IS NULL OR b.date IS NULL OR
            a.sessions IS DISTINCT FROM b.sessions OR
            a.product_view_events IS DISTINCT FROM b.product_view_events OR
            a.product_view_sessions IS DISTINCT FROM b.product_view_sessions OR
            a.purchasing_sessions IS DISTINCT FROM b.purchasing_sessions OR
            a.sum_distinct_observed_viewed_product_ids IS DISTINCT FROM b.sum_distinct_observed_viewed_product_ids OR
            a.sessions_with_usable_viewed_product_ids IS DISTINCT FROM b.sessions_with_usable_viewed_product_ids OR
            a.view_events_with_usable_product_id IS DISTINCT FROM b.view_events_with_usable_product_id
        ) AS violations
    FROM
        ecommerce_analytics.v_customer_behavior_daily AS a
    FULL OUTER JOIN
        expected_customer AS b
        USING (date, device, visitor_segment)

    UNION ALL

    SELECT
        'funnel_vs_upstream_at_segment_grain' AS check_name,
        COUNTIF(
            a.date IS NULL OR b.date IS NULL OR
            a.sessions IS DISTINCT FROM b.sessions OR
            a.views IS DISTINCT FROM b.views OR
            a.carts IS DISTINCT FROM b.carts OR
            a.checkouts IS DISTINCT FROM b.checkouts OR
            a.purchases IS DISTINCT FROM b.purchases OR
            a.purchasing_sessions IS DISTINCT FROM b.purchasing_sessions
        ) AS violations
    FROM
        ecommerce_analytics.v_conversion_funnel_daily AS a
    FULL OUTER JOIN
        expected_funnel AS b
        USING (date, device, visitor_segment)

    UNION ALL

    SELECT
        'customer_vs_funnel_at_segment_grain' AS check_name,
        COUNTIF(
            a.date IS NULL OR b.date IS NULL OR
            a.sessions IS DISTINCT FROM b.sessions OR
            a.product_view_sessions IS DISTINCT FROM b.views OR
            a.purchasing_sessions IS DISTINCT FROM b.purchasing_sessions
        ) AS violations
    FROM
        ecommerce_analytics.v_customer_behavior_daily AS a
    FULL OUTER JOIN
        ecommerce_analytics.v_conversion_funnel_daily AS b
        USING (date, device, visitor_segment)

    UNION ALL

    SELECT
        'channel_vs_customer_at_date_device_grain' AS check_name,
        COUNTIF(
            a.date IS NULL OR b.date IS NULL OR
            a.sessions IS DISTINCT FROM b.sessions OR
            a.product_view_sessions IS DISTINCT FROM b.product_view_sessions OR
            a.purchasing_sessions IS DISTINCT FROM b.purchasing_sessions
        ) AS violations
    FROM
        channel_by_device AS a
    FULL OUTER JOIN
        customer_by_device AS b
        USING (date, device)

    UNION ALL

    SELECT
        'channel_vs_funnel_at_date_device_grain' AS check_name,
        COUNTIF(
            a.date IS NULL OR b.date IS NULL OR
            a.sessions IS DISTINCT FROM b.sessions OR
            a.product_view_sessions IS DISTINCT FROM b.product_view_sessions OR
            a.purchasing_sessions IS DISTINCT FROM b.purchasing_sessions
        ) AS violations
    FROM
        channel_by_device AS a
    FULL OUTER JOIN
        funnel_by_device AS b
        USING (date, device)

)

SELECT
    *,
    IF(violations = 0, 'PASS', 'FAIL') AS validation_status
FROM
    reconciliation
ORDER BY
    check_name;

-- Step 9.5: Validate product performance at its native grain
-- Use the retained item records to independently count session-product
-- pairs and event-product occurrences. Compare keys at date-stage-ID
-- grain, not to the total number of distinct shopping sessions.
-- Quantity metrics represent the eligible purchase subset only.

WITH independently_counted_products AS (

    SELECT
        session_date AS date,
        event_name,
        product_id,
        COUNT(DISTINCT session_key) AS product_sessions,
        COUNT(DISTINCT TO_JSON_STRING(STRUCT(
            session_key, event_timestamp
        ))) AS product_event_count,
        COUNT(*) AS item_entries,
        COUNTIF(quantity_eligible) AS eligible_purchase_item_entries,
        SUM(recorded_units_eligible_purchase_subset) AS recorded_units_eligible_purchase_subset
    FROM
        ecommerce_analytics.v_clean_product_items
    GROUP BY
        date, event_name, product_id

),

native_grain_reconciliation AS (

    SELECT
        COUNTIF(
            a.date IS NULL OR b.date IS NULL
            OR a.product_sessions IS DISTINCT FROM b.product_sessions
            OR a.product_event_count IS DISTINCT FROM b.product_event_count
            OR a.item_entries IS DISTINCT FROM b.item_entries
            OR a.eligible_purchase_item_entries IS DISTINCT FROM b.eligible_purchase_item_entries
            OR a.recorded_units_eligible_purchase_subset IS DISTINCT FROM b.recorded_units_eligible_purchase_subset
        ) AS mismatched_product_rows
    FROM
        independently_counted_products AS a
    FULL OUTER JOIN
        ecommerce_analytics.v_product_performance_daily AS b
        USING (date, event_name, product_id)

),

catalog_summary AS (

    SELECT
        COUNT(*) AS catalog_rows,
        COUNT(DISTINCT product_stage_key) AS catalog_keys,
        COUNTIF(
            product_stage_key IS NULL
            OR product_stage_key IS DISTINCT FROM CONCAT(event_name, ':', product_id)
        ) AS invalid_catalog_keys
    FROM
        ecommerce_analytics.v_product_stage_catalog

),

catalog_reconciliation AS (

    SELECT
        COUNTIF(
            c.product_stage_key IS NULL
            OR p.product_stage_key IS DISTINCT FROM c.product_stage_key
            OR p.product_name IS DISTINCT FROM c.product_name
            OR p.product_label IS DISTINCT FROM c.product_label
            OR p.product_name_status IS DISTINCT FROM c.product_name_status
            OR p.product_category IS DISTINCT FROM c.product_category
            OR p.product_category_status IS DISTINCT FROM c.product_category_status
        ) AS catalog_mismatches
    FROM
        ecommerce_analytics.v_product_performance_daily AS p
    LEFT JOIN
        ecommerce_analytics.v_product_stage_catalog AS c
        USING (event_name, product_id)

),

product_summary AS (

    SELECT
        COUNT(DISTINCT product_id) AS raw_ids,
        COUNT(DISTINCT product_stage_key) AS stage_keys,
        SUM(product_sessions) AS product_sessions,
        SUM(product_event_count) AS product_events,
        SUM(item_entries) AS item_entries,
        SUM(eligible_purchase_item_entries) AS eligible_entries,
        SUM(recorded_units_eligible_purchase_subset) AS subset_units
    FROM
        ecommerce_analytics.v_product_performance_daily

),

item_quality AS (

    SELECT
        COUNTIF(
            quantity_eligible IS NULL
            OR quantity_eligible IS DISTINCT FROM IF(
                event_name = 'purchase'
                AND has_single_event_transaction_id
                AND recorded_quantity > 0
                AND same_product_entries_in_event = 1,
                TRUE, FALSE
            )
            OR recorded_units_eligible_purchase_subset IS DISTINCT FROM IF(
                quantity_eligible, recorded_quantity, 0
            )
        ) AS invalid_quantity_rows
    FROM
        ecommerce_analytics.v_clean_product_items

)

SELECT
    check_name,
    actual,
    expected,
    ABS(actual - expected) AS violations,
    IF(actual IS NOT DISTINCT FROM expected, 'PASS', 'FAIL') AS validation_status

FROM
    native_grain_reconciliation
CROSS JOIN catalog_summary
CROSS JOIN catalog_reconciliation
CROSS JOIN product_summary
CROSS JOIN item_quality
CROSS JOIN
    UNNEST([
        STRUCT('product_native_grain_mismatches' AS check_name, mismatched_product_rows AS actual, 0 AS expected),
        STRUCT('duplicate_catalog_keys', catalog_rows - catalog_keys, 0),
        STRUCT('invalid_catalog_keys', invalid_catalog_keys, 0),
        STRUCT('catalog_metadata_mismatches', catalog_mismatches, 0),
        STRUCT('raw_product_ids', raw_ids, 1392),
        STRUCT('stage_specific_product_keys', stage_keys, 2836),
        STRUCT('catalog_key_count', catalog_keys, 2836),
        STRUCT('item_entries', item_entries, 3507121),
        STRUCT('session_product_stage_pairs', product_sessions, 1433458),
        STRUCT('event_product_stage_occurrences', product_events, 3414154),
        STRUCT('eligible_purchase_item_entries', eligible_entries, 12213),
        STRUCT('recorded_units_eligible_purchase_subset', subset_units, 18087),
        STRUCT('invalid_quantity_rows', invalid_quantity_rows, 0)
    ])

ORDER BY
    check_name;

-- Step 9.6: Reconcile product-view coverage with customer behavior
-- Two compatible metrics:
-- 1. Sum of distinct usable viewed IDs per session = view-stage
--    session-product pairs, not all unique viewed products.
-- 2. Covered view sessions and covered view events are counted
--    directly from retained view items, NOT by summing product rows.
-- Compare by date and preserve zero-coverage dates.

WITH customer_daily AS (

    SELECT
        date,
        SUM(sum_distinct_observed_viewed_product_ids) AS view_pairs,
        SUM(sessions_with_usable_viewed_product_ids) AS covered_view_sessions,
        SUM(view_events_with_usable_product_id) AS covered_view_events
    FROM
        ecommerce_analytics.v_customer_behavior_daily
    GROUP BY date

),

product_view_daily AS (

    SELECT
        date,
        SUM(product_sessions) AS view_pairs
    FROM
        ecommerce_analytics.v_product_performance_daily
    WHERE
        event_name = 'view_item'
    GROUP BY date

),

item_view_daily AS (

    SELECT
        session_date AS date,
        COUNT(DISTINCT TO_JSON_STRING(STRUCT(session_key, product_id))) AS view_pairs,
        COUNT(DISTINCT session_key) AS covered_view_sessions,
        COUNT(DISTINCT TO_JSON_STRING(STRUCT(session_key, event_timestamp))) AS covered_view_events
    FROM
        ecommerce_analytics.v_clean_product_items
    WHERE
        event_name = 'view_item'
    GROUP BY date

),

date_keys AS (

    SELECT date FROM customer_daily
    UNION DISTINCT
    SELECT date FROM product_view_daily
    UNION DISTINCT
    SELECT date FROM item_view_daily

),

comparison AS (

    SELECT
        d.date,
        c.date IS NULL AS missing_customer_date,
        c.view_pairs AS customer_view_pairs,
        COALESCE(p.view_pairs, 0) AS product_view_pairs,
        COALESCE(i.view_pairs, 0) AS retained_item_view_pairs,
        c.covered_view_sessions AS customer_covered_sessions,
        COALESCE(i.covered_view_sessions, 0) AS item_covered_sessions,
        c.covered_view_events AS customer_covered_events,
        COALESCE(i.covered_view_events, 0) AS item_covered_events
    FROM
        date_keys AS d
    LEFT JOIN customer_daily AS c USING (date)
    LEFT JOIN product_view_daily AS p USING (date)
    LEFT JOIN item_view_daily AS i USING (date)

),

coverage_checks AS (

    SELECT
        COUNTIF(missing_customer_date) AS missing_customer_dates,
        COUNTIF(customer_view_pairs IS DISTINCT FROM product_view_pairs) AS product_pair_mismatches,
        COUNTIF(customer_view_pairs IS DISTINCT FROM retained_item_view_pairs) AS item_pair_mismatches,
        COUNTIF(customer_covered_sessions IS DISTINCT FROM item_covered_sessions) AS covered_session_mismatches,
        COUNTIF(customer_covered_events IS DISTINCT FROM item_covered_events) AS covered_event_mismatches,
        SUM(customer_view_pairs) AS total_view_pairs,
        SUM(customer_covered_sessions) AS total_covered_sessions,
        SUM(customer_covered_events) AS total_covered_events
    FROM comparison

)

SELECT
    check_name,
    actual,
    expected,
    ABS(actual - expected) AS violations,
    IF(actual IS NOT DISTINCT FROM expected, 'PASS', 'FAIL') AS validation_status
FROM
    coverage_checks
CROSS JOIN UNNEST([
    STRUCT('missing_customer_dates' AS check_name, missing_customer_dates AS actual, 0 AS expected),
    STRUCT('customer_vs_product_view_pair_mismatches', product_pair_mismatches, 0),
    STRUCT('customer_vs_item_view_pair_mismatches', item_pair_mismatches, 0),
    STRUCT('covered_view_session_mismatches', covered_session_mismatches, 0),
    STRUCT('covered_view_event_mismatches', covered_event_mismatches, 0),
    STRUCT('total_view_session_product_pairs', total_view_pairs, 1108615),
    STRUCT('total_sessions_with_usable_viewed_ids', total_covered_sessions, 59830),
    STRUCT('total_view_events_with_usable_ids', total_covered_events, 241876)
])
ORDER BY check_name;

-- Step 9.7: Validate ordered funnel counts and timestamp rules
-- The strict stages must be nested. Allow a view/cart tie only in
-- the explicitly labeled sensitivity variant. Other steps remain strict.
-- The prior Phase 8 event-witness checks validate individual timestamps.
-- This step rechecks session alignment, flags and aggregate benchmarks.

WITH paired_sessions AS (

    SELECT
        COUNTIF(
            h.session_key IS NULL OR f.session_key IS NULL
            OR h.session_date IS DISTINCT FROM f.session_date
            OR h.device_category IS DISTINCT FROM f.device_category
            OR h.visitor_segment IS DISTINCT FROM f.visitor_segment
            OR h.has_product_view IS DISTINCT FROM f.has_product_view
            OR h.has_purchase IS DISTINCT FROM f.has_purchase
            OR h.product_view_events IS DISTINCT FROM f.product_view_events
            OR h.add_to_cart_events IS DISTINCT FROM f.add_to_cart_events
            OR h.checkout_events IS DISTINCT FROM f.checkout_events
            OR h.purchase_events IS DISTINCT FROM f.purchase_events
        ) AS history_funnel_mismatches
    FROM
        ecommerce_analytics.v_session_history AS h
    FULL OUTER JOIN
        ecommerce_analytics.v_session_funnel AS f
        USING (session_key)

),

funnel_summary AS (

    SELECT
        COUNT(*) AS funnel_sessions,
        COUNT(DISTINCT session_key) AS funnel_session_keys,
        COUNTIF(reached_view) AS view_sessions,
        COUNTIF(reached_cart) AS cart_sessions,
        COUNTIF(reached_checkout) AS checkout_sessions,
        COUNTIF(completed_funnel) AS completed_sessions,
        COUNTIF(has_purchase) AS purchasing_sessions,
        COUNTIF(relaxed_reached_cart) AS relaxed_carts,
        COUNTIF(relaxed_reached_checkout) AS relaxed_checkouts,
        COUNTIF(relaxed_completed_funnel) AS relaxed_purchases,
        COUNTIF(
            reached_view IS DISTINCT FROM (first_view_timestamp IS NOT NULL)
            OR reached_cart IS DISTINCT FROM (strict_cart_timestamp IS NOT NULL)
            OR reached_checkout IS DISTINCT FROM (strict_checkout_timestamp IS NOT NULL)
            OR completed_funnel IS DISTINCT FROM (strict_purchase_timestamp IS NOT NULL)
            OR reached_view IS DISTINCT FROM has_product_view
            OR (reached_cart AND (NOT reached_view OR add_to_cart_events = 0))
            OR (reached_checkout AND (NOT reached_cart OR checkout_events = 0))
            OR (completed_funnel AND (NOT reached_checkout OR NOT has_purchase))
        ) AS invalid_strict_rows,
        COUNTIF(
            relaxed_reached_cart IS DISTINCT FROM (relaxed_cart_timestamp IS NOT NULL)
            OR relaxed_reached_checkout IS DISTINCT FROM (relaxed_checkout_timestamp IS NOT NULL)
            OR relaxed_completed_funnel IS DISTINCT FROM (relaxed_purchase_timestamp IS NOT NULL)
            OR (relaxed_reached_cart AND NOT reached_view)
            OR (relaxed_reached_checkout AND NOT relaxed_reached_cart)
            OR (relaxed_completed_funnel AND (NOT relaxed_reached_checkout OR NOT has_purchase))
            OR (reached_cart AND NOT relaxed_reached_cart)
            OR (reached_checkout AND NOT relaxed_reached_checkout)
            OR (completed_funnel AND NOT relaxed_completed_funnel)
        ) AS invalid_relaxed_rows,
        COUNTIF(
            (strict_cart_timestamp IS NOT NULL AND
                (first_view_timestamp IS NULL OR strict_cart_timestamp <= first_view_timestamp))
            OR (strict_checkout_timestamp IS NOT NULL AND
                (strict_cart_timestamp IS NULL OR strict_checkout_timestamp <= strict_cart_timestamp))
            OR (strict_purchase_timestamp IS NOT NULL AND
                (strict_checkout_timestamp IS NULL OR strict_purchase_timestamp <= strict_checkout_timestamp))
        ) AS invalid_strict_timestamps,
        COUNTIF(
            (relaxed_cart_timestamp IS NOT NULL AND
                (first_view_timestamp IS NULL OR relaxed_cart_timestamp < first_view_timestamp))
            OR (relaxed_checkout_timestamp IS NOT NULL AND
                (relaxed_cart_timestamp IS NULL OR relaxed_checkout_timestamp <= relaxed_cart_timestamp))
            OR (relaxed_purchase_timestamp IS NOT NULL AND
                (relaxed_checkout_timestamp IS NULL OR relaxed_purchase_timestamp <= relaxed_checkout_timestamp))
        ) AS invalid_relaxed_timestamps,
        COUNTIF(has_purchase AND NOT completed_funnel) AS outside_strict_funnel
    FROM
        ecommerce_analytics.v_session_funnel

)

SELECT
    check_name,
    actual,
    expected,
    ABS(actual - expected) AS violations,
    IF(actual IS NOT DISTINCT FROM expected, 'PASS', 'FAIL') AS validation_status

FROM
    funnel_summary
CROSS JOIN paired_sessions
CROSS JOIN
    UNNEST([
        STRUCT('session_funnel_rows' AS check_name, funnel_sessions AS actual, 360129 AS expected),
        STRUCT('duplicate_session_keys', funnel_sessions - funnel_session_keys, 0),
        STRUCT('history_funnel_mismatches', history_funnel_mismatches, 0),
        STRUCT('view_sessions', view_sessions, 77020),
        STRUCT('strict_cart_sessions', cart_sessions, 14380),
        STRUCT('strict_checkout_sessions', checkout_sessions, 5187),
        STRUCT('strict_completed_funnels', completed_sessions, 2778),
        STRUCT('raw_purchasing_sessions', purchasing_sessions, 4848),
        STRUCT('relaxed_cart_sessions', relaxed_carts, 15167),
        STRUCT('relaxed_checkout_sessions', relaxed_checkouts, 5416),
        STRUCT('relaxed_completed_funnels', relaxed_purchases, 2834),
        STRUCT('additional_relaxed_completions', relaxed_purchases - completed_sessions, 56),
        STRUCT('purchasing_sessions_outside_strict_funnel', outside_strict_funnel, 2070),
        STRUCT('invalid_strict_rows', invalid_strict_rows, 0),
        STRUCT('invalid_relaxed_rows', invalid_relaxed_rows, 0),
        STRUCT('invalid_strict_timestamps', invalid_strict_timestamps, 0),
        STRUCT('invalid_relaxed_timestamps', invalid_relaxed_timestamps, 0)
    ])

ORDER BY
    check_name;

-- Step 9.8: Report known cart-event coverage gaps
-- A WARNING is expected for dates with zero recorded cart events
-- but observed checkout or purchase activity in the retained sessions.
-- This does not establish why events are missing.
-- The dates below are session start dates, not individual event dates.

WITH daily_coverage AS (

    SELECT
        session_date AS date,
        COUNT(*) AS sessions,
        COUNTIF(has_product_view) AS view_sessions,
        SUM(add_to_cart_events) AS raw_cart_events,
        COUNTIF(add_to_cart_events > 0) AS raw_cart_sessions,
        COUNTIF(reached_cart) AS strict_cart_sessions,
        COUNTIF(checkout_events > 0) AS raw_checkout_sessions,
        COUNTIF(has_purchase) AS purchasing_sessions
    FROM
        ecommerce_analytics.v_session_funnel
    GROUP BY date

),

flagged_dates AS (

    SELECT
        *,
        raw_cart_events = 0 AND
        (raw_checkout_sessions > 0 OR purchasing_sessions > 0) AS cart_coverage_warning
    FROM daily_coverage

)

SELECT
    COUNTIF(cart_coverage_warning) AS affected_dates,
    ARRAY_AGG(IF(cart_coverage_warning, date, NULL) IGNORE NULLS ORDER BY date) AS affected_session_dates,
    SUM(IF(cart_coverage_warning, sessions, 0)) AS affected_sessions,
    SUM(IF(cart_coverage_warning, view_sessions, 0)) AS affected_view_sessions,
    SUM(IF(cart_coverage_warning, purchasing_sessions, 0)) AS affected_purchasing_sessions,
    IF(COUNTIF(cart_coverage_warning) > 0, 'WARN', 'PASS') AS coverage_status,
    IF(
        COUNTIF(cart_coverage_warning) = 18
        AND SUM(IF(cart_coverage_warning, sessions, 0)) = 61758
        AND SUM(IF(cart_coverage_warning, view_sessions, 0)) = 14658
        AND SUM(IF(cart_coverage_warning, purchasing_sessions, 0)) = 814
        AND COUNTIF(cart_coverage_warning AND NOT (
            date BETWEEN DATE '2020-11-02' AND DATE '2020-11-15'
            OR date BETWEEN DATE '2020-11-21' AND DATE '2020-11-24'
        )) = 0,
        'PASS', 'FAIL'
    ) AS coverage_baseline_status
FROM
    flagged_dates;


-- Step 9.9: Compare the four export totals against verified CSV baselines
-- These values were previously observed in the exports, not targets.
-- Keep totals for CSV checking and Power BI import verification.

WITH channel_totals AS (

    SELECT
        COUNT(*) AS export_rows,
        SUM(sessions) AS sessions,
        SUM(product_view_sessions) AS product_view_sessions,
        SUM(purchasing_sessions) AS purchasing_sessions,
        SUM(IF(acquisition_status = 'usable', sessions, 0)) AS usable_acquisition_sessions,
        SUM(IF(acquisition_status = 'unknown_or_masked', sessions, 0)) AS unknown_acquisition_sessions,
        SUM(IF(acquisition_status = 'ambiguous', sessions, 0)) AS ambiguous_acquisition_sessions
    FROM
        ecommerce_analytics.v_channel_performance_daily

),

customer_totals AS (

    SELECT
        COUNT(*) AS export_rows,
        SUM(sessions) AS sessions,
        SUM(product_view_events) AS product_view_events,
        SUM(product_view_sessions) AS product_view_sessions,
        SUM(purchasing_sessions) AS purchasing_sessions,
        SUM(sum_distinct_observed_viewed_product_ids) AS sum_distinct_observed_viewed_product_ids,
        SUM(sessions_with_usable_viewed_product_ids) AS sessions_with_usable_viewed_product_ids,
        SUM(view_events_with_usable_product_id) AS view_events_with_usable_product_id
    FROM
        ecommerce_analytics.v_customer_behavior_daily

),

product_totals AS (

    SELECT
        COUNT(*) AS export_rows,
        SUM(product_sessions) AS product_sessions,
        SUM(product_event_count) AS product_event_count,
        SUM(item_entries) AS item_entries,
        SUM(eligible_purchase_item_entries) AS eligible_purchase_item_entries,
        SUM(recorded_units_eligible_purchase_subset) AS recorded_units_eligible_purchase_subset
    FROM
        ecommerce_analytics.v_product_performance_daily

),

funnel_totals AS (

    SELECT
        COUNT(*) AS export_rows,
        SUM(sessions) AS sessions,
        SUM(views) AS views,
        SUM(carts) AS carts,
        SUM(checkouts) AS checkouts,
        SUM(purchases) AS purchases,
        SUM(purchasing_sessions) AS purchasing_sessions
    FROM
        ecommerce_analytics.v_conversion_funnel_daily

),

reference_checks AS (

    SELECT 'channel' AS dataset, metric, actual, expected
    FROM channel_totals
    CROSS JOIN UNNEST([
        STRUCT('export_rows' AS metric, export_rows AS actual, 1376 AS expected),
        STRUCT('sessions', sessions, 360129),
        STRUCT('product_view_sessions', product_view_sessions, 77020),
        STRUCT('purchasing_sessions', purchasing_sessions, 4848),
        STRUCT('usable_acquisition_sessions', usable_acquisition_sessions, 240603),
        STRUCT('unknown_acquisition_sessions', unknown_acquisition_sessions, 119526),
        STRUCT('ambiguous_acquisition_sessions', ambiguous_acquisition_sessions, 0)
    ])

    UNION ALL

    SELECT 'customer' AS dataset, metric, actual, expected
    FROM customer_totals
    CROSS JOIN UNNEST([
        STRUCT('export_rows' AS metric, export_rows AS actual, 552 AS expected),
        STRUCT('sessions', sessions, 360129),
        STRUCT('product_view_events', product_view_events, 386068),
        STRUCT('product_view_sessions', product_view_sessions, 77020),
        STRUCT('purchasing_sessions', purchasing_sessions, 4848),
        STRUCT('sum_distinct_observed_viewed_product_ids', sum_distinct_observed_viewed_product_ids, 1108615),
        STRUCT('sessions_with_usable_viewed_product_ids', sessions_with_usable_viewed_product_ids, 59830),
        STRUCT('view_events_with_usable_product_id', view_events_with_usable_product_id, 241876)
    ])

    UNION ALL

    SELECT 'product' AS dataset, metric, actual, expected
    FROM product_totals
    CROSS JOIN UNNEST([
        STRUCT('export_rows' AS metric, export_rows AS actual, 83275 AS expected),
        STRUCT('product_sessions', product_sessions, 1433458),
        STRUCT('product_event_count', product_event_count, 3414154),
        STRUCT('item_entries', item_entries, 3507121),
        STRUCT('eligible_purchase_item_entries', eligible_purchase_item_entries, 12213),
        STRUCT('recorded_units_eligible_purchase_subset', recorded_units_eligible_purchase_subset, 18087)
    ])

    UNION ALL

    SELECT 'funnel' AS dataset, metric, actual, expected
    FROM funnel_totals
    CROSS JOIN UNNEST([
        STRUCT('export_rows' AS metric, export_rows AS actual, 552 AS expected),
        STRUCT('sessions', sessions, 360129),
        STRUCT('views', views, 77020),
        STRUCT('carts', carts, 14380),
        STRUCT('checkouts', checkouts, 5187),
        STRUCT('purchases', purchases, 2778),
        STRUCT('purchasing_sessions', purchasing_sessions, 4848)
    ])

)

SELECT
    *,
    ABS(actual - expected) AS violations,
    IF(actual IS NOT DISTINCT FROM expected, 'PASS', 'FAIL') AS validation_status
FROM
    reference_checks
ORDER BY dataset, metric;

-- Step 9.10: Produce session KPI references for Power BI
-- Aggregate counts before division. SAFE_DIVIDE returns NULL when the
-- denominator is zero. Percentages are on a 0-100 scale in SQL;
-- equivalent DAX percentage measures should use the unscaled ratio.
-- Every row belongs to a different grouping level: do not sum rows
-- from different grouping levels together.

WITH grouped_funnel AS (

    SELECT
        g.grouping_level,
        g.slice,
        SUM(f.sessions) AS sessions,
        SUM(f.views) AS views,
        SUM(f.carts) AS carts,
        SUM(f.checkouts) AS checkouts,
        SUM(f.purchases) AS completed_funnels,
        SUM(f.purchasing_sessions) AS purchasing_sessions
    FROM
        ecommerce_analytics.v_conversion_funnel_daily AS f
    CROSS JOIN UNNEST([
        STRUCT('overall' AS grouping_level, 'all' AS slice),
        STRUCT('device', f.device),
        STRUCT('visitor_segment', f.visitor_segment),
        STRUCT('month', FORMAT_DATE('%Y-%m', f.date)),
        STRUCT('device_visitor_segment', CONCAT(f.device, ' / ', f.visitor_segment))
    ]) AS g
    GROUP BY g.grouping_level, g.slice

)

SELECT
    *,
    views - carts AS lost_before_cart,
    carts - checkouts AS lost_before_checkout,
    checkouts - completed_funnels AS lost_during_checkout,
    purchasing_sessions - completed_funnels AS purchasing_sessions_outside_strict_funnel,
    100 * SAFE_DIVIDE(views, sessions) AS session_to_view_pct,
    100 * SAFE_DIVIDE(carts, views) AS view_to_cart_pct,
    100 * SAFE_DIVIDE(checkouts, carts) AS cart_to_checkout_pct,
    100 * SAFE_DIVIDE(completed_funnels, checkouts) AS checkout_completion_pct,
    100 * SAFE_DIVIDE(views - carts, views) AS view_to_cart_dropoff_pct,
    100 * SAFE_DIVIDE(carts - checkouts, carts) AS cart_to_checkout_dropoff_pct,
    100 * SAFE_DIVIDE(checkouts - completed_funnels, checkouts) AS checkout_dropoff_pct,
    100 * SAFE_DIVIDE(completed_funnels, views) AS view_to_purchase_pct,
    100 * SAFE_DIVIDE(purchasing_sessions, sessions) AS session_purchase_pct
FROM
    grouped_funnel
ORDER BY grouping_level, slice;


-- Step 9.11: Produce acquisition KPI references
-- These fields describe recorded user acquisition, not session
-- attribution. Keep unknown/masked and ambiguous values in totals.

SELECT
    acquisition_source,
    acquisition_medium,
    acquisition_status,
    SUM(sessions) AS sessions,
    SUM(product_view_sessions) AS product_view_sessions,
    SUM(purchasing_sessions) AS purchasing_sessions,
    100 * SAFE_DIVIDE(SUM(product_view_sessions), SUM(sessions)) AS session_to_view_pct,
    100 * SAFE_DIVIDE(SUM(purchasing_sessions), SUM(sessions)) AS session_purchase_pct
FROM
    ecommerce_analytics.v_channel_performance_daily
GROUP BY
    acquisition_source, acquisition_medium, acquisition_status
ORDER BY
    sessions DESC, acquisition_source, acquisition_medium, acquisition_status;


-- Step 9.12: Produce customer engagement references for Power BI
-- The sum of within-session distinct IDs is a count of session-product
-- pairs, not a globally distinct product count. Product engagement
-- denominators must distinguish all view sessions from covered sessions.

SELECT
    visitor_segment,
    SUM(sessions) AS sessions,
    SUM(product_view_events) AS product_view_events,
    SUM(product_view_sessions) AS product_view_sessions,
    SUM(purchasing_sessions) AS purchasing_sessions,
    SUM(sum_distinct_observed_viewed_product_ids) AS viewed_session_product_pairs,
    SUM(sessions_with_usable_viewed_product_ids) AS sessions_with_usable_viewed_product_ids,
    SUM(view_events_with_usable_product_id) AS view_events_with_usable_product_id,
    SAFE_DIVIDE(SUM(product_view_events), SUM(sessions)) AS view_events_per_session,
    SAFE_DIVIDE(SUM(sum_distinct_observed_viewed_product_ids),
        SUM(sessions_with_usable_viewed_product_ids)) AS observed_ids_per_covered_view_session,
    100 * SAFE_DIVIDE(SUM(purchasing_sessions), SUM(sessions)) AS session_purchase_pct
FROM
    ecommerce_analytics.v_customer_behavior_daily
GROUP BY visitor_segment
ORDER BY visitor_segment;


-- Step 9.13: Produce product-stage references for Power BI
-- Counts and stage-specific distinct keys reconcile with the prior
-- product export. The distinct product IDs in each stage are not
-- assumed to identify the same products across stages.
-- Do not compute a product conversion rate from these independent
-- stage populations. Recorded units are the eligible purchase subset.

WITH expected AS (

    SELECT * FROM UNNEST([
        STRUCT('view_item' AS event_name, 426 AS products, 1108615 AS pairs, 2655624 AS occurrences, 2748237 AS entries, 0 AS eligible, 0 AS units),
        STRUCT('add_to_cart', 805, 292484, 667279, 667282, 0, 0),
        STRUCT('begin_checkout', 796, 18287, 75742, 76047, 0, 0),
        STRUCT('purchase', 809, 14072, 15509, 15555, 12213, 18087)
    ])

),

actual AS (

    SELECT
        event_name,
        COUNT(DISTINCT product_stage_key) AS stage_products,
        SUM(product_sessions) AS session_product_pairs,
        SUM(product_event_count) AS product_event_occurrences,
        SUM(item_entries) AS retained_item_entries,
        SUM(eligible_purchase_item_entries) AS eligible_purchase_item_entries,
        SUM(recorded_units_eligible_purchase_subset) AS recorded_units_eligible_purchase_subset
    FROM
        ecommerce_analytics.v_product_performance_daily
    GROUP BY event_name

)

SELECT
    event_name,
    stage_products,
    session_product_pairs,
    product_event_occurrences,
    retained_item_entries,
    eligible_purchase_item_entries,
    recorded_units_eligible_purchase_subset,
    IF(
        stage_products IS NOT DISTINCT FROM products
        AND session_product_pairs IS NOT DISTINCT FROM pairs
        AND product_event_occurrences IS NOT DISTINCT FROM occurrences
        AND retained_item_entries IS NOT DISTINCT FROM entries
        AND eligible_purchase_item_entries IS NOT DISTINCT FROM eligible
        AND recorded_units_eligible_purchase_subset IS NOT DISTINCT FROM units,
        'PASS', 'FAIL'
    ) AS validation_status
FROM
    expected
FULL OUTER JOIN actual USING (event_name)
ORDER BY CASE event_name
    WHEN 'view_item' THEN 1
    WHEN 'add_to_cart' THEN 2
    WHEN 'begin_checkout' THEN 3
    WHEN 'purchase' THEN 4
    ELSE 5
END;


-- End of Phase 9.
-- Review the validation_status columns across ALL result sets.
-- Investigate every FAIL before moving on. The documented coverage
-- WARN in Step 9.8 does not invalidate the observed metrics.
-- No fifth CSV export is required. Keep the four validated data files.
-- Use Steps 9.9-9.13 when checking the imported data and DAX measures.


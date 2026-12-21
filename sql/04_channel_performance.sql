-- Phase 5: Acquisition Channel Performance

-- Acquisition information represents recorded original user acquisition.
-- It does not necessarily represent the source of each individual session.
-- All identifiable sessions are retained, including unknown or masked
-- acquisition categories.


-- Step 5.1: Investigate acquisition data coverage

SELECT
    acquisition_status,

    COUNT(*) AS total_sessions,

    COUNT(DISTINCT user_pseudo_id)
        AS distinct_visitor_ids,

    COUNTIF(has_product_view)
        AS product_view_sessions,

    COUNTIF(has_purchase)
        AS purchasing_sessions,

    SAFE_DIVIDE(
        COUNT(*),
        SUM(COUNT(*)) OVER ()
    ) * 100 AS traffic_share_pct,

    SAFE_DIVIDE(
        COUNTIF(has_purchase),
        COUNT(*)
    ) * 100 AS purchase_conversion_pct

FROM
    ecommerce_analytics.v_session_history

GROUP BY
    acquisition_status

ORDER BY
    total_sessions DESC;




-- Step 5.2: Analyse acquisition source performance

-- Distinct visitor counts apply to the complete observation period.
-- Visitors may appear under multiple acquisition sources.
-- Therefore, distinct visitor counts must not be summed across sources.

WITH source_performance AS (

    SELECT
        acquisition_source,

        acquisition_status,

        COUNT(DISTINCT user_pseudo_id)
            AS distinct_visitor_ids,

        COUNT(*) AS total_sessions,

        COUNTIF(has_product_view)
            AS product_view_sessions,

        COUNTIF(has_purchase)
            AS purchasing_sessions,

        SUM(product_view_events)
            AS total_product_view_events

    FROM
        ecommerce_analytics.v_session_history

    GROUP BY
        acquisition_source,
        acquisition_status

)

SELECT
    acquisition_source,

    acquisition_status,

    distinct_visitor_ids,

    total_sessions,

    product_view_sessions,

    purchasing_sessions,

    total_product_view_events,

    SAFE_DIVIDE(
        total_sessions,
        distinct_visitor_ids
    ) AS sessions_per_visitor,

    SAFE_DIVIDE(
        total_product_view_events,
        total_sessions
    ) AS product_views_per_session,

    SAFE_DIVIDE(
        total_sessions,
        SUM(total_sessions) OVER ()
    ) * 100 AS traffic_share_pct,

    SAFE_DIVIDE(
        purchasing_sessions,
        SUM(purchasing_sessions) OVER ()
    ) * 100 AS purchasing_session_share_pct,

    SAFE_DIVIDE(
        purchasing_sessions,
        total_sessions
    ) * 100 AS purchase_conversion_pct

FROM
    source_performance

ORDER BY
    total_sessions DESC;




-- Step 5.3: Compare acquisition source and medium performance

-- Compare recorded acquisition pairs against the overall
-- observed session purchase conversion rate.
-- The benchmark includes all identifiable sessions.

WITH channel_performance AS (

    SELECT
        acquisition_source,

        acquisition_medium,

        acquisition_status,

        COUNT(DISTINCT user_pseudo_id)
            AS distinct_visitor_ids,

        COUNT(*) AS total_sessions,

        COUNTIF(has_product_view)
            AS product_view_sessions,

        COUNTIF(has_purchase)
            AS purchasing_sessions

    FROM
        ecommerce_analytics.v_session_history

    GROUP BY
        acquisition_source,
        acquisition_medium,
        acquisition_status

),

channel_metrics AS (

    SELECT
        *,

        SAFE_DIVIDE(
            total_sessions,
            SUM(total_sessions) OVER ()
        ) * 100 AS traffic_share_pct,

        SAFE_DIVIDE(
            purchasing_sessions,
            SUM(purchasing_sessions) OVER ()
        ) * 100 AS purchasing_session_share_pct,

        SAFE_DIVIDE(
            purchasing_sessions,
            total_sessions
        ) * 100 AS purchase_conversion_pct,

        SAFE_DIVIDE(
            SUM(purchasing_sessions) OVER (),
            SUM(total_sessions) OVER ()
        ) * 100 AS overall_conversion_pct

    FROM
        channel_performance

)

SELECT
    acquisition_source,

    acquisition_medium,

    acquisition_status,

    distinct_visitor_ids,

    total_sessions,

    product_view_sessions,

    purchasing_sessions,

    traffic_share_pct,

    purchasing_session_share_pct,

    purchase_conversion_pct,

    overall_conversion_pct,

    purchase_conversion_pct - overall_conversion_pct
        AS conversion_difference_pp,

    SAFE_DIVIDE(
        purchase_conversion_pct,
        overall_conversion_pct
    ) AS conversion_index,

    DENSE_RANK() OVER (
        ORDER BY total_sessions DESC
    ) AS traffic_volume_rank,

    CASE
        WHEN acquisition_status != 'usable'
            THEN 'unresolved_acquisition'

        WHEN purchase_conversion_pct > overall_conversion_pct
            THEN 'above_overall_rate'

        WHEN purchase_conversion_pct < overall_conversion_pct
            THEN 'below_overall_rate'

        ELSE 'equal_to_overall_rate'

    END AS conversion_performance

FROM
    channel_metrics

ORDER BY
    total_sessions DESC,
    acquisition_source,
    acquisition_medium;




-- Step 5.4: Compare acquisition performance across devices

SELECT
    acquisition_source,

    acquisition_medium,

    acquisition_status,

    device_category,

    COUNT(*) AS total_sessions,

    COUNTIF(has_product_view)
        AS product_view_sessions,

    COUNTIF(has_purchase)
        AS purchasing_sessions,

    SAFE_DIVIDE(
        COUNTIF(has_product_view),
        COUNT(*)
    ) * 100 AS product_view_session_pct,

    SAFE_DIVIDE(
        COUNTIF(has_purchase),
        COUNT(*)
    ) * 100 AS purchase_conversion_pct

FROM
    ecommerce_analytics.v_session_history

GROUP BY
    acquisition_source,
    acquisition_medium,
    acquisition_status,
    device_category

ORDER BY
    acquisition_source,
    acquisition_medium,
    total_sessions DESC;




-- Step 5.5: Create daily acquisition performance view

-- Granularity:
-- One row per session date, acquisition source,
-- acquisition medium, acquisition status and device.
--
-- Export additive session counts instead of pre-calculated rates.
-- Conversion rates and traffic shares will be calculated in Power BI
-- using DAX to respect the selected filter context.
--
-- Distinct visitor counts are excluded from the daily export
-- because visitors can appear across multiple dates and categories.

CREATE OR REPLACE VIEW
    ecommerce_analytics.v_channel_performance_daily AS

SELECT
    session_date AS date,

    acquisition_source,

    acquisition_medium,

    acquisition_status,

    device_category AS device,

    COUNT(*) AS sessions,

    COUNTIF(has_product_view)
        AS product_view_sessions,

    COUNTIF(has_purchase)
        AS purchasing_sessions

FROM
    ecommerce_analytics.v_session_history

GROUP BY
    session_date,
    acquisition_source,
    acquisition_medium,
    acquisition_status,
    device_category;




-- Step 5.6: Validate daily acquisition performance

-- Reconcile aggregated metrics against the validated
-- session-level analytical view and Phase 4 benchmarks.

WITH export_checks AS (

    SELECT
        COUNT(*) - COUNT(
            DISTINCT TO_JSON_STRING(
                STRUCT(
                    date,
                    acquisition_source,
                    acquisition_medium,
                    acquisition_status,
                    device
                )
            )
        ) AS duplicate_grain_rows,

        ABS(
            COALESCE(SUM(sessions), 0) - 360129
        ) AS session_count_difference,

        ABS(
            COALESCE(SUM(product_view_sessions), 0) - 77020
        ) AS product_view_session_difference,

        ABS(
            COALESCE(SUM(purchasing_sessions), 0) - 4848
        ) AS purchasing_session_difference,

        ABS(
            COALESCE(
                SUM(
                    IF(
                        acquisition_status = 'usable',
                        sessions,
                        0
                    )
                ),
                0
            ) - 240603
        ) AS usable_acquisition_difference,

        ABS(
            COALESCE(
                SUM(
                    IF(
                        acquisition_status = 'unknown_or_masked',
                        sessions,
                        0
                    )
                ),
                0
            ) - 119526
        ) AS unknown_acquisition_difference,

        ABS(
            COALESCE(
                SUM(IF(device = 'desktop', sessions, 0)),
                0
            ) - 208942
        ) AS desktop_session_difference,

        ABS(
            COALESCE(
                SUM(IF(device = 'mobile', sessions, 0)),
                0
            ) - 143185
        ) AS mobile_session_difference,

        ABS(
            COALESCE(
                SUM(IF(device = 'tablet', sessions, 0)),
                0
            ) - 8002
        ) AS tablet_session_difference,

        ABS(
            COUNT(DISTINCT date) - 92
        ) AS observation_day_difference,

        IF(
            MIN(date) = DATE '2020-11-01'
            AND MAX(date) = DATE '2021-01-31',
            0,
            1
        ) AS invalid_date_coverage,

        COUNTIF(
            date IS NULL
            OR acquisition_source IS NULL
            OR acquisition_medium IS NULL
            OR acquisition_status IS NULL
            OR device IS NULL
        ) AS missing_dimension_rows,

        COUNTIF(
            sessions <= 0

            OR product_view_sessions < 0

            OR purchasing_sessions < 0

            OR product_view_sessions > sessions

            OR purchasing_sessions > sessions
        ) AS invalid_metric_rows,

        COUNTIF(
            acquisition_status NOT IN (
                'usable',
                'unknown_or_masked'
            )
        ) AS unexpected_acquisition_status_rows,

        COUNTIF(
            device NOT IN (
                'desktop',
                'mobile',
                'tablet'
            )
        ) AS unexpected_device_rows

    FROM
        ecommerce_analytics.v_channel_performance_daily

),

validation_results AS (

    SELECT
        check_name,

        violations

    FROM
        export_checks

    UNPIVOT (

        violations FOR check_name IN (
            duplicate_grain_rows,
            session_count_difference,
            product_view_session_difference,
            purchasing_session_difference,
            usable_acquisition_difference,
            unknown_acquisition_difference,
            desktop_session_difference,
            mobile_session_difference,
            tablet_session_difference,
            observation_day_difference,
            invalid_date_coverage,
            missing_dimension_rows,
            invalid_metric_rows,
            unexpected_acquisition_status_rows,
            unexpected_device_rows
        )

    )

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




-- Step 5.7: Final acquisition dataset for Power BI

-- Export the results of this query to:
-- data/channel_performance.csv
--
-- Each row contains additive session metrics at the defined
-- date, acquisition and device granularity.

SELECT
    date,

    acquisition_source,

    acquisition_medium,

    acquisition_status,

    device,

    sessions,

    product_view_sessions,

    purchasing_sessions

FROM
    ecommerce_analytics.v_channel_performance_daily

ORDER BY
    date,
    acquisition_source,
    acquisition_medium,
    acquisition_status,
    device;
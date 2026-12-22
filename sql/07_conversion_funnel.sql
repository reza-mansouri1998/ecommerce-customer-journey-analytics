-- Phase 8: Conversion Funnel Analysis
-- File: 07_conversion_funnel.sql
--
-- Dependencies:
-- ecommerce_analytics.v_clean_events
-- ecommerce_analytics.v_session_history
-- ecommerce_analytics.v_customer_behavior_daily
--
-- Observation period: 2020-11-01 to 2021-01-31
-- Unit of analysis: observed shopping session.
-- Primary funnel: view_item -> add_to_cart -> begin_checkout -> purchase.
-- Require strictly increasing event timestamps.
-- Count each session once per qualifying stage.
-- The primary denominator is sessions containing a product view.
-- Same-product conversion is not supported by the observed identifiers.
-- Observed incomplete journeys are not proof of actual abandonment.


-- Step 8.1: Investigate unsequenced funnel event coverage
-- Event presence alone does not establish a valid purchasing journey.

SELECT
    COUNT(*) AS total_sessions,

    SUM(product_view_events) AS total_view_events,

    SUM(add_to_cart_events) AS total_cart_events,

    SUM(checkout_events) AS total_checkout_events,

    SUM(purchase_events) AS total_purchase_events,

    COUNTIF(has_product_view) AS product_view_sessions,

    COUNTIF(add_to_cart_events > 0) AS raw_cart_sessions,

    COUNTIF(checkout_events > 0) AS raw_checkout_sessions,

    COUNTIF(has_purchase) AS purchasing_sessions,

    COUNTIF(
        has_product_view
        AND add_to_cart_events > 0
        AND checkout_events > 0
        AND has_purchase
    ) AS sessions_with_all_four_events,

    COUNTIF(
        has_purchase
        AND NOT has_product_view
    ) AS purchasing_sessions_without_view,

    COUNTIF(
        has_purchase
        AND (
            NOT has_product_view
            OR add_to_cart_events = 0
            OR checkout_events = 0
        )
    ) AS purchasing_sessions_missing_prior_stage

FROM
    ecommerce_analytics.v_session_history;


-- Step 8.2: Investigate equal timestamps between funnel stages
-- The strict funnel does not invent an order for simultaneous events.
-- The sensitivity analysis will allow view/cart equality only.

WITH timestamp_groups AS (

    SELECT
        session_key,

        event_timestamp,

        COUNT(DISTINCT event_name) AS distinct_funnel_events,

        LOGICAL_OR(event_name = 'view_item') AS has_view,

        LOGICAL_OR(event_name = 'add_to_cart') AS has_cart,

        LOGICAL_OR(event_name = 'begin_checkout') AS has_checkout,

        LOGICAL_OR(event_name = 'purchase') AS has_purchase

    FROM
        ecommerce_analytics.v_clean_events

    WHERE
        event_name IN (
            'view_item',
            'add_to_cart',
            'begin_checkout',
            'purchase'
        )

    GROUP BY
        session_key,
        event_timestamp

)

SELECT
    COUNTIF(distinct_funnel_events > 1)
        AS timestamp_groups_with_multiple_stages,

    COUNTIF(has_view AND has_cart)
        AS view_cart_tied_timestamp_groups,

    COUNT(DISTINCT IF(
        has_view AND has_cart,
        session_key,
        NULL
    )) AS sessions_with_view_cart_ties,

    COUNTIF(has_cart AND has_checkout)
        AS cart_checkout_tied_timestamp_groups,

    COUNTIF(has_checkout AND has_purchase)
        AS checkout_purchase_tied_timestamp_groups,

    COUNTIF(
        distinct_funnel_events > 1
        AND NOT (
            distinct_funnel_events = 2
            AND has_view
            AND has_cart
        )
    ) AS other_multi_stage_timestamp_groups

FROM
    timestamp_groups;


-- Step 8.3: Create session-level ordered conversion funnel
-- Select the earliest product view.
-- Then find the earliest event satisfying each preceding stage.
-- An earlier qualifying event leaves the largest opportunity for
-- a subsequent event to satisfy the remaining sequence.
--
-- Example: cart -> view -> cart -> checkout -> purchase
-- The first cart is ignored, but the later qualifying cart is retained.
--
-- The sensitivity variant differs only at the view/cart comparison.
-- Both variants require strict cart/checkout and checkout/purchase order.
-- No item arrays are unnested; this is a session-level funnel.

CREATE OR REPLACE VIEW
    ecommerce_analytics.v_session_funnel AS

WITH session_event_sequences AS (

    SELECT
        session_key,

        MIN(IF(
            event_name = 'view_item',
            event_timestamp,
            NULL
        )) AS first_view_timestamp,

        ARRAY_AGG(
            IF(event_name = 'add_to_cart', event_timestamp, NULL)
            IGNORE NULLS
        ) AS cart_timestamps,

        ARRAY_AGG(
            IF(event_name = 'begin_checkout', event_timestamp, NULL)
            IGNORE NULLS
        ) AS checkout_timestamps,

        ARRAY_AGG(
            IF(event_name = 'purchase', event_timestamp, NULL)
            IGNORE NULLS
        ) AS purchase_timestamps

    FROM
        ecommerce_analytics.v_clean_events

    WHERE
        event_name IN (
            'view_item',
            'add_to_cart',
            'begin_checkout',
            'purchase'
        )

    GROUP BY
        session_key

),

qualified_carts AS (

    SELECT
        *,

        (
            SELECT MIN(ts)
            FROM UNNEST(cart_timestamps) AS ts
            WHERE ts > first_view_timestamp
        ) AS strict_cart_timestamp,

        (
            SELECT MIN(ts)
            FROM UNNEST(cart_timestamps) AS ts
            WHERE ts >= first_view_timestamp
        ) AS relaxed_cart_timestamp

    FROM
        session_event_sequences

),

qualified_checkouts AS (

    SELECT
        *,

        (
            SELECT MIN(ts)
            FROM UNNEST(checkout_timestamps) AS ts
            WHERE ts > strict_cart_timestamp
        ) AS strict_checkout_timestamp,

        (
            SELECT MIN(ts)
            FROM UNNEST(checkout_timestamps) AS ts
            WHERE ts > relaxed_cart_timestamp
        ) AS relaxed_checkout_timestamp

    FROM
        qualified_carts

),

qualified_purchases AS (

    SELECT
        session_key,

        first_view_timestamp,

        strict_cart_timestamp,

        strict_checkout_timestamp,

        (
            SELECT MIN(ts)
            FROM UNNEST(purchase_timestamps) AS ts
            WHERE ts > strict_checkout_timestamp
        ) AS strict_purchase_timestamp,

        relaxed_cart_timestamp,

        relaxed_checkout_timestamp,

        (
            SELECT MIN(ts)
            FROM UNNEST(purchase_timestamps) AS ts
            WHERE ts > relaxed_checkout_timestamp
        ) AS relaxed_purchase_timestamp

    FROM
        qualified_checkouts

),

session_funnel AS (

    SELECT
        s.session_key,

        s.session_date,

        s.device_category,

        s.visitor_segment,

        s.product_view_events,

        s.add_to_cart_events,

        s.checkout_events,

        s.purchase_events,

        s.has_product_view,

        s.has_purchase,

        f.first_view_timestamp,

        f.strict_cart_timestamp,

        f.strict_checkout_timestamp,

        f.strict_purchase_timestamp,

        f.relaxed_cart_timestamp,

        f.relaxed_checkout_timestamp,

        f.relaxed_purchase_timestamp

    FROM
        ecommerce_analytics.v_session_history AS s

    LEFT JOIN
        qualified_purchases AS f
        ON s.session_key = f.session_key

)

SELECT
    *,

    first_view_timestamp IS NOT NULL AS reached_view,

    strict_cart_timestamp IS NOT NULL AS reached_cart,

    strict_checkout_timestamp IS NOT NULL AS reached_checkout,

    strict_purchase_timestamp IS NOT NULL AS completed_funnel,

    relaxed_cart_timestamp IS NOT NULL AS relaxed_reached_cart,

    relaxed_checkout_timestamp IS NOT NULL AS relaxed_reached_checkout,

    relaxed_purchase_timestamp IS NOT NULL AS relaxed_completed_funnel,

    CASE
        WHEN first_view_timestamp IS NULL THEN 'no_observed_view'

        WHEN strict_cart_timestamp IS NULL THEN 'view_only'

        WHEN strict_checkout_timestamp IS NULL THEN 'cart_without_qualifying_checkout'

        WHEN strict_purchase_timestamp IS NULL THEN 'checkout_without_qualifying_purchase'

        ELSE 'completed_funnel'
    END AS strict_journey_status,

    CASE
        WHEN NOT has_purchase THEN 'no_purchase_event'

        WHEN strict_purchase_timestamp IS NOT NULL THEN 'completed_strict_funnel'

        WHEN first_view_timestamp IS NULL THEN 'missing_product_view'

        WHEN add_to_cart_events = 0 THEN 'missing_cart_event'

        WHEN strict_cart_timestamp IS NULL THEN 'no_cart_after_view'

        WHEN checkout_events = 0 THEN 'missing_checkout_event'

        WHEN strict_checkout_timestamp IS NULL THEN 'no_checkout_after_qualifying_cart'

        ELSE 'no_purchase_after_qualifying_checkout'
    END AS purchase_journey_status

FROM
    session_funnel;


-- Step 8.4: Calculate strict funnel conversion and abandonment
-- Report the sensitivity variant alongside the strict result.
-- The relaxed variant is diagnostic only and is not the final KPI.
-- SAFE_DIVIDE returns NULL if an eligible denominator is zero.

WITH funnel_counts AS (

    SELECT
        variant.rule_name,

        COUNT(*) AS total_sessions,

        COUNTIF(reached_view) AS views,

        COUNTIF(variant.reached_cart) AS carts,

        COUNTIF(variant.reached_checkout) AS checkouts,

        COUNTIF(variant.completed_funnel) AS purchases,

        COUNTIF(has_purchase) AS purchasing_sessions

    FROM
        ecommerce_analytics.v_session_funnel

    CROSS JOIN UNNEST([

        STRUCT(
            'strict' AS rule_name,
            reached_cart AS reached_cart,
            reached_checkout AS reached_checkout,
            completed_funnel AS completed_funnel
        ),

        STRUCT(
            'allow_view_cart_tie',
            relaxed_reached_cart,
            relaxed_reached_checkout,
            relaxed_completed_funnel
        )

    ]) AS variant

    GROUP BY
        variant.rule_name

)

SELECT
    *,

    views - carts AS lost_before_cart,

    carts - checkouts AS lost_before_checkout,

    checkouts - purchases AS lost_during_checkout,

    views - purchases AS incomplete_view_journeys,

    purchasing_sessions - purchases
        AS purchase_sessions_outside_completed_funnel,

    100 * SAFE_DIVIDE(carts, views)
        AS view_to_cart_conversion_pct,

    100 * SAFE_DIVIDE(checkouts, carts)
        AS cart_to_checkout_conversion_pct,

    100 * SAFE_DIVIDE(purchases, checkouts)
        AS checkout_completion_pct,

    100 * SAFE_DIVIDE(purchases, views)
        AS overall_funnel_conversion_pct,

    100 * SAFE_DIVIDE(views - carts, views)
        AS view_abandonment_pct,

    100 * SAFE_DIVIDE(carts - checkouts, carts)
        AS cart_abandonment_pct,

    100 * SAFE_DIVIDE(checkouts - purchases, checkouts)
        AS checkout_abandonment_pct,

    100 * SAFE_DIVIDE(purchasing_sessions, total_sessions)
        AS overall_session_purchase_conversion_pct

FROM
    funnel_counts

ORDER BY
    CASE rule_name
        WHEN 'strict' THEN 1
        ELSE 2
    END;


-- Step 8.5: Quantify the effect of the view/cart timestamp rule
-- Measure additional qualifying sessions, not the number of tied events.
-- A session with a tie may still satisfy the strict funnel later.

SELECT
    COUNTIF(reached_cart) AS strict_cart_sessions,

    COUNTIF(relaxed_reached_cart) AS relaxed_cart_sessions,

    COUNTIF(
        relaxed_reached_cart
        AND NOT reached_cart
    ) AS additional_cart_sessions,

    COUNTIF(reached_checkout) AS strict_checkout_sessions,

    COUNTIF(relaxed_reached_checkout) AS relaxed_checkout_sessions,

    COUNTIF(
        relaxed_reached_checkout
        AND NOT reached_checkout
    ) AS additional_checkout_sessions,

    COUNTIF(completed_funnel) AS strict_completed_journeys,

    COUNTIF(relaxed_completed_funnel) AS relaxed_completed_journeys,

    COUNTIF(
        relaxed_completed_funnel
        AND NOT completed_funnel
    ) AS additional_completed_journeys,

    100 * SAFE_DIVIDE(
        COUNTIF(completed_funnel),
        COUNTIF(reached_view)
    ) AS strict_conversion_pct,

    100 * SAFE_DIVIDE(
        COUNTIF(relaxed_completed_funnel),
        COUNTIF(reached_view)
    ) AS relaxed_conversion_pct,

    100 * SAFE_DIVIDE(
        COUNTIF(relaxed_completed_funnel) - COUNTIF(completed_funnel),
        COUNTIF(reached_view)
    ) AS conversion_difference_percentage_points

FROM
    ecommerce_analytics.v_session_funnel;


-- Step 8.6: Investigate purchasing sessions outside the strict funnel
-- Classify each purchasing session by its first blocking stage.
-- Missing or nonqualifying earlier stages are not proof that the
-- customer never completed them in another session or unobserved data.

SELECT
    purchase_journey_status,

    COUNT(*) AS purchasing_sessions,

    100 * SAFE_DIVIDE(
        COUNT(*),
        SUM(COUNT(*)) OVER ()
    ) AS purchasing_session_share_pct,

    COUNTIF(relaxed_completed_funnel AND NOT completed_funnel)
        AS additional_completions_under_relaxed_rule

FROM
    ecommerce_analytics.v_session_funnel

WHERE
    has_purchase

GROUP BY
    purchase_journey_status

ORDER BY
    purchasing_sessions DESC,
    purchase_journey_status;


-- Step 8.7: Compare the strict conversion funnel by device and visitor segment
-- All eligible sessions are retained, including sessions without views.
-- Funnel rates use stage-specific denominators, not all website sessions.

WITH segment_funnel AS (

    SELECT
        device_category,

        visitor_segment,

        COUNT(*) AS total_sessions,

        COUNTIF(reached_view) AS views,

        COUNTIF(reached_cart) AS carts,

        COUNTIF(reached_checkout) AS checkouts,

        COUNTIF(completed_funnel) AS purchases,

        COUNTIF(has_purchase) AS purchasing_sessions

    FROM
        ecommerce_analytics.v_session_funnel

    GROUP BY
        device_category,
        visitor_segment

)

SELECT
    *,

    views - carts AS lost_before_cart,

    carts - checkouts AS lost_before_checkout,

    checkouts - purchases AS lost_during_checkout,

    views - purchases AS incomplete_view_journeys,

    100 * SAFE_DIVIDE(carts, views)
        AS view_to_cart_conversion_pct,

    100 * SAFE_DIVIDE(checkouts, carts)
        AS cart_to_checkout_conversion_pct,

    100 * SAFE_DIVIDE(purchases, checkouts)
        AS checkout_completion_pct,

    100 * SAFE_DIVIDE(purchases, views)
        AS overall_funnel_conversion_pct,

    100 * SAFE_DIVIDE(purchasing_sessions, total_sessions)
        AS session_purchase_conversion_pct

FROM
    segment_funnel

ORDER BY
    device_category,
    visitor_segment;


-- Step 8.8: Analyse strict funnel conversion trends by month
-- Assign all activity in a session to its observed session start date.
-- Boundary sessions may be incompletely observed.

WITH monthly_funnel AS (

    SELECT
        DATE_TRUNC(session_date, MONTH) AS month,

        COUNT(*) AS total_sessions,

        COUNTIF(reached_view) AS views,

        COUNTIF(reached_cart) AS carts,

        COUNTIF(reached_checkout) AS checkouts,

        COUNTIF(completed_funnel) AS purchases,

        COUNTIF(has_purchase) AS purchasing_sessions

    FROM
        ecommerce_analytics.v_session_funnel

    GROUP BY
        month

)

SELECT
    *,

    100 * SAFE_DIVIDE(carts, views)
        AS view_to_cart_conversion_pct,

    100 * SAFE_DIVIDE(checkouts, carts)
        AS cart_to_checkout_conversion_pct,

    100 * SAFE_DIVIDE(purchases, checkouts)
        AS checkout_completion_pct,

    100 * SAFE_DIVIDE(purchases, views)
        AS overall_funnel_conversion_pct,

    100 * SAFE_DIVIDE(purchasing_sessions, total_sessions)
        AS session_purchase_conversion_pct

FROM
    monthly_funnel

ORDER BY
    month;


-- Step 8.8a: Diagnose missing cart event coverage
-- Investigate November dates with checkout and purchase activity
-- but no recorded add-to-cart events in the retained session data.
-- Observed result: November 2-15 and November 21-24 have no
-- recorded cart events, but do have checkout and purchase sessions.
-- These gaps affect 18 session dates, 61,758 sessions,
-- 14,658 product-view sessions and 814 purchasing sessions.
-- The underlying cause cannot be established from this query alone.
-- Retain all dates; do not impute missing events or change the
-- strict funnel definition. Interpret monthly comparisons cautiously.

SELECT
    session_date AS date,

    COUNT(*) AS sessions,

    COUNTIF(has_product_view) AS product_view_sessions,

    SUM(add_to_cart_events) AS raw_cart_events,

    COUNTIF(add_to_cart_events > 0) AS raw_cart_sessions,

    COUNTIF(reached_cart) AS strict_cart_sessions,

    COUNTIF(relaxed_reached_cart) AS relaxed_cart_sessions,

    COUNTIF(checkout_events > 0) AS raw_checkout_sessions,

    COUNTIF(has_purchase) AS purchasing_sessions,

    COUNTIF(completed_funnel) AS completed_funnels

FROM
    ecommerce_analytics.v_session_funnel

WHERE
    session_date BETWEEN DATE '2020-11-01'
                     AND DATE '2020-11-30'

GROUP BY
    date

ORDER BY
    date;


-- Step 8.9: Create daily conversion funnel export view
-- Grain: one row per session date, device and visitor segment.
-- Export additive strict funnel counts and the general purchasing
-- session count, so the two conversion definitions stay distinct.
-- Do not remove groups containing zero product-view sessions.

CREATE OR REPLACE VIEW
    ecommerce_analytics.v_conversion_funnel_daily AS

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
    date,
    device,
    visitor_segment;


-- Step 8.10: Validate individual session sequences
-- Independently recover the earliest qualifying timestamps by joining
-- the reconstructed sessions back to the original event stream.
-- This checks both event existence and the earliest qualifying choice.
-- Compare each selected timestamp with the source-derived minimum.

WITH event_witnesses AS (

    SELECT
        f.session_key,

        MIN(IF(
            e.event_name = 'view_item',
            e.event_timestamp,
            NULL
        )) AS expected_view_timestamp,

        MIN(IF(
            e.event_name = 'add_to_cart'
            AND e.event_timestamp > f.first_view_timestamp,
            e.event_timestamp,
            NULL
        )) AS expected_strict_cart_timestamp,

        MIN(IF(
            e.event_name = 'begin_checkout'
            AND e.event_timestamp > f.strict_cart_timestamp,
            e.event_timestamp,
            NULL
        )) AS expected_strict_checkout_timestamp,

        MIN(IF(
            e.event_name = 'purchase'
            AND e.event_timestamp > f.strict_checkout_timestamp,
            e.event_timestamp,
            NULL
        )) AS expected_strict_purchase_timestamp,

        MIN(IF(
            e.event_name = 'add_to_cart'
            AND e.event_timestamp >= f.first_view_timestamp,
            e.event_timestamp,
            NULL
        )) AS expected_relaxed_cart_timestamp,

        MIN(IF(
            e.event_name = 'begin_checkout'
            AND e.event_timestamp > f.relaxed_cart_timestamp,
            e.event_timestamp,
            NULL
        )) AS expected_relaxed_checkout_timestamp,

        MIN(IF(
            e.event_name = 'purchase'
            AND e.event_timestamp > f.relaxed_checkout_timestamp,
            e.event_timestamp,
            NULL
        )) AS expected_relaxed_purchase_timestamp

    FROM
        ecommerce_analytics.v_session_funnel AS f

    LEFT JOIN
        ecommerce_analytics.v_clean_events AS e
        ON f.session_key = e.session_key
        AND e.event_name IN (
            'view_item',
            'add_to_cart',
            'begin_checkout',
            'purchase'
        )

    GROUP BY
        f.session_key

),

session_checks AS (

    SELECT
        COUNT(*) AS total_sessions,

        COUNT(DISTINCT f.session_key) AS unique_sessions,

        COUNTIF(f.reached_view) AS view_sessions,

        COUNTIF(f.has_purchase) AS purchasing_sessions,

        COUNTIF(
            f.has_product_view IS DISTINCT FROM f.reached_view
            OR (f.product_view_events > 0) IS DISTINCT FROM f.reached_view
            OR (f.purchase_events > 0) IS DISTINCT FROM f.has_purchase
        ) AS raw_event_flag_mismatches,

        COUNTIF(
            f.reached_cart AND NOT f.reached_view
            OR f.reached_checkout AND NOT f.reached_cart
            OR f.completed_funnel AND NOT f.reached_checkout
        ) AS invalid_strict_stage_rows,

        COUNTIF(
            f.relaxed_reached_cart AND NOT f.reached_view
            OR f.relaxed_reached_checkout AND NOT f.relaxed_reached_cart
            OR f.relaxed_completed_funnel AND NOT f.relaxed_reached_checkout
        ) AS invalid_relaxed_stage_rows,

        COUNTIF(
            f.reached_cart
            AND f.strict_cart_timestamp <= f.first_view_timestamp

            OR f.reached_checkout
            AND f.strict_checkout_timestamp <= f.strict_cart_timestamp

            OR f.completed_funnel
            AND f.strict_purchase_timestamp <= f.strict_checkout_timestamp
        ) AS invalid_strict_timestamp_rows,

        COUNTIF(
            f.relaxed_reached_cart
            AND f.relaxed_cart_timestamp < f.first_view_timestamp

            OR f.relaxed_reached_checkout
            AND f.relaxed_checkout_timestamp <= f.relaxed_cart_timestamp

            OR f.relaxed_completed_funnel
            AND f.relaxed_purchase_timestamp <= f.relaxed_checkout_timestamp
        ) AS invalid_relaxed_timestamp_rows,

        COUNTIF(
            f.reached_cart AND NOT f.relaxed_reached_cart
            OR f.reached_checkout AND NOT f.relaxed_reached_checkout
            OR f.completed_funnel AND NOT f.relaxed_completed_funnel

            OR f.reached_cart
            AND f.relaxed_cart_timestamp > f.strict_cart_timestamp

            OR f.reached_checkout
            AND f.relaxed_checkout_timestamp > f.strict_checkout_timestamp

            OR f.completed_funnel
            AND f.relaxed_purchase_timestamp > f.strict_purchase_timestamp
        ) AS invalid_sensitivity_rows,

        COUNTIF(
            f.reached_cart AND f.add_to_cart_events <= 0

            OR f.reached_checkout AND f.checkout_events <= 0

            OR f.completed_funnel AND NOT f.has_purchase

            OR f.relaxed_reached_cart AND f.add_to_cart_events <= 0

            OR f.relaxed_reached_checkout AND f.checkout_events <= 0

            OR f.relaxed_completed_funnel AND NOT f.has_purchase
        ) AS qualifying_stage_without_raw_event,

        COUNTIF(
            f.first_view_timestamp IS DISTINCT FROM w.expected_view_timestamp
            OR f.strict_cart_timestamp IS DISTINCT FROM w.expected_strict_cart_timestamp
            OR f.strict_checkout_timestamp IS DISTINCT FROM w.expected_strict_checkout_timestamp
            OR f.strict_purchase_timestamp IS DISTINCT FROM w.expected_strict_purchase_timestamp
        ) AS strict_event_witness_mismatches,

        COUNTIF(
            f.relaxed_cart_timestamp IS DISTINCT FROM w.expected_relaxed_cart_timestamp
            OR f.relaxed_checkout_timestamp IS DISTINCT FROM w.expected_relaxed_checkout_timestamp
            OR f.relaxed_purchase_timestamp IS DISTINCT FROM w.expected_relaxed_purchase_timestamp
        ) AS relaxed_event_witness_mismatches,

        COUNTIF(w.session_key IS NULL)
            AS missing_event_witness_rows,

        COUNTIF(
            (f.purchase_journey_status = 'completed_strict_funnel')
                IS DISTINCT FROM f.completed_funnel

            OR (f.purchase_journey_status = 'no_purchase_event')
                IS DISTINCT FROM (NOT f.has_purchase)

            OR (f.strict_journey_status = 'completed_funnel')
                IS DISTINCT FROM f.completed_funnel
        ) AS journey_classification_mismatches

    FROM
        ecommerce_analytics.v_session_funnel AS f

    LEFT JOIN
        event_witnesses AS w
        ON f.session_key = w.session_key

),

validation_results AS (

    SELECT
        check_result.check_name,

        check_result.violations

    FROM
        session_checks AS s

    CROSS JOIN UNNEST([

        STRUCT(
            'session_count_difference' AS check_name,
            ABS(s.total_sessions - 360129) AS violations
        ),

        STRUCT('duplicate_session_rows', s.total_sessions - s.unique_sessions),

        STRUCT('view_session_difference', ABS(s.view_sessions - 77020)),

        STRUCT('purchasing_session_difference', ABS(s.purchasing_sessions - 4848)),

        STRUCT('raw_event_flag_mismatches', s.raw_event_flag_mismatches),

        STRUCT('invalid_strict_stage_rows', s.invalid_strict_stage_rows),

        STRUCT('invalid_relaxed_stage_rows', s.invalid_relaxed_stage_rows),

        STRUCT('invalid_strict_timestamp_rows', s.invalid_strict_timestamp_rows),

        STRUCT('invalid_relaxed_timestamp_rows', s.invalid_relaxed_timestamp_rows),

        STRUCT('invalid_sensitivity_rows', s.invalid_sensitivity_rows),

        STRUCT('qualifying_stage_without_raw_event', s.qualifying_stage_without_raw_event),

        STRUCT('strict_event_witness_mismatches', s.strict_event_witness_mismatches),

        STRUCT('relaxed_event_witness_mismatches', s.relaxed_event_witness_mismatches),

        STRUCT('missing_event_witness_rows', s.missing_event_witness_rows),

        STRUCT('journey_classification_mismatches', s.journey_classification_mismatches)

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


-- Step 8.11: Validate the daily conversion funnel export
-- Reconcile all six additive metrics with session-level results.
-- Compare compatible metrics with Phase 6 at the exact same grain.
-- Never compare strict funnel purchases directly with all purchasing
-- sessions as if they were the same metric.

WITH export_checks AS (

    SELECT
        COUNT(*) AS export_rows,

        COUNT(DISTINCT TO_JSON_STRING(STRUCT(
            date,
            device,
            visitor_segment
        ))) AS unique_grain_rows,

        COUNT(DISTINCT date) AS observation_days,

        MIN(date) AS first_date,

        MAX(date) AS last_date,

        COALESCE(SUM(sessions), 0) AS total_sessions,

        COALESCE(SUM(views), 0) AS total_views,

        COALESCE(SUM(carts), 0) AS total_carts,

        COALESCE(SUM(checkouts), 0) AS total_checkouts,

        COALESCE(SUM(purchases), 0) AS total_purchases,

        COALESCE(SUM(purchasing_sessions), 0) AS total_purchasing_sessions,

        COALESCE(SUM(IF(device = 'desktop', sessions, 0)), 0)
            AS desktop_sessions,

        COALESCE(SUM(IF(device = 'mobile', sessions, 0)), 0)
            AS mobile_sessions,

        COALESCE(SUM(IF(device = 'tablet', sessions, 0)), 0)
            AS tablet_sessions,

        COALESCE(SUM(IF(visitor_segment = 'first_observed', sessions, 0)), 0)
            AS first_observed_sessions,

        COALESCE(SUM(IF(visitor_segment = 'returning', sessions, 0)), 0)
            AS returning_sessions,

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
            OR views IS NULL
            OR carts IS NULL
            OR checkouts IS NULL
            OR purchases IS NULL
            OR purchasing_sessions IS NULL
            OR sessions <= 0
            OR views < 0
            OR carts < 0
            OR checkouts < 0
            OR purchases < 0
            OR purchasing_sessions < 0
            OR views > sessions
            OR carts > views
            OR checkouts > carts
            OR purchases > checkouts
            OR purchasing_sessions > sessions
            OR purchases > purchasing_sessions
        ) AS invalid_metric_rows

    FROM
        ecommerce_analytics.v_conversion_funnel_daily

),

session_totals AS (

    SELECT
        COUNT(*) AS total_sessions,

        COUNTIF(reached_view) AS total_views,

        COUNTIF(reached_cart) AS total_carts,

        COUNTIF(reached_checkout) AS total_checkouts,

        COUNTIF(completed_funnel) AS total_purchases,

        COUNTIF(has_purchase) AS total_purchasing_sessions

    FROM
        ecommerce_analytics.v_session_funnel

),

customer_behavior_grain_checks AS (

    SELECT
        COUNTIF(
            f.date IS NULL
            OR b.date IS NULL
        ) AS unmatched_grain_rows,

        COUNTIF(f.sessions IS DISTINCT FROM b.sessions)
            AS session_grain_mismatches,

        COUNTIF(f.views IS DISTINCT FROM b.product_view_sessions)
            AS view_grain_mismatches,

        COUNTIF(f.purchasing_sessions IS DISTINCT FROM b.purchasing_sessions)
            AS purchase_grain_mismatches

    FROM
        ecommerce_analytics.v_conversion_funnel_daily AS f

    FULL OUTER JOIN
        ecommerce_analytics.v_customer_behavior_daily AS b
        ON f.date = b.date
        AND f.device = b.device
        AND f.visitor_segment = b.visitor_segment

),

validation_results AS (

    SELECT
        check_result.check_name,

        check_result.violations

    FROM
        export_checks AS e

    CROSS JOIN
        session_totals AS s

    CROSS JOIN
        customer_behavior_grain_checks AS b

    CROSS JOIN UNNEST([

        STRUCT(
            'duplicate_grain_rows' AS check_name,
            e.export_rows - e.unique_grain_rows AS violations
        ),

        STRUCT('export_row_difference', ABS(e.export_rows - 552)),

        STRUCT('session_count_difference', ABS(e.total_sessions - 360129)),

        STRUCT('view_session_difference', ABS(e.total_views - 77020)),

        STRUCT('purchasing_session_difference', ABS(e.total_purchasing_sessions - 4848)),

        STRUCT('desktop_session_difference', ABS(e.desktop_sessions - 208942)),

        STRUCT('mobile_session_difference', ABS(e.mobile_sessions - 143185)),

        STRUCT('tablet_session_difference', ABS(e.tablet_sessions - 8002)),

        STRUCT('first_observed_session_difference', ABS(e.first_observed_sessions - 270154)),

        STRUCT('returning_session_difference', ABS(e.returning_sessions - 89975)),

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

        STRUCT('session_level_session_difference', ABS(e.total_sessions - s.total_sessions)),

        STRUCT('session_level_view_difference', ABS(e.total_views - s.total_views)),

        STRUCT('session_level_cart_difference', ABS(e.total_carts - s.total_carts)),

        STRUCT('session_level_checkout_difference', ABS(e.total_checkouts - s.total_checkouts)),

        STRUCT('session_level_funnel_purchase_difference', ABS(e.total_purchases - s.total_purchases)),

        STRUCT('session_level_raw_purchase_difference', ABS(e.total_purchasing_sessions - s.total_purchasing_sessions)),

        STRUCT('customer_behavior_unmatched_grain_rows', b.unmatched_grain_rows),

        STRUCT('customer_behavior_session_grain_mismatches', b.session_grain_mismatches),

        STRUCT('customer_behavior_view_grain_mismatches', b.view_grain_mismatches),

        STRUCT('customer_behavior_purchase_grain_mismatches', b.purchase_grain_mismatches)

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


-- Step 8.12: Export the strict conversion funnel dataset
-- Export only this final result as data/conversion_funnel.csv.
-- Calculate filtered conversion and abandonment rates in Power BI
-- by dividing aggregated stage counts.
-- purchases = completed ordered session journeys.
-- purchasing_sessions = sessions containing any purchase event.

SELECT
    date,

    device,

    visitor_segment,

    sessions,

    views,

    carts,

    checkouts,

    purchases,

    purchasing_sessions

FROM
    ecommerce_analytics.v_conversion_funnel_daily

ORDER BY
    date,
    device,
    visitor_segment;

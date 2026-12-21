-- Phase 4: Session Reconstruction

-- Step 4.1: Create analytical dataset

CREATE SCHEMA IF NOT EXISTS ecommerce_analytics
OPTIONS (
    location = 'US'
);


-- Step 4.2: Create reusable clean event view

CREATE OR REPLACE VIEW ecommerce_analytics.v_clean_events AS

WITH extracted_events AS (

    SELECT
        user_pseudo_id,

        (
            SELECT ep.value.int_value
            FROM UNNEST(event_params) AS ep
            WHERE ep.key = 'ga_session_id'
        ) AS ga_session_id,

        (
            SELECT ep.value.int_value
            FROM UNNEST(event_params) AS ep
            WHERE ep.key = 'ga_session_number'
        ) AS ga_session_number,

        SAFE.PARSE_DATE(
            '%Y%m%d', event_date
        ) AS event_day,

        event_timestamp,

        event_name,

        device.category AS device_category,

        traffic_source.source AS recorded_acquisition_source,

        traffic_source.medium AS recorded_acquisition_medium,

        traffic_source.name AS recorded_acquisition_campaign,

        ecommerce.transaction_id AS transaction_id,

        items

    FROM
        `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`

    WHERE
        _TABLE_SUFFIX BETWEEN '20201101' AND '20210131'

)

SELECT
    user_pseudo_id,

    ga_session_id,

    TO_JSON_STRING(
        STRUCT(user_pseudo_id, ga_session_id)
    ) AS session_key,

    ga_session_number,

    event_day,

    event_timestamp,

    event_name,

    device_category,

    recorded_acquisition_source,

    recorded_acquisition_medium,

    recorded_acquisition_campaign,

    transaction_id,

    items

FROM
    extracted_events

WHERE
    LOWER(TRIM(COALESCE(user_pseudo_id, '')))
        NOT IN (
            '',
            '<other>',
            '(data deleted)',
            '(not set)'
        )

    AND ga_session_id > 0

    AND event_day IS NOT NULL

    AND event_timestamp > 0;


-- Step 4.2 validation: Verify clean event view

SELECT
    COUNT(*) AS total_events,

    COUNT(DISTINCT user_pseudo_id)
        AS distinct_user_ids,

    COUNT(DISTINCT session_key)
        AS total_sessions,

    COUNT(DISTINCT event_day)
        AS total_days,

    COUNTIF(event_name = 'purchase')
        AS purchase_events,

    MIN(event_day) AS first_date,

    MAX(event_day) AS last_date

FROM
    ecommerce_analytics.v_clean_events;



-- Step 4.3: Reconstruct shopping sessions

CREATE OR REPLACE VIEW ecommerce_analytics.v_sessions AS

WITH session_aggregation AS (

    SELECT
        session_key,

        user_pseudo_id,

        ga_session_id,

        MIN(ga_session_number) AS ga_session_number,

        MIN(event_day) AS session_date,

        MAX(event_day) AS last_event_date,

        MIN(event_timestamp) AS session_start_timestamp,

        MAX(event_timestamp) AS session_end_timestamp,

        COUNT(*) AS total_events,

        COUNTIF(
            event_name = 'session_start'
        ) AS session_start_events,

        COUNTIF(
            event_name = 'page_view'
        ) AS page_view_events,

        COUNTIF(
            event_name = 'view_item'
        ) AS product_view_events,

        COUNTIF(
            event_name = 'add_to_cart'
        ) AS add_to_cart_events,

        COUNTIF(
            event_name = 'begin_checkout'
        ) AS checkout_events,

        COUNTIF(
            event_name = 'purchase'
        ) AS purchase_events

    FROM
        ecommerce_analytics.v_clean_events

    GROUP BY
        session_key,
        user_pseudo_id,
        ga_session_id

)

SELECT
    *,

    (
        session_end_timestamp - session_start_timestamp
    ) / 1000000.0 AS observed_duration_seconds,

    product_view_events > 0 AS has_product_view,

    purchase_events > 0 AS has_purchase

FROM
    session_aggregation;



-- Step 4.3 validation: Reconcile session-level metrics

SELECT
    COUNT(*) AS total_sessions,

    COUNT(DISTINCT session_key) AS unique_session_keys,

    COUNT(DISTINCT user_pseudo_id) AS distinct_user_ids,

    SUM(total_events) AS total_events,

    SUM(product_view_events) AS product_view_events,

    SUM(add_to_cart_events) AS add_to_cart_events,

    SUM(checkout_events) AS checkout_events,

    SUM(purchase_events) AS purchase_events,

    COUNTIF(has_purchase) AS purchasing_sessions,

    COUNTIF(has_product_view) AS product_view_sessions,

    COUNTIF(
        observed_duration_seconds < 0
    ) AS negative_durations

FROM
    ecommerce_analytics.v_sessions;



-- Step 4.4: Investigate session boundaries and durations

WITH classified_sessions AS (

    SELECT
        *,

        CASE
            WHEN session_date = DATE '2020-11-01'
                AND last_event_date = DATE '2021-01-31'
                THEN 'both_boundaries'

            WHEN session_date = DATE '2020-11-01'
                THEN 'first_day_boundary'

            WHEN last_event_date = DATE '2021-01-31'
                THEN 'last_day_boundary'

            ELSE 'interior_sessions'

        END AS boundary_group

    FROM
        ecommerce_analytics.v_sessions

)

SELECT
    boundary_group,

    COUNT(*) AS total_sessions,

    COUNTIF(
        session_start_events = 0
    ) AS sessions_without_start,

    COUNTIF(
        session_start_events > 1
    ) AS sessions_with_repeated_start,

    COUNTIF(
        last_event_date > session_date
    ) AS cross_date_sessions,

    COUNTIF(
        total_events = 1
    ) AS single_event_sessions,

    COUNTIF(
        observed_duration_seconds = 0
    ) AS zero_duration_sessions,

    ROUND(
        AVG(observed_duration_seconds), 2
    ) AS mean_duration_seconds,

    ROUND(
        APPROX_QUANTILES(
            observed_duration_seconds, 100
        )[OFFSET(50)], 2
    ) AS median_duration_seconds,

    ROUND(
        APPROX_QUANTILES(
            observed_duration_seconds, 100
        )[OFFSET(95)], 2
    ) AS p95_duration_seconds,

    ROUND(
        MAX(observed_duration_seconds) / 3600, 2
    ) AS max_duration_hours,

    COUNTIF(
        observed_duration_seconds > 86400
    ) AS sessions_over_24_hours

FROM
    classified_sessions

GROUP BY
    boundary_group

ORDER BY
    total_sessions DESC;



-- Step 4.4B: Investigate unusually long sessions

WITH long_sessions AS (

    SELECT
        session_key,
        observed_duration_seconds,
        session_start_events

    FROM
        ecommerce_analytics.v_sessions

    WHERE
        observed_duration_seconds > 86400

),

ordered_events AS (

    SELECT
        e.session_key,

        e.event_timestamp,

        LAG(e.event_timestamp) OVER (
            PARTITION BY e.session_key
            ORDER BY e.event_timestamp
        ) AS previous_event_timestamp

    FROM
        ecommerce_analytics.v_clean_events AS e

    INNER JOIN
        long_sessions AS s

    ON
        e.session_key = s.session_key

),

session_gaps AS (

    SELECT
        session_key,

        MAX(
            event_timestamp - previous_event_timestamp
        ) / 1000000.0 AS max_gap_seconds

    FROM
        ordered_events

    GROUP BY
        session_key

)

SELECT
    COUNT(*) AS sessions_over_24_hours,

    ROUND(
        MAX(s.observed_duration_seconds) / 3600, 2
    ) AS longest_session_hours,

    COUNTIF(
        g.max_gap_seconds > 1800
    ) AS sessions_with_gap_over_30_minutes,

    COUNTIF(
        g.max_gap_seconds > 86400
    ) AS sessions_with_gap_over_24_hours,

    ROUND(
        MAX(g.max_gap_seconds) / 3600, 2
    ) AS longest_event_gap_hours,

    COUNTIF(
        s.session_start_events = 0
    ) AS long_sessions_without_start

FROM
    long_sessions AS s

LEFT JOIN
    session_gaps AS g

USING (session_key);


-- Step 4.5: Prepare session-level dimensions

CREATE OR REPLACE VIEW
    ecommerce_analytics.v_session_dimensions AS

WITH prepared_dimensions AS (

    SELECT
        session_key,

        NULLIF(
            LOWER(TRIM(device_category)), ''
        ) AS device_category,

        TRIM(recorded_acquisition_source)
            AS acquisition_source,

        TRIM(recorded_acquisition_medium)
            AS acquisition_medium

    FROM
        ecommerce_analytics.v_clean_events

),

classified_dimensions AS (

    SELECT
        *,

        LOWER(COALESCE(acquisition_source, ''))
            NOT IN (
                '',
                '<other>',
                '(data deleted)',
                '(not set)'
            )

        AND LOWER(COALESCE(acquisition_medium, ''))
            NOT IN (
                '',
                '<other>',
                '(data deleted)',
                '(not set)'
            )

        AS usable_acquisition

    FROM
        prepared_dimensions

),

session_dimensions AS (

    SELECT
        session_key,

        COUNT(DISTINCT device_category)
            AS distinct_device_categories,

        MIN(device_category)
            AS selected_device,

        COUNT(
            DISTINCT IF(
                usable_acquisition,
                TO_JSON_STRING(
                    STRUCT(
                        acquisition_source,
                        acquisition_medium
                    )
                ),
                NULL
            )
        ) AS distinct_usable_acquisition_pairs,

        MIN(
            IF(usable_acquisition, acquisition_source, NULL)
        ) AS selected_source,

        MIN(
            IF(usable_acquisition, acquisition_medium, NULL)
        ) AS selected_medium

    FROM
        classified_dimensions

    GROUP BY
        session_key

)

SELECT
    session_key,

    CASE
        WHEN distinct_device_categories = 1
            AND selected_device IN (
                'desktop', 'mobile', 'tablet'
            )
            THEN selected_device

        WHEN distinct_device_categories > 1
            THEN 'ambiguous'

        ELSE 'unknown'

    END AS device_category,

    CASE
        WHEN distinct_usable_acquisition_pairs = 1
            THEN selected_source

        WHEN distinct_usable_acquisition_pairs > 1
            THEN 'ambiguous'

        ELSE 'unknown_or_masked'

    END AS acquisition_source,

    CASE
        WHEN distinct_usable_acquisition_pairs = 1
            THEN selected_medium

        WHEN distinct_usable_acquisition_pairs > 1
            THEN 'ambiguous'

        ELSE 'unknown_or_masked'

    END AS acquisition_medium,

    CASE
        WHEN distinct_usable_acquisition_pairs = 1
            THEN 'usable'

        WHEN distinct_usable_acquisition_pairs > 1
            THEN 'ambiguous'

        ELSE 'unknown_or_masked'

    END AS acquisition_status

FROM
    session_dimensions;


-- Step 4.5 validation: Verify session dimensions

SELECT
    COUNT(*) AS joined_rows,

    COUNT(DISTINCT s.session_key)
        AS unique_sessions,

    COUNTIF(d.session_key IS NULL)
        AS sessions_without_dimensions,

    COUNTIF(s.has_purchase)
        AS purchasing_sessions,

    COUNTIF(
        d.device_category = 'desktop'
    ) AS desktop_sessions,

    COUNTIF(
        d.device_category = 'mobile'
    ) AS mobile_sessions,

    COUNTIF(
        d.device_category = 'tablet'
    ) AS tablet_sessions,

    COUNTIF(
        d.device_category IN ('unknown', 'ambiguous')
    ) AS unresolved_device_sessions,

    COUNTIF(
        d.acquisition_status = 'usable'
    ) AS usable_acquisition_sessions,

    COUNTIF(
        d.acquisition_status = 'unknown_or_masked'
    ) AS unknown_acquisition_sessions,

    COUNTIF(
        d.acquisition_status = 'ambiguous'
    ) AS ambiguous_acquisition_sessions

FROM
    ecommerce_analytics.v_sessions AS s

LEFT JOIN
    ecommerce_analytics.v_session_dimensions AS d

ON
    s.session_key = d.session_key;



-- Step 4.6A: Investigate visitor history consistency

WITH ordered_sessions AS (

    SELECT
        session_key,

        user_pseudo_id,

        ga_session_id,

        ga_session_number,

        session_start_timestamp,

        ROW_NUMBER() OVER (
            PARTITION BY user_pseudo_id
            ORDER BY session_start_timestamp, ga_session_id
        ) AS observed_session_number,

        LAG(session_start_timestamp) OVER (
            PARTITION BY user_pseudo_id
            ORDER BY session_start_timestamp, ga_session_id
        ) AS previous_session_timestamp,

        LAG(ga_session_number) OVER (
            PARTITION BY user_pseudo_id
            ORDER BY session_start_timestamp, ga_session_id
        ) AS previous_ga_session_number

    FROM
        ecommerce_analytics.v_sessions

)

SELECT
    COUNT(*) AS total_sessions,

    COUNT(DISTINCT user_pseudo_id)
        AS total_visitors,

    COUNTIF(
        observed_session_number = 1
    ) AS first_observed_sessions,

    COUNTIF(
        observed_session_number > 1
    ) AS returning_sessions,

    COUNTIF(
        session_start_timestamp = previous_session_timestamp
    ) AS adjacent_session_timestamp_ties,

    COUNT(
        DISTINCT IF(
            session_start_timestamp = previous_session_timestamp,
            user_pseudo_id,
            NULL
        )
    ) AS visitors_with_timestamp_ties,

    COUNTIF(
        session_start_timestamp > previous_session_timestamp
        AND ga_session_number = previous_ga_session_number
    ) AS repeated_ga_session_numbers,

    COUNTIF(
        session_start_timestamp > previous_session_timestamp
        AND ga_session_number < previous_ga_session_number
    ) AS decreasing_ga_session_numbers,

    COUNTIF(
        observed_session_number = 1
        AND ga_session_number > 1
    ) AS first_observed_with_prior_ga_history,

    COUNTIF(
        observed_session_number > 1
        AND ga_session_number = 1
    ) AS returning_visits_with_ga_number_one

FROM
    ordered_sessions;



-- Step 4.6B: Create visitor history view

CREATE OR REPLACE VIEW
    ecommerce_analytics.v_session_history AS

WITH enriched_sessions AS (

    SELECT
        s.*,

        d.device_category,

        d.acquisition_source,

        d.acquisition_medium,

        d.acquisition_status

    FROM
        ecommerce_analytics.v_sessions AS s

    LEFT JOIN
        ecommerce_analytics.v_session_dimensions AS d

    ON
        s.session_key = d.session_key

),

ordered_sessions AS (

    SELECT
        *,

        ROW_NUMBER() OVER (
            PARTITION BY user_pseudo_id
            ORDER BY session_start_timestamp, ga_session_id
        ) AS observed_session_number,

        LAG(session_start_timestamp) OVER (
            PARTITION BY user_pseudo_id
            ORDER BY session_start_timestamp, ga_session_id
        ) AS previous_session_timestamp

    FROM
        enriched_sessions

)

SELECT
    *,

    CASE
        WHEN observed_session_number = 1
            THEN 'first_observed'

        ELSE 'returning'

    END AS visitor_segment,

    (
        session_start_timestamp - previous_session_timestamp
    ) / 86400000000.0 AS days_since_previous_session,

    observed_duration_seconds > 86400
        AS unusually_long_duration

FROM
    ordered_sessions;



-- Step 4.6B validation: Verify visitor history

SELECT
    COUNT(*) AS total_sessions,

    COUNT(DISTINCT session_key)
        AS unique_sessions,

    COUNT(DISTINCT user_pseudo_id)
        AS distinct_visitors,

    SUM(total_events) AS total_events,

    COUNTIF(has_purchase)
        AS purchasing_sessions,

    COUNTIF(has_product_view)
        AS product_view_sessions,

    COUNTIF(
        visitor_segment = 'first_observed'
    ) AS first_observed_sessions,

    COUNTIF(
        visitor_segment = 'returning'
    ) AS returning_sessions,

    COUNTIF(
        previous_session_timestamp IS NULL
    ) AS sessions_without_previous_visit,

    COUNTIF(
        days_since_previous_session < 0
    ) AS negative_visit_intervals,

    COUNTIF(
        unusually_long_duration
    ) AS unusually_long_sessions,

    COUNTIF(
        device_category IS NULL
        OR acquisition_status IS NULL
    ) AS missing_session_dimensions

FROM
    ecommerce_analytics.v_session_history;



-- Step 4.7: Investigate example shopping journeys

WITH classified_sessions AS (

    SELECT
        session_key,

        session_start_timestamp,

        device_category,

        visitor_segment,

        total_events,

        CASE
            WHEN has_product_view
                AND add_to_cart_events > 0
                AND checkout_events > 0
                AND has_purchase
                THEN 'all_four_events_present'

            WHEN has_product_view
                AND add_to_cart_events > 0
                AND checkout_events > 0
                AND NOT has_purchase
                THEN 'checkout_without_purchase'

            WHEN has_product_view
                AND add_to_cart_events = 0
                AND checkout_events = 0
                AND NOT has_purchase
                THEN 'product_view_only'

            WHEN has_purchase
                AND (
                    NOT has_product_view
                    OR add_to_cart_events = 0
                    OR checkout_events = 0
                )
                THEN 'purchase_missing_prior_stage'

            ELSE NULL

        END AS journey_type

    FROM
        ecommerce_analytics.v_session_history

),

ranked_sessions AS (

    SELECT
        *,

        ROW_NUMBER() OVER (
            PARTITION BY journey_type
            ORDER BY total_events, session_key
        ) AS example_rank

    FROM
        classified_sessions

    WHERE
        journey_type IS NOT NULL

),

selected_sessions AS (

    SELECT
        *

    FROM
        ranked_sessions

    WHERE
        example_rank = 1

)

SELECT
    s.journey_type,

    s.device_category,

    s.visitor_segment,

    ROUND(
        (
            e.event_timestamp - s.session_start_timestamp
        ) / 1000000.0, 6
    ) AS elapsed_seconds,

    STRING_AGG(
        e.event_name,
        ' + '
        ORDER BY e.event_name
    ) AS events_at_timestamp,

    COUNT(*) AS events_at_same_timestamp

FROM
    selected_sessions AS s

INNER JOIN
    ecommerce_analytics.v_clean_events AS e

ON
    s.session_key = e.session_key

WHERE
    e.event_name IN (
        'session_start',
        'view_item',
        'add_to_cart',
        'begin_checkout',
        'purchase'
    )

GROUP BY
    s.journey_type,
    s.device_category,
    s.visitor_segment,
    s.session_start_timestamp,
    e.event_timestamp

ORDER BY
    s.journey_type,
    e.event_timestamp;



-- Step 4.8: Final analytical validation

WITH history_checks AS (

    SELECT
        ABS(COUNT(*) - 360129)
            AS session_count_difference,

        COUNT(*) - COUNT(DISTINCT session_key)
            AS duplicate_session_rows,

        ABS(COALESCE(SUM(total_events), 0) - 4295584)
            AS event_count_difference,

        ABS(COUNTIF(has_purchase) - 4848)
            AS purchasing_session_difference,

        ABS(COUNTIF(has_product_view) - 77020)
            AS product_view_session_difference,

        ABS(
            COUNTIF(visitor_segment = 'first_observed')
            - 270154
        ) AS first_observed_session_difference,

        ABS(
            COUNTIF(visitor_segment = 'returning')
            - 89975
        ) AS returning_session_difference,

        COUNTIF(
            device_category IS NULL
            OR acquisition_source IS NULL
            OR acquisition_medium IS NULL
            OR acquisition_status IS NULL
        ) AS missing_session_dimensions,

        COUNTIF(
            observed_duration_seconds < 0
            OR days_since_previous_session < 0
        ) AS negative_time_intervals,

        COUNTIF(
            (observed_session_number = 1
                AND previous_session_timestamp IS NOT NULL)

            OR

            (observed_session_number > 1
                AND previous_session_timestamp IS NULL)
        ) AS invalid_previous_session_links

    FROM
        ecommerce_analytics.v_session_history

),

visitor_profiles AS (

    SELECT
        user_pseudo_id,

        COUNT(*) AS total_sessions,

        COUNT(DISTINCT observed_session_number)
            AS distinct_session_numbers,

        MIN(observed_session_number)
            AS first_session_number,

        MAX(observed_session_number)
            AS last_session_number,

        COUNTIF(visitor_segment = 'first_observed')
            AS first_observed_sessions

    FROM
        ecommerce_analytics.v_session_history

    GROUP BY
        user_pseudo_id

),

visitor_checks AS (

    SELECT
        COUNTIF(
            first_session_number != 1
            OR last_session_number != total_sessions
            OR distinct_session_numbers != total_sessions
            OR first_observed_sessions != 1
        ) AS invalid_visitor_sequences

    FROM
        visitor_profiles

),

reconciliation_checks AS (

    SELECT
        COUNTIF(
            s.session_key IS NULL
            OR h.session_key IS NULL

            OR s.total_events
                IS DISTINCT FROM h.total_events

            OR s.product_view_events
                IS DISTINCT FROM h.product_view_events

            OR s.add_to_cart_events
                IS DISTINCT FROM h.add_to_cart_events

            OR s.checkout_events
                IS DISTINCT FROM h.checkout_events

            OR s.purchase_events
                IS DISTINCT FROM h.purchase_events
        ) AS session_level_metric_mismatches

    FROM
        ecommerce_analytics.v_sessions AS s

    FULL OUTER JOIN
        ecommerce_analytics.v_session_history AS h

    ON
        s.session_key = h.session_key

),

validation_results AS (

    SELECT
        check_name,
        violations

    FROM (

        SELECT
            *

        FROM
            history_checks

        CROSS JOIN
            visitor_checks

        CROSS JOIN
            reconciliation_checks
    )

    UNPIVOT (

        violations FOR check_name IN (
            session_count_difference,
            duplicate_session_rows,
            event_count_difference,
            purchasing_session_difference,
            product_view_session_difference,
            first_observed_session_difference,
            returning_session_difference,
            missing_session_dimensions,
            negative_time_intervals,
            invalid_previous_session_links,
            invalid_visitor_sequences,
            session_level_metric_mismatches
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
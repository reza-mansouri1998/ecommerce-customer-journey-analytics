-- Query 1: Assess user identifiers, event dates and timestamps

SELECT
    CASE
        WHEN event_name IN (
            'view_item',
            'add_to_cart',
            'begin_checkout',
            'purchase'
        ) THEN event_name
        ELSE 'other_events'
    END AS event_group,

    COUNT(*) AS total_events,

    COUNTIF(
        user_pseudo_id IS NULL
        OR TRIM(user_pseudo_id) = ''
    ) AS missing_user_ids,

    COUNTIF(
        LOWER(TRIM(user_pseudo_id))
        IN ('<other>', '(data deleted)', '(not set)')
    ) AS placeholder_user_ids,

    COUNTIF(
        event_timestamp IS NULL
        OR event_timestamp <= 0
    ) AS missing_or_nonpositive_timestamps,

    COUNTIF(
        SAFE.PARSE_DATE('%Y%m%d', event_date) IS NULL
    ) AS missing_or_invalid_dates

FROM
    `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`

WHERE
    _TABLE_SUFFIX BETWEEN '20201101' AND '20210131'

GROUP BY
    event_group

ORDER BY
    total_events DESC;


-- Query 2: Assess session identifier and session number quality

WITH parameter_checks AS (

    SELECT
        (
            SELECT AS STRUCT
                COUNTIF(
                    ep.key = 'ga_session_id'
                ) AS session_id_count,

                COUNTIF(
                    ep.key = 'ga_session_id'
                    AND ep.value.int_value > 0
                ) AS valid_session_id_count,

                COUNTIF(
                    ep.key = 'ga_session_number'
                ) AS session_number_count,

                COUNTIF(
                    ep.key = 'ga_session_number'
                    AND ep.value.int_value > 0
                ) AS valid_session_number_count

            FROM UNNEST(event_params) AS ep
        ) AS checks

    FROM
        `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`

    WHERE
        _TABLE_SUFFIX BETWEEN '20201101' AND '20210131'
)

SELECT
    'ga_session_id' AS parameter_name,
    COUNT(*) AS total_events,

    COUNTIF(
        checks.session_id_count = 0
    ) AS missing_parameter,

    COUNTIF(
        checks.session_id_count > 1
    ) AS repeated_parameter,

    COUNTIF(
        checks.session_id_count = 1
        AND checks.valid_session_id_count = 0
    ) AS invalid_single_value,

    COUNTIF(
        checks.session_id_count = 1
        AND checks.valid_session_id_count = 1
    ) AS valid_single_value

FROM parameter_checks

UNION ALL

SELECT
    'ga_session_number' AS parameter_name,
    COUNT(*) AS total_events,

    COUNTIF(
        checks.session_number_count = 0
    ) AS missing_parameter,

    COUNTIF(
        checks.session_number_count > 1
    ) AS repeated_parameter,

    COUNTIF(
        checks.session_number_count = 1
        AND checks.valid_session_number_count = 0
    ) AS invalid_single_value,

    COUNTIF(
        checks.session_number_count = 1
        AND checks.valid_session_number_count = 1
    ) AS valid_single_value

FROM parameter_checks;


-- Query 3A: Investigate repeated events and timestamp ties

WITH extracted_events AS (

    SELECT
        user_pseudo_id,

        (
            SELECT ep.value.int_value
            FROM UNNEST(event_params) AS ep
            WHERE ep.key = 'ga_session_id'
        ) AS ga_session_id,

        event_name,
        event_timestamp

    FROM
        `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`

    WHERE
        _TABLE_SUFFIX BETWEEN '20201101' AND '20210131'
),

timestamp_groups AS (

    SELECT
        user_pseudo_id,
        ga_session_id,
        event_timestamp,

        COUNT(*) AS events_at_timestamp,

        COUNT(event_name)
            - COUNT(DISTINCT event_name)
            AS repeated_named_events,

        COUNT(DISTINCT
            CASE
                WHEN event_name IN (
                    'view_item',
                    'add_to_cart',
                    'begin_checkout',
                    'purchase'
                ) THEN event_name
            END
        ) AS distinct_funnel_stages

    FROM extracted_events

    GROUP BY
        user_pseudo_id,
        ga_session_id,
        event_timestamp
)

SELECT
    SUM(events_at_timestamp) AS total_events,

    COUNT(*) AS timestamp_groups,

    COUNTIF(
        events_at_timestamp > 1
    ) AS groups_with_timestamp_ties,

    SUM(
        repeated_named_events
    ) AS repeated_same_name_events,

    COUNTIF(
        distinct_funnel_stages > 1
    ) AS groups_with_funnel_stage_ties

FROM timestamp_groups;


-- Query 3B: Identify funnel stages sharing identical timestamps

WITH funnel_events AS (

    SELECT
        user_pseudo_id,

        (
            SELECT ep.value.int_value
            FROM UNNEST(event_params) AS ep
            WHERE ep.key = 'ga_session_id'
        ) AS ga_session_id,

        event_timestamp,
        event_name

    FROM
        `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`

    WHERE
        _TABLE_SUFFIX BETWEEN '20201101' AND '20210131'
        AND event_name IN (
            'view_item',
            'add_to_cart',
            'begin_checkout',
            'purchase'
        )
),

stage_groups AS (

    SELECT
        user_pseudo_id,
        ga_session_id,
        event_timestamp,

        COUNTIF(event_name = 'view_item') > 0 AS has_view,
        COUNTIF(event_name = 'add_to_cart') > 0 AS has_cart,
        COUNTIF(event_name = 'begin_checkout') > 0 AS has_checkout,
        COUNTIF(event_name = 'purchase') > 0 AS has_purchase,

        COUNT(DISTINCT event_name) AS stage_count

    FROM funnel_events

    GROUP BY
        user_pseudo_id,
        ga_session_id,
        event_timestamp
)

SELECT
    COUNTIF(stage_count > 1)
        AS groups_with_stage_ties,

    COUNTIF(has_view AND has_cart)
        AS view_cart_ties,

    COUNTIF(has_cart AND has_checkout)
        AS cart_checkout_ties,

    COUNTIF(has_checkout AND has_purchase)
        AS checkout_purchase_ties

FROM stage_groups;


-- Query 4: Investigate session and visitor consistency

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

        event_name,
        event_date,
        device.category AS device_category

    FROM
        `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`

    WHERE
        _TABLE_SUFFIX BETWEEN '20201101' AND '20210131'
),

session_checks AS (

    SELECT
        user_pseudo_id,
        ga_session_id,

        COUNT(*) AS event_count,

        COUNT(DISTINCT device_category)
            AS distinct_devices,

        COUNT(DISTINCT ga_session_number)
            AS distinct_session_numbers,

        COUNT(DISTINCT event_date)
            AS distinct_dates,

        COUNTIF(event_name = 'session_start')
            AS session_start_events

    FROM extracted_events

    GROUP BY
        user_pseudo_id,
        ga_session_id
)

SELECT
    SUM(event_count) AS total_events,

    COUNT(*) AS total_sessions,

    COUNT(DISTINCT user_pseudo_id)
        AS distinct_user_ids,

    COUNT(DISTINCT ga_session_id)
        AS distinct_session_ids,

    COUNTIF(distinct_devices > 1)
        AS sessions_with_multiple_devices,

    COUNTIF(distinct_session_numbers > 1)
        AS sessions_with_multiple_session_numbers,

    COUNTIF(distinct_dates > 1)
        AS sessions_spanning_multiple_dates,

    COUNTIF(session_start_events = 0)
        AS sessions_without_start_event,

    COUNTIF(session_start_events > 1)
        AS sessions_with_repeated_start_events

FROM session_checks;


-- Query 5A: Investigate original acquisition consistency

WITH extracted_events AS (

    SELECT
        user_pseudo_id,

        (
            SELECT ep.value.int_value
            FROM UNNEST(event_params) AS ep
            WHERE ep.key = 'ga_session_id'
        ) AS ga_session_id,

        traffic_source.source AS acquisition_source,
        traffic_source.medium AS acquisition_medium

    FROM
        `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`

    WHERE
        _TABLE_SUFFIX BETWEEN '20201101' AND '20210131'
),

acquisition_checks AS (

    SELECT
        user_pseudo_id,
        ga_session_id,

        TO_JSON_STRING(
            STRUCT(
                acquisition_source,
                acquisition_medium
            )
        ) AS acquisition_pair,

        (
            acquisition_source IS NULL
            OR acquisition_medium IS NULL
            OR TRIM(acquisition_source) = ''
            OR TRIM(acquisition_medium) = ''
            OR LOWER(TRIM(acquisition_source))
                IN ('<other>', '(data deleted)', '(not set)')
            OR LOWER(TRIM(acquisition_medium))
                IN ('<other>', '(data deleted)', '(not set)')
        ) AS has_unusable_acquisition

    FROM extracted_events
),

session_profiles AS (

    SELECT
        user_pseudo_id,
        ga_session_id,

        COUNT(*) AS event_count,

        COUNT(DISTINCT acquisition_pair)
            AS distinct_acquisition_pairs,

        COUNTIF(has_unusable_acquisition)
            AS unusable_acquisition_events

    FROM acquisition_checks

    GROUP BY
        user_pseudo_id,
        ga_session_id
),

user_profiles AS (

    SELECT
        user_pseudo_id,

        COUNT(DISTINCT acquisition_pair)
            AS distinct_acquisition_pairs

    FROM acquisition_checks

    GROUP BY
        user_pseudo_id
)

SELECT
    COUNT(*) AS total_sessions,

    COUNTIF(
        distinct_acquisition_pairs > 1
    ) AS sessions_with_multiple_acquisition_pairs,

    COUNTIF(
        unusable_acquisition_events = event_count
    ) AS sessions_without_usable_acquisition,

    COUNTIF(
        unusable_acquisition_events > 0
        AND unusable_acquisition_events < event_count
    ) AS sessions_with_mixed_acquisition_quality,

    (
        SELECT COUNT(*)
        FROM user_profiles
    ) AS total_user_ids,

    (
        SELECT COUNTIF(distinct_acquisition_pairs > 1)
        FROM user_profiles
    ) AS users_with_multiple_acquisition_pairs

FROM session_profiles;


-- Query 5B: Assess event-level acquisition parameter reliability

WITH extracted_events AS (

    SELECT
        user_pseudo_id,

        (
            SELECT ep.value.int_value
            FROM UNNEST(event_params) AS ep
            WHERE ep.key = 'ga_session_id'
        ) AS ga_session_id,

        event_name,

        (
            SELECT AS STRUCT
                COUNTIF(ep.key = 'source')
                    AS source_count,

                COUNTIF(ep.key = 'medium')
                    AS medium_count,

                MAX(
                    CASE
                        WHEN ep.key = 'source'
                        THEN ep.value.string_value
                    END
                ) AS source_value,

                MAX(
                    CASE
                        WHEN ep.key = 'medium'
                        THEN ep.value.string_value
                    END
                ) AS medium_value

            FROM UNNEST(event_params) AS ep
        ) AS acquisition_params

    FROM
        `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`

    WHERE
        _TABLE_SUFFIX BETWEEN '20201101' AND '20210131'
),

checked_events AS (

    SELECT
        user_pseudo_id,
        ga_session_id,
        event_name,

        CASE
            WHEN acquisition_params.source_count = 1
                AND acquisition_params.medium_count = 1
                AND TRIM(acquisition_params.source_value) != ''
                AND TRIM(acquisition_params.medium_value) != ''
                AND LOWER(TRIM(acquisition_params.source_value))
                    NOT IN ('<other>', '(data deleted)', '(not set)')
                AND LOWER(TRIM(acquisition_params.medium_value))
                    NOT IN ('<other>', '(data deleted)', '(not set)')

            THEN TO_JSON_STRING(
                STRUCT(
                    acquisition_params.source_value,
                    acquisition_params.medium_value
                )
            )
        END AS usable_acquisition_pair

    FROM extracted_events
),

session_profiles AS (

    SELECT
        user_pseudo_id,
        ga_session_id,

        COUNT(DISTINCT usable_acquisition_pair)
            AS distinct_usable_pairs,

        COUNTIF(
            event_name = 'session_start'
            AND usable_acquisition_pair IS NOT NULL
        ) AS start_events_with_acquisition

    FROM checked_events

    GROUP BY
        user_pseudo_id,
        ga_session_id
)

SELECT
    COUNT(*) AS total_sessions,

    COUNTIF(distinct_usable_pairs = 0)
        AS sessions_without_usable_pair,

    COUNTIF(distinct_usable_pairs = 1)
        AS sessions_with_one_usable_pair,

    COUNTIF(distinct_usable_pairs > 1)
        AS sessions_with_multiple_usable_pairs,

    COUNTIF(start_events_with_acquisition > 0)
        AS sessions_with_acquisition_on_start

FROM session_profiles;


-- Query 6: Assess product identifier and item information quality

SELECT
    e.event_name,

    COUNT(*) AS total_item_entries,

    COUNTIF(
        item.item_id IS NULL
        OR TRIM(item.item_id) = ''
    ) AS missing_item_ids,

    COUNTIF(
        LOWER(TRIM(item.item_id))
        IN ('<other>', '(data deleted)', '(not set)')
    ) AS placeholder_item_ids,

    COUNTIF(
        item.item_name IS NULL
        OR TRIM(item.item_name) = ''
        OR LOWER(TRIM(item.item_name))
            IN ('<other>', '(data deleted)', '(not set)')
    ) AS unusable_item_names,

    COUNTIF(
        item.item_category IS NULL
        OR TRIM(item.item_category) = ''
        OR LOWER(TRIM(item.item_category))
            IN ('<other>', '(data deleted)', '(not set)')
    ) AS unusable_item_categories,

    COUNTIF(
        item.quantity IS NULL
        OR item.quantity <= 0
    ) AS missing_or_nonpositive_quantities,

    COUNT(DISTINCT
        CASE
            WHEN TRIM(item.item_id) != ''
            AND LOWER(TRIM(item.item_id))
                NOT IN ('<other>', '(data deleted)', '(not set)')
            THEN item.item_id
        END
    ) AS distinct_usable_item_ids

FROM
    `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*` AS e

CROSS JOIN
    UNNEST(e.items) AS item

WHERE
    _TABLE_SUFFIX BETWEEN '20201101' AND '20210131'
    AND e.event_name IN (
        'view_item',
        'add_to_cart',
        'begin_checkout',
        'purchase'
    )

GROUP BY
    e.event_name

ORDER BY
    total_item_entries DESC;


-- Query 7A: Investigate product identity and event coverage

WITH product_events AS (

    SELECT
        e.event_name,
        item.item_id AS product_id,
        item.item_name AS product_name,
        item.item_category AS product_category

    FROM
        `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*` AS e

    CROSS JOIN
        UNNEST(e.items) AS item

    WHERE
        _TABLE_SUFFIX BETWEEN '20201101' AND '20210131'
        AND e.event_name IN (
            'view_item',
            'add_to_cart',
            'begin_checkout',
            'purchase'
        )
        AND TRIM(item.item_id) != ''
        AND LOWER(TRIM(item.item_id))
            NOT IN ('<other>', '(data deleted)', '(not set)')
),

product_profiles AS (

    SELECT
        product_id,

        COUNT(DISTINCT product_name)
            AS distinct_names,

        COUNT(DISTINCT product_category)
            AS distinct_categories,

        COUNTIF(event_name = 'view_item') > 0
            AS has_view,

        COUNTIF(event_name = 'add_to_cart') > 0
            AS has_cart,

        COUNTIF(event_name = 'begin_checkout') > 0
            AS has_checkout,

        COUNTIF(event_name = 'purchase') > 0
            AS has_purchase

    FROM product_events

    GROUP BY
        product_id
)

SELECT
    COUNT(*) AS total_distinct_products,

    COUNTIF(has_view)
        AS viewed_products,

    COUNTIF(has_cart)
        AS carted_products,

    COUNTIF(has_checkout)
        AS checkout_products,

    COUNTIF(has_purchase)
        AS purchased_products,

    COUNTIF(has_purchase AND NOT has_view)
        AS purchased_without_observed_view,

    COUNTIF(has_cart AND NOT has_view)
        AS carted_without_observed_view,

    COUNTIF(distinct_names > 1)
        AS products_with_multiple_names,

    COUNTIF(distinct_categories > 1)
        AS products_with_multiple_categories

FROM product_profiles;


-- Query 7B: Investigate product names across views and purchases

WITH product_events AS (

    SELECT
        e.event_name,
        item.item_id AS product_id,
        LOWER(TRIM(item.item_name)) AS normalized_product_name

    FROM
        `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*` AS e

    CROSS JOIN
        UNNEST(e.items) AS item

    WHERE
        _TABLE_SUFFIX BETWEEN '20201101' AND '20210131'
        AND e.event_name IN ('view_item', 'purchase')

        AND TRIM(item.item_id) != ''
        AND LOWER(TRIM(item.item_id))
            NOT IN ('<other>', '(data deleted)', '(not set)')

        AND TRIM(item.item_name) != ''
        AND LOWER(TRIM(item.item_name))
            NOT IN ('<other>', '(data deleted)', '(not set)')
),

product_name_profiles AS (

    SELECT
        normalized_product_name,

        COUNT(DISTINCT product_id)
            AS distinct_product_ids,

        COUNT(DISTINCT
            CASE
                WHEN event_name = 'view_item'
                THEN product_id
            END
        ) AS view_product_ids,

        COUNT(DISTINCT
            CASE
                WHEN event_name = 'purchase'
                THEN product_id
            END
        ) AS purchase_product_ids

    FROM product_events

    GROUP BY
        normalized_product_name
)

SELECT
    COUNT(*) AS distinct_product_names,

    COUNTIF(
        view_product_ids > 0
    ) AS viewed_product_names,

    COUNTIF(
        purchase_product_ids > 0
    ) AS purchased_product_names,

    COUNTIF(
        view_product_ids > 0
        AND purchase_product_ids > 0
    ) AS names_in_both_stages,

    COUNTIF(
        distinct_product_ids > 1
    ) AS names_with_multiple_ids,

    COUNTIF(
        view_product_ids = 1
        AND purchase_product_ids = 1
        AND distinct_product_ids = 2
    ) AS names_with_one_different_id_per_stage

FROM product_name_profiles;


-- Query 7C: Inspect examples of product identifier mismatches

WITH product_events AS (

    SELECT
        e.event_name,
        item.item_id AS product_id,
        LOWER(TRIM(item.item_name)) AS normalized_product_name

    FROM
        `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*` AS e

    CROSS JOIN
        UNNEST(e.items) AS item

    WHERE
        _TABLE_SUFFIX BETWEEN '20201101' AND '20210131'
        AND e.event_name IN ('view_item', 'purchase')

        AND TRIM(item.item_id) != ''
        AND LOWER(TRIM(item.item_id))
            NOT IN ('<other>', '(data deleted)', '(not set)')

        AND TRIM(item.item_name) != ''
        AND LOWER(TRIM(item.item_name))
            NOT IN ('<other>', '(data deleted)', '(not set)')
)

SELECT
    normalized_product_name,

    MIN(
        CASE
            WHEN event_name = 'view_item'
            THEN product_id
        END
    ) AS view_product_id,

    MIN(
        CASE
            WHEN event_name = 'purchase'
            THEN product_id
        END
    ) AS purchase_product_id

FROM product_events

GROUP BY
    normalized_product_name

HAVING
    COUNT(DISTINCT
        CASE
            WHEN event_name = 'view_item'
            THEN product_id
        END
    ) = 1

    AND COUNT(DISTINCT
        CASE
            WHEN event_name = 'purchase'
            THEN product_id
        END
    ) = 1

    AND COUNT(DISTINCT product_id) = 2

ORDER BY
    normalized_product_name

LIMIT 15;


-- Query 8: Transaction identifier reliability

WITH purchase_events AS (

    SELECT
        user_pseudo_id,

        (
            SELECT ep.value.int_value
            FROM UNNEST(event_params) AS ep
            WHERE ep.key = 'ga_session_id'
        ) AS ga_session_id,

        ecommerce.transaction_id AS transaction_id

    FROM
        `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`

    WHERE
        _TABLE_SUFFIX BETWEEN '20201101' AND '20210131'
        AND event_name = 'purchase'

),

classified_purchases AS (

    SELECT
        *,

        CASE
            WHEN transaction_id IS NULL
                OR TRIM(transaction_id) = ''
                THEN 'missing'

            WHEN LOWER(TRIM(transaction_id)) IN (
                '<other>',
                '(data deleted)',
                '(not set)'
            )
                THEN 'placeholder'

            ELSE 'usable'
        END AS transaction_id_status

    FROM
        purchase_events

),

transaction_profiles AS (

    SELECT
        transaction_id,

        COUNT(*) AS purchase_event_count,

        COUNT(DISTINCT user_pseudo_id)
            AS distinct_users,

        COUNT(
            DISTINCT TO_JSON_STRING(
                STRUCT(user_pseudo_id, ga_session_id)
            )
        ) AS distinct_sessions

    FROM
        classified_purchases

    WHERE
        transaction_id_status = 'usable'

    GROUP BY
        transaction_id

)

SELECT
    (
        SELECT COUNT(*)
        FROM classified_purchases
    ) AS total_purchase_events,

    (
        SELECT COUNTIF(transaction_id_status = 'missing')
        FROM classified_purchases
    ) AS missing_transaction_ids,

    (
        SELECT COUNTIF(transaction_id_status = 'placeholder')
        FROM classified_purchases
    ) AS placeholder_transaction_ids,

    (
        SELECT COUNTIF(transaction_id_status = 'usable')
        FROM classified_purchases
    ) AS usable_purchase_events,

    COUNT(*) AS distinct_usable_transaction_ids,

    COUNTIF(purchase_event_count > 1)
        AS repeated_transaction_ids,

    SUM(purchase_event_count - 1)
        AS excess_purchase_events,

    COUNTIF(distinct_sessions > 1)
        AS transaction_ids_across_multiple_sessions,

    COUNTIF(distinct_users > 1)
        AS transaction_ids_across_multiple_users

FROM
    transaction_profiles;


-- Query 9: Final data retention and exclusion assessment

WITH extracted_events AS (

    SELECT
        user_pseudo_id,

        (
            SELECT ep.value.int_value
            FROM UNNEST(event_params) AS ep
            WHERE ep.key = 'ga_session_id'
        ) AS ga_session_id,

        SAFE.PARSE_DATE('%Y%m%d', event_date) AS event_day,
        event_timestamp,
        event_name,
        ecommerce.transaction_id AS transaction_id,
        items

    FROM
        `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`

    WHERE
        _TABLE_SUFFIX BETWEEN '20201101' AND '20210131'

),

quality_flags AS (

    SELECT
        *,

        LOWER(TRIM(COALESCE(user_pseudo_id, '')))
            NOT IN ('', '<other>', '(data deleted)', '(not set)')
            AND COALESCE(ga_session_id, 0) > 0
            AS valid_session_key,

        event_day IS NOT NULL
            AND COALESCE(event_timestamp, 0) > 0
            AS valid_event_time,

        LOWER(TRIM(COALESCE(transaction_id, '')))
            NOT IN ('', '<other>', '(data deleted)', '(not set)')
            AS usable_transaction_id

    FROM
        extracted_events

),

audited_events AS (

    SELECT
        *,
        valid_session_key AND valid_event_time AS is_eligible

    FROM
        quality_flags

),

event_summary AS (

    SELECT
        COUNT(*) AS total_events,

        COUNTIF(is_eligible) AS retained_events,

        COUNTIF(NOT is_eligible) AS excluded_events,

        COUNTIF(
            is_eligible AND event_name = 'purchase'
        ) AS retained_purchase_events

    FROM
        audited_events

),

session_profiles AS (

    SELECT
        user_pseudo_id,
        ga_session_id,

        COUNTIF(is_eligible) AS eligible_events,

        COUNTIF(
            is_eligible AND event_name = 'purchase'
        ) AS purchase_events,

        COUNTIF(
            is_eligible
            AND event_name = 'purchase'
            AND usable_transaction_id
        ) AS usable_purchase_events

    FROM
        audited_events

    WHERE
        valid_session_key

    GROUP BY
        user_pseudo_id,
        ga_session_id

),

session_summary AS (

    SELECT
        COUNT(*) AS identifiable_sessions,

        COUNTIF(eligible_events > 0) AS retained_sessions,

        COUNTIF(eligible_events = 0) AS excluded_sessions,

        COUNTIF(purchase_events > 0) AS purchasing_sessions,

        COUNTIF(
            usable_purchase_events > 0
        ) AS purchasing_sessions_with_usable_id,

        COUNTIF(
            purchase_events > 0
            AND usable_purchase_events = 0
        ) AS purchasing_sessions_without_usable_id

    FROM
        session_profiles

),

product_summary AS (

    SELECT
        COUNT(*) AS total_item_entries,

        COUNTIF(
            LOWER(TRIM(COALESCE(item.item_id, '')))
                IN ('', '<other>', '(data deleted)', '(not set)')
        ) AS excluded_item_entries,

        COUNTIF(
            LOWER(TRIM(COALESCE(item.item_id, '')))
                NOT IN ('', '<other>', '(data deleted)', '(not set)')
        ) AS retained_item_entries

    FROM
        audited_events AS e

    CROSS JOIN
        UNNEST(e.items) AS item

    WHERE
        e.is_eligible
        AND e.event_name IN (
            'view_item',
            'add_to_cart',
            'begin_checkout',
            'purchase'
        )

)

SELECT
    metric,
    metric_value

FROM (
    SELECT
        *
    FROM event_summary
    CROSS JOIN session_summary
    CROSS JOIN product_summary
)

UNPIVOT (
    metric_value FOR metric IN (
        total_events,
        retained_events,
        excluded_events,
        retained_purchase_events,
        identifiable_sessions,
        retained_sessions,
        excluded_sessions,
        purchasing_sessions,
        purchasing_sessions_with_usable_id,
        purchasing_sessions_without_usable_id,
        total_item_entries,
        excluded_item_entries,
        retained_item_entries
    )
);
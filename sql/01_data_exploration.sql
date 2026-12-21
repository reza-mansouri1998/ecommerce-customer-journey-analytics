-- Query 1: Dataset overview and date coverage

SELECT
    COUNT(*) AS total_events,
    COUNT(DISTINCT user_pseudo_id) AS distinct_user_ids,
    COUNT(DISTINCT event_date) AS total_days,
    MIN(event_date) AS first_date,
    MAX(event_date) AS last_date
FROM
    `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
WHERE
    _TABLE_SUFFIX BETWEEN '20201101' AND '20210131';


-- Query 2: Event type distribution

SELECT
    event_name,
    COUNT(*) AS event_count
FROM
    `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
WHERE
    _TABLE_SUFFIX BETWEEN '20201101' AND '20210131'
GROUP BY
    event_name
ORDER BY
    event_count DESC;


-- Query 3: Device category distribution

SELECT
    device.category AS device_category,
    COUNT(*) AS total_events,
    COUNTIF(event_name = 'view_item') AS product_view_events
FROM
    `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
WHERE
    _TABLE_SUFFIX BETWEEN '20201101' AND '20210131'
GROUP BY
    device.category
ORDER BY
    total_events DESC;


-- Query 4: Inspect the session identifier on a sample day

SELECT
    ep.key AS parameter_name,
    COUNT(*) AS parameter_occurrences,
    COUNT(ep.value.int_value) AS integer_value_count
FROM
    `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_20201101` AS e
CROSS JOIN
    UNNEST(e.event_params) AS ep
WHERE
    ep.key = 'ga_session_id'
GROUP BY
    ep.key;


-- Query 5: Verify the required source columns and data types

SELECT
    column_name,
    data_type,
    is_nullable
FROM
    `bigquery-public-data.ga4_obfuscated_sample_ecommerce.INFORMATION_SCHEMA.COLUMNS`
WHERE
    table_name = 'events_20201101'
    AND column_name IN (
        'event_date',
        'event_timestamp',
        'event_name',
        'user_pseudo_id',
        'event_params',
        'device'
    )
ORDER BY
    ordinal_position;


-- Query 6: Verify acquisition, product and transaction fields

SELECT
    column_name,
    field_path,
    data_type
FROM
    `bigquery-public-data.ga4_obfuscated_sample_ecommerce.INFORMATION_SCHEMA.COLUMN_FIELD_PATHS`
WHERE
    table_name = 'events_20201101'
    AND field_path IN (
        'traffic_source.source',
        'traffic_source.medium',
        'traffic_source.name',
        'items.item_id',
        'items.item_name',
        'items.item_category',
        'items.quantity',
        'ecommerce.transaction_id'
    )
ORDER BY
    field_path;


-- Query 7: Explore original acquisition sources and mediums

SELECT
    traffic_source.source AS acquisition_source,
    traffic_source.medium AS acquisition_medium,
    COUNT(*) AS total_events,
    COUNT(DISTINCT user_pseudo_id) AS distinct_user_ids
FROM
    `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
WHERE
    _TABLE_SUFFIX BETWEEN '20201101' AND '20210131'
GROUP BY
    traffic_source.source,
    traffic_source.medium
ORDER BY
    total_events DESC
LIMIT 20;

-- Query 8: Explore product information coverage

SELECT
    event_name,
    COUNT(*) AS total_events,
    COUNTIF(
        ARRAY_LENGTH(items) > 0
    ) AS events_with_items,
    SUM(
        COALESCE(ARRAY_LENGTH(items), 0)
    ) AS total_item_entries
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
GROUP BY
    event_name
ORDER BY
    total_events DESC;


-- Query 9: Explore transaction identifiers in purchase events

SELECT
    COUNT(*) AS total_purchase_events,

    COUNTIF(
        ecommerce.transaction_id IS NULL
        OR TRIM(ecommerce.transaction_id) = ''
    ) AS missing_transaction_ids,

    COUNTIF(
        LOWER(TRIM(ecommerce.transaction_id))
        IN ('<other>', '(data deleted)', '(not set)')
    ) AS placeholder_transaction_ids,

    COUNT(DISTINCT ecommerce.transaction_id)
        AS distinct_transaction_ids

FROM
    `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`

WHERE
    _TABLE_SUFFIX BETWEEN '20201101' AND '20210131'
    AND event_name = 'purchase';


-- Query 10: Explore session history and acquisition parameters

SELECT
    ep.key AS parameter_name,
    COUNT(*) AS parameter_occurrences,
    COUNT(ep.value.int_value) AS integer_values,
    COUNT(ep.value.string_value) AS string_values
FROM
    `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*` AS e
CROSS JOIN
    UNNEST(e.event_params) AS ep
WHERE
    _TABLE_SUFFIX BETWEEN '20201101' AND '20210131'
    AND ep.key IN (
        'ga_session_id',
        'ga_session_number',
        'source',
        'medium',
        'campaign'
    )
GROUP BY
    ep.key
ORDER BY
    parameter_occurrences DESC;
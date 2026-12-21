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
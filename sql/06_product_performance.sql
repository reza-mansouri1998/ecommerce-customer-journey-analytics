-- Phase 7: Product Performance Analysis
-- File: 06_product_performance.sql
--
-- Dependencies:
-- ecommerce_analytics.v_clean_events
-- ecommerce_analytics.v_sessions
-- ecommerce_analytics.v_customer_behavior_daily
--
-- Observation period: 2020-11-01 to 2021-01-31
-- Product identity: event_name + observed item_id.
-- Raw identifiers are not reliably consistent between funnel stages.
-- Do not infer same-product conversion from names or unmatched IDs.
-- Product metrics describe observed events, not verified orders or sales.


-- Step 7.1: Investigate item coverage across the four funnel stages
-- LEFT JOIN retains events with empty item arrays.
-- Item entries, events and sessions have different granularities.

WITH extracted_items AS (

    SELECT
        e.event_name,

        TO_JSON_STRING(STRUCT(
            e.session_key,
            e.event_timestamp
        )) AS event_key,

        item_offset,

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
        END AS product_id

    FROM
        ecommerce_analytics.v_clean_events AS e

    LEFT JOIN
        UNNEST(e.items) AS i WITH OFFSET AS item_offset
        ON TRUE

    WHERE
        e.event_name IN (
            'view_item',
            'add_to_cart',
            'begin_checkout',
            'purchase'
        )

)

SELECT
    event_name,

    COUNT(DISTINCT event_key) AS total_events,

    COUNT(DISTINCT IF(
        item_offset IS NOT NULL,
        event_key,
        NULL
    )) AS events_with_items,

    COUNT(DISTINCT IF(
        product_id IS NOT NULL,
        event_key,
        NULL
    )) AS events_with_usable_product_ids,

    COUNTIF(item_offset IS NOT NULL) AS total_item_entries,

    COUNTIF(
        item_offset IS NOT NULL
        AND product_id IS NULL
    ) AS excluded_item_entries,

    COUNTIF(product_id IS NOT NULL) AS retained_item_entries,

    COUNT(DISTINCT product_id) AS distinct_usable_product_ids

FROM
    extracted_items

GROUP BY
    event_name

ORDER BY
    CASE event_name
        WHEN 'view_item' THEN 1
        WHEN 'add_to_cart' THEN 2
        WHEN 'begin_checkout' THEN 3
        WHEN 'purchase' THEN 4
    END;


-- Step 7.2: Create reusable clean product item view
-- Keep one row per retained item array entry.
-- Preserve the observed ID without changing case or removing variant codes.
-- Use the same ID exclusions as Phase 6.
-- Assign product activity to the observed session start date.
--
-- Record quantities only for a conservative purchase subset:
-- 1. Usable transaction ID appearing on exactly one purchase event.
-- 2. Positive recorded quantity.
-- 3. The item ID occurs once in that purchase event.
-- This excludes all events with repeated or unusable transaction IDs.
-- Subset units do not represent total verified units sold.

CREATE OR REPLACE VIEW
    ecommerce_analytics.v_clean_product_items AS

WITH purchase_transactions AS (

    SELECT
        TRIM(transaction_id) AS transaction_id

    FROM
        ecommerce_analytics.v_clean_events

    WHERE
        event_name = 'purchase'

        AND transaction_id IS NOT NULL

        AND LOWER(TRIM(transaction_id)) NOT IN (
            '',
            '(not set)',
            '<other>',
            '(data deleted)'
        )

    GROUP BY
        TRIM(transaction_id)

    HAVING
        COUNT(*) = 1

),

extracted_items AS (

    SELECT
        e.session_key,

        s.session_date,

        e.event_timestamp,

        e.event_name,

        TRIM(i.item_id) AS product_id,

        CASE
            WHEN i.item_name IS NULL
                OR LOWER(TRIM(i.item_name)) IN (
                    '',
                    '(not set)',
                    '<other>',
                    '(data deleted)'
                )
                THEN NULL

            ELSE LOWER(TRIM(i.item_name))
        END AS normalized_product_name,

        CASE
            WHEN i.item_category IS NULL
                OR LOWER(TRIM(i.item_category)) IN (
                    '',
                    '(not set)',
                    '<other>',
                    '(data deleted)'
                )
                THEN NULL

            ELSE LOWER(TRIM(i.item_category))
        END AS normalized_product_category,

        i.quantity AS recorded_quantity,

        t.transaction_id IS NOT NULL
            AS has_single_event_transaction_id

    FROM
        ecommerce_analytics.v_clean_events AS e

    INNER JOIN
        ecommerce_analytics.v_sessions AS s
        ON e.session_key = s.session_key

    CROSS JOIN
        UNNEST(e.items) AS i

    LEFT JOIN
        purchase_transactions AS t
        ON e.event_name = 'purchase'
        AND TRIM(e.transaction_id) = t.transaction_id

    WHERE
        e.event_name IN (
            'view_item',
            'add_to_cart',
            'begin_checkout',
            'purchase'
        )

        AND i.item_id IS NOT NULL

        AND LOWER(TRIM(i.item_id)) NOT IN (
            '',
            '(not set)',
            '<other>',
            '(data deleted)'
        )

),

profiled_items AS (

    SELECT
        *,

        COUNT(*) OVER (
            PARTITION BY
                session_key,
                event_timestamp,
                event_name,
                product_id
        ) AS same_product_entries_in_event

    FROM
        extracted_items

),

classified_items AS (

    SELECT
        *,

        IF(
            event_name = 'purchase'
            AND has_single_event_transaction_id
            AND recorded_quantity > 0
            AND same_product_entries_in_event = 1,
            TRUE,
            FALSE
        ) AS quantity_eligible

    FROM
        profiled_items

)

SELECT
    *,

    IF(
        quantity_eligible,
        recorded_quantity,
        0
    ) AS recorded_units_eligible_purchase_subset

FROM
    classified_items;


-- Step 7.3: Create stage-specific product catalog
-- A raw ID is not a trusted global product identity.
-- Metadata is resolved separately within each event stage.
-- Conflicting names or categories remain explicitly ambiguous.
-- Do not arbitrarily select one conflicting category.

CREATE OR REPLACE VIEW
    ecommerce_analytics.v_product_stage_catalog AS

WITH product_metadata AS (

    SELECT
        event_name,

        product_id,

        COUNT(DISTINCT normalized_product_name)
            AS distinct_names,

        COUNT(DISTINCT normalized_product_category)
            AS distinct_categories,

        MIN(normalized_product_name) AS single_name,

        MIN(normalized_product_category) AS single_category

    FROM
        ecommerce_analytics.v_clean_product_items

    GROUP BY
        event_name,
        product_id

),

classified_metadata AS (

    SELECT
        event_name,

        product_id,

        CONCAT(event_name, ':', product_id) AS product_stage_key,

        CASE
            WHEN distinct_names = 1 THEN single_name
            WHEN distinct_names > 1 THEN 'ambiguous_name'
            ELSE 'unknown_or_masked'
        END AS product_name,

        CASE
            WHEN distinct_names = 1 THEN 'usable'
            WHEN distinct_names > 1 THEN 'ambiguous'
            ELSE 'unknown_or_masked'
        END AS product_name_status,

        CASE
            WHEN distinct_categories = 1 THEN single_category
            WHEN distinct_categories > 1 THEN 'ambiguous_category'
            ELSE 'unknown_or_masked'
        END AS product_category,

        CASE
            WHEN distinct_categories = 1 THEN 'usable'
            WHEN distinct_categories > 1 THEN 'ambiguous'
            ELSE 'unknown_or_masked'
        END AS product_category_status

    FROM
        product_metadata

)

SELECT
    *,

    CONCAT(
        product_name,
        ' [',
        product_id,
        ']'
    ) AS product_label

FROM
    classified_metadata;


-- Step 7.4: Investigate cross-stage product identifier compatibility
-- This is catalog-level overlap, not a session-level conversion metric.
-- A shared raw ID is not proof of the same underlying catalog product.

WITH product_profiles AS (

    SELECT
        product_id,

        LOGICAL_OR(event_name = 'view_item') AS has_view,

        LOGICAL_OR(event_name = 'add_to_cart') AS has_cart,

        LOGICAL_OR(event_name = 'begin_checkout') AS has_checkout,

        LOGICAL_OR(event_name = 'purchase') AS has_purchase

    FROM
        ecommerce_analytics.v_product_stage_catalog

    GROUP BY
        product_id

)

SELECT
    COUNT(*) AS distinct_raw_product_ids,

    COUNTIF(has_view) AS viewed_product_ids,

    COUNTIF(has_cart) AS carted_product_ids,

    COUNTIF(has_checkout) AS checkout_product_ids,

    COUNTIF(has_purchase) AS purchased_product_ids,

    COUNTIF(has_view AND has_cart)
        AS raw_ids_shared_by_view_and_cart,

    COUNTIF(has_view AND has_purchase)
        AS raw_ids_shared_by_view_and_purchase,

    COUNTIF(has_purchase AND NOT has_view)
        AS purchased_ids_without_observed_view,

    COUNTIF(has_cart AND NOT has_view)
        AS carted_ids_without_observed_view,

    100 * SAFE_DIVIDE(
        COUNTIF(has_view AND has_purchase),
        COUNTIF(has_purchase)
    ) AS purchased_id_overlap_pct

FROM
    product_profiles;


-- Step 7.5: Analyse metadata quality within each stage

SELECT
    event_name,

    COUNT(*) AS distinct_stage_product_ids,

    COUNTIF(product_name_status = 'usable')
        AS products_with_usable_names,

    COUNTIF(product_name_status = 'ambiguous')
        AS products_with_ambiguous_names,

    COUNTIF(product_name_status = 'unknown_or_masked')
        AS products_without_usable_names,

    COUNTIF(product_category_status = 'usable')
        AS products_with_usable_categories,

    COUNTIF(product_category_status = 'ambiguous')
        AS products_with_ambiguous_categories,

    COUNTIF(product_category_status = 'unknown_or_masked')
        AS products_without_usable_categories

FROM
    ecommerce_analytics.v_product_stage_catalog

GROUP BY
    event_name

ORDER BY
    event_name;


-- Step 7.6: Investigate purchase quantity coverage
-- Each reason is mutually exclusive and applies to retained purchase items.
-- Purchase events and sessions remain recorded activity even when
-- their quantities are excluded.

WITH purchase_item_quality AS (

    SELECT
        CASE
            WHEN NOT has_single_event_transaction_id
                THEN 'unusable_or_repeated_transaction_id'

            WHEN recorded_quantity IS NULL OR recorded_quantity <= 0
                THEN 'missing_or_nonpositive_quantity'

            WHEN same_product_entries_in_event > 1
                THEN 'repeated_product_id_in_event'

            ELSE 'eligible_purchase_subset'
        END AS quantity_status,

        recorded_units_eligible_purchase_subset

    FROM
        ecommerce_analytics.v_clean_product_items

    WHERE
        event_name = 'purchase'

)

SELECT
    quantity_status,

    COUNT(*) AS purchase_item_entries,

    100 * SAFE_DIVIDE(
        COUNT(*),
        SUM(COUNT(*)) OVER ()
    ) AS purchase_item_share_pct,

    SUM(recorded_units_eligible_purchase_subset)
        AS recorded_units_eligible_purchase_subset

FROM
    purchase_item_quality

GROUP BY
    quantity_status

ORDER BY
    purchase_item_entries DESC;


-- Step 7.7: Create session-product-stage view
-- Grain: one row per session, stage and observed product ID.
-- Phase 3 confirmed no repeated same-name event at the same timestamp
-- within a session. Count each event once per product, not per item entry.
-- A session can contain several product IDs in the same stage.

CREATE OR REPLACE VIEW
    ecommerce_analytics.v_product_session_stage AS

SELECT
    session_key,

    session_date,

    event_name,

    product_id,

    COUNT(DISTINCT event_timestamp) AS product_event_count,

    COUNT(*) AS item_entries,

    COUNTIF(quantity_eligible) AS eligible_purchase_item_entries,

    SUM(recorded_units_eligible_purchase_subset)
        AS recorded_units_eligible_purchase_subset

FROM
    ecommerce_analytics.v_clean_product_items

GROUP BY
    session_key,
    session_date,
    event_name,
    product_id;


-- Step 7.8: Analyse product activity by funnel stage
-- Count session-product pairs separately from unique shopping sessions.
-- Phase 6 reported 1,108,615 distinct viewed IDs summed within sessions.
-- This must equal the number of view_item session-product pairs.

WITH stage_activity AS (

    SELECT
        event_name,

        COUNT(DISTINCT product_id) AS distinct_stage_product_ids,

        COUNT(DISTINCT session_key) AS unique_sessions_with_usable_ids,

        COUNT(*) AS session_product_pairs,

        SUM(product_event_count) AS product_event_occurrences,

        SUM(item_entries) AS retained_item_entries,

        SUM(eligible_purchase_item_entries)
            AS eligible_purchase_item_entries,

        SUM(recorded_units_eligible_purchase_subset)
            AS recorded_units_eligible_purchase_subset

    FROM
        ecommerce_analytics.v_product_session_stage

    GROUP BY
        event_name

)

SELECT
    *,

    SAFE_DIVIDE(
        session_product_pairs,
        unique_sessions_with_usable_ids
    ) AS observed_product_ids_per_covered_session

FROM
    stage_activity

ORDER BY
    CASE event_name
        WHEN 'view_item' THEN 1
        WHEN 'add_to_cart' THEN 2
        WHEN 'begin_checkout' THEN 3
        WHEN 'purchase' THEN 4
    END;


-- Step 7.9: Create daily product performance export view
-- Grain: one row per observed session date, event stage and product ID.
-- Counts are additive across dates for a given stage-product key.
-- Adding product session counts across products gives session-product
-- pairs, not the number of unique shopping sessions.
-- Never divide purchase-stage counts by view-stage counts to infer
-- same-product conversion.
-- Product ID and product_stage_key should remain text in Power BI.

CREATE OR REPLACE VIEW
    ecommerce_analytics.v_product_performance_daily AS

WITH daily_activity AS (

    SELECT
        session_date AS date,

        event_name,

        product_id,

        COUNT(*) AS product_sessions,

        SUM(product_event_count) AS product_event_count,

        SUM(item_entries) AS item_entries,

        SUM(eligible_purchase_item_entries)
            AS eligible_purchase_item_entries,

        SUM(recorded_units_eligible_purchase_subset)
            AS recorded_units_eligible_purchase_subset

    FROM
        ecommerce_analytics.v_product_session_stage

    GROUP BY
        date,
        event_name,
        product_id

)

SELECT
    a.date,

    a.event_name,

    a.product_id,

    c.product_stage_key,

    c.product_name,

    c.product_label,

    c.product_name_status,

    c.product_category,

    c.product_category_status,

    a.product_sessions,

    a.product_event_count,

    a.item_entries,

    a.eligible_purchase_item_entries,

    a.recorded_units_eligible_purchase_subset

FROM
    daily_activity AS a

LEFT JOIN
    ecommerce_analytics.v_product_stage_catalog AS c
    ON a.event_name = c.event_name
    AND a.product_id = c.product_id;


-- Step 7.10: Identify the most popular observed products by stage
-- Rank the top 15 independently for each event stage.
-- Use session counts as the primary popularity measure.
-- Do not interpret rank differences as product funnel drop-off.

WITH product_performance AS (

    SELECT
        event_name,

        product_id,

        product_label,

        product_name_status,

        product_category,

        product_category_status,

        SUM(product_sessions) AS product_sessions,

        SUM(product_event_count) AS product_event_count,

        SUM(item_entries) AS item_entries,

        SUM(eligible_purchase_item_entries)
            AS eligible_purchase_item_entries,

        SUM(recorded_units_eligible_purchase_subset)
            AS recorded_units_eligible_purchase_subset

    FROM
        ecommerce_analytics.v_product_performance_daily

    GROUP BY
        event_name,
        product_id,
        product_label,
        product_name_status,
        product_category,
        product_category_status

),

ranked_products AS (

    SELECT
        *,

        100 * SAFE_DIVIDE(
            product_sessions,
            SUM(product_sessions) OVER (
                PARTITION BY event_name
            )
        ) AS stage_session_product_share_pct,

        SAFE_DIVIDE(
            product_event_count,
            product_sessions
        ) AS product_events_per_product_session,

        ROW_NUMBER() OVER (
            PARTITION BY event_name
            ORDER BY
                product_sessions DESC,
                product_event_count DESC,
                product_id
        ) AS popularity_rank

    FROM
        product_performance

)

SELECT
    *

FROM
    ranked_products

WHERE
    popularity_rank <= 15

ORDER BY
    CASE event_name
        WHEN 'view_item' THEN 1
        WHEN 'add_to_cart' THEN 2
        WHEN 'begin_checkout' THEN 3
        WHEN 'purchase' THEN 4
    END,

    popularity_rank;


-- Step 7.11: Validate the product performance export
-- Reconcile against earlier item coverage and Phase 6 engagement.
-- Independently count product-session and product-event keys directly
-- from retained item records to detect aggregation errors.

WITH expected_stages AS (

    SELECT
        *

    FROM UNNEST([

        STRUCT(
            'view_item' AS event_name,
            2748237 AS item_entries,
            426 AS distinct_product_ids
        ),

        STRUCT('add_to_cart', 667282, 805),

        STRUCT('begin_checkout', 76047, 796),

        STRUCT('purchase', 15555, 809)

    ])

),

export_stage_totals AS (

    SELECT
        event_name,

        COUNT(DISTINCT product_id) AS distinct_product_ids,

        SUM(product_sessions) AS product_sessions,

        SUM(product_event_count) AS product_event_count,

        SUM(item_entries) AS item_entries,

        SUM(eligible_purchase_item_entries)
            AS eligible_purchase_item_entries,

        SUM(recorded_units_eligible_purchase_subset)
            AS recorded_units_eligible_purchase_subset

    FROM
        ecommerce_analytics.v_product_performance_daily

    GROUP BY
        event_name

),

item_stage_totals AS (

    SELECT
        event_name,

        COUNT(DISTINCT product_id) AS distinct_product_ids,

        COUNT(DISTINCT TO_JSON_STRING(STRUCT(
            session_key,
            product_id
        ))) AS product_sessions,

        COUNT(DISTINCT TO_JSON_STRING(STRUCT(
            session_key,
            event_timestamp,
            product_id
        ))) AS product_event_count,

        COUNT(*) AS item_entries,

        COUNTIF(quantity_eligible) AS eligible_purchase_item_entries,

        SUM(recorded_units_eligible_purchase_subset)
            AS recorded_units_eligible_purchase_subset

    FROM
        ecommerce_analytics.v_clean_product_items

    GROUP BY
        event_name

),

stage_reconciliation AS (

    SELECT
        COUNTIF(
            x.event_name IS NULL
            OR e.event_name IS NULL
            OR x.item_entries IS DISTINCT FROM e.item_entries
        ) AS expected_item_count_mismatches,

        COUNTIF(
            x.event_name IS NULL
            OR e.event_name IS NULL
            OR x.distinct_product_ids IS DISTINCT FROM e.distinct_product_ids
        ) AS expected_product_count_mismatches,

        COUNTIF(
            e.event_name IS NULL
            OR i.event_name IS NULL
            OR e.product_sessions IS DISTINCT FROM i.product_sessions
        ) AS product_session_mismatches,

        COUNTIF(
            e.product_event_count IS DISTINCT FROM i.product_event_count
        ) AS product_event_mismatches,

        COUNTIF(
            e.item_entries IS DISTINCT FROM i.item_entries
        ) AS item_entry_mismatches,

        COUNTIF(
            e.eligible_purchase_item_entries
                IS DISTINCT FROM i.eligible_purchase_item_entries

            OR e.recorded_units_eligible_purchase_subset
                IS DISTINCT FROM i.recorded_units_eligible_purchase_subset
        ) AS purchase_quantity_mismatches

    FROM
        expected_stages AS x

    FULL OUTER JOIN
        export_stage_totals AS e
        ON x.event_name = e.event_name

    FULL OUTER JOIN
        item_stage_totals AS i
        ON COALESCE(x.event_name, e.event_name) = i.event_name

),

export_checks AS (

    SELECT
        COUNT(*) AS export_rows,

        COUNT(DISTINCT TO_JSON_STRING(STRUCT(
            date,
            event_name,
            product_id
        ))) AS unique_grain_rows,

        COUNT(DISTINCT event_name) AS distinct_stages,

        COUNT(DISTINCT product_stage_key) AS distinct_stage_product_keys,

        COUNT(DISTINCT product_id) AS distinct_raw_product_ids,

        COUNT(DISTINCT date) AS observation_days,

        MIN(date) AS first_date,

        MAX(date) AS last_date,

        COALESCE(SUM(item_entries), 0) AS total_item_entries,

        COALESCE(SUM(IF(
            event_name = 'view_item',
            product_sessions,
            0
        )), 0) AS view_session_product_pairs,

        COUNTIF(
            date IS NULL
            OR event_name IS NULL
            OR product_id IS NULL
            OR product_stage_key IS NULL
            OR product_name IS NULL
            OR product_label IS NULL
            OR product_name_status IS NULL
            OR product_category IS NULL
            OR product_category_status IS NULL
        ) AS missing_dimension_rows,

        COUNTIF(
            event_name NOT IN (
                'view_item',
                'add_to_cart',
                'begin_checkout',
                'purchase'
            )

            OR product_name_status NOT IN (
                'usable',
                'ambiguous',
                'unknown_or_masked'
            )

            OR product_category_status NOT IN (
                'usable',
                'ambiguous',
                'unknown_or_masked'
            )

            OR product_stage_key IS DISTINCT FROM
                CONCAT(event_name, ':', product_id)

            OR LOWER(TRIM(product_id)) IN (
                '',
                '(not set)',
                '<other>',
                '(data deleted)'
            )

        ) AS invalid_dimension_rows,

        COUNTIF(
            product_sessions IS NULL
            OR product_event_count IS NULL
            OR item_entries IS NULL
            OR eligible_purchase_item_entries IS NULL
            OR recorded_units_eligible_purchase_subset IS NULL
            OR product_sessions <= 0
            OR product_event_count < product_sessions
            OR item_entries < product_event_count
            OR eligible_purchase_item_entries < 0
            OR eligible_purchase_item_entries > product_event_count

            OR recorded_units_eligible_purchase_subset
                < eligible_purchase_item_entries

            OR (
                (eligible_purchase_item_entries > 0)
                IS DISTINCT FROM
                (recorded_units_eligible_purchase_subset > 0)
            )

            OR (
                event_name != 'purchase'
                AND (
                    eligible_purchase_item_entries != 0
                    OR recorded_units_eligible_purchase_subset != 0
                )
            )
        ) AS invalid_metric_rows

    FROM
        ecommerce_analytics.v_product_performance_daily

),

catalog_checks AS (

    SELECT
        COUNT(*) AS catalog_rows,

        COUNT(DISTINCT product_stage_key) AS unique_catalog_keys

    FROM
        ecommerce_analytics.v_product_stage_catalog

),

customer_behavior_checks AS (

    SELECT
        COALESCE(SUM(sum_distinct_observed_viewed_product_ids), 0)
            AS view_session_product_pairs,

        COALESCE(SUM(sessions_with_usable_viewed_product_ids), 0)
            AS covered_view_sessions,

        COALESCE(SUM(view_events_with_usable_product_id), 0)
            AS covered_view_events

    FROM
        ecommerce_analytics.v_customer_behavior_daily

),

view_coverage AS (

    SELECT
        COUNT(DISTINCT session_key) AS covered_view_sessions,

        COUNT(DISTINCT TO_JSON_STRING(STRUCT(
            session_key,
            event_timestamp
        ))) AS covered_view_events

    FROM
        ecommerce_analytics.v_clean_product_items

    WHERE
        event_name = 'view_item'

),

validation_results AS (

    SELECT
        check_result.check_name,

        check_result.violations

    FROM
        export_checks AS e

    CROSS JOIN
        stage_reconciliation AS r

    CROSS JOIN
        catalog_checks AS c

    CROSS JOIN
        customer_behavior_checks AS b

    CROSS JOIN
        view_coverage AS v

    CROSS JOIN UNNEST([

        STRUCT(
            'duplicate_grain_rows' AS check_name,
            e.export_rows - e.unique_grain_rows AS violations
        ),

        STRUCT('stage_count_difference', ABS(e.distinct_stages - 4)),

        STRUCT('stage_product_count_difference', ABS(e.distinct_stage_product_keys - 2836)),

        STRUCT('raw_product_count_difference', ABS(e.distinct_raw_product_ids - 1392)),

        STRUCT('total_item_entry_difference', ABS(e.total_item_entries - 3507121)),

        STRUCT('stage_item_count_mismatches', r.expected_item_count_mismatches),

        STRUCT('stage_product_count_mismatches', r.expected_product_count_mismatches),

        STRUCT('product_session_mismatches', r.product_session_mismatches),

        STRUCT('product_event_mismatches', r.product_event_mismatches),

        STRUCT('item_entry_mismatches', r.item_entry_mismatches),

        STRUCT('purchase_quantity_mismatches', r.purchase_quantity_mismatches),

        STRUCT('duplicate_catalog_keys', c.catalog_rows - c.unique_catalog_keys),

        STRUCT('catalog_export_key_difference', ABS(c.unique_catalog_keys - e.distinct_stage_product_keys)),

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

        STRUCT('invalid_dimension_rows', e.invalid_dimension_rows),

        STRUCT('invalid_metric_rows', e.invalid_metric_rows),

        STRUCT('view_session_product_pair_difference', ABS(e.view_session_product_pairs - 1108615)),

        STRUCT('customer_behavior_pair_difference', ABS(e.view_session_product_pairs - b.view_session_product_pairs)),

        STRUCT('covered_view_session_difference', ABS(v.covered_view_sessions - b.covered_view_sessions)),

        STRUCT('covered_view_event_difference', ABS(v.covered_view_events - b.covered_view_events))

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


-- Step 7.12: Export product performance dataset
-- Export only this final result as data/product_performance.csv.
-- Preserve product IDs as text and use the event_name dimension
-- to distinguish stage-specific product activity.
-- Zero subset units does not imply zero actual units sold.

SELECT
    date,

    event_name,

    product_id,

    product_stage_key,

    product_name,

    product_label,

    product_name_status,

    product_category,

    product_category_status,

    product_sessions,

    product_event_count,

    item_entries,

    eligible_purchase_item_entries,

    recorded_units_eligible_purchase_subset

FROM
    ecommerce_analytics.v_product_performance_daily

ORDER BY
    date,
    event_name,
    product_id;

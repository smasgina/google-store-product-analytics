-- Google Store Product Analytics | BigQuery Standard SQL
-- Data: bigquery-public-data.ga4_obfuscated_sample_ecommerce
-- Period: 2020-11-01 to 2021-01-31. Run each query on its own.

-- 1. DATA CHECK: 4,295,584 events | 270,154 visitors | 92 days
SELECT
  COUNT(*) AS event_count,
  COUNT(DISTINCT user_pseudo_id) AS user_count,
  COUNT(DISTINCT event_date) AS day_count
FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`;

-- 2. EVENT TYPES
SELECT
  event_name,
  COUNT(*) AS event_count,
  COUNT(DISTINCT user_pseudo_id) AS user_count
FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
GROUP BY event_name
ORDER BY user_count DESC;

-- 3. ORDERED PURCHASE FUNNEL: each stage must follow the one before it
WITH events AS (
  SELECT user_pseudo_id, event_name, event_timestamp
  FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
  WHERE event_name IN ('view_item', 'add_to_cart', 'begin_checkout', 'purchase')
),
viewed AS (
  SELECT user_pseudo_id, MIN(event_timestamp) AS t
  FROM events
  WHERE event_name = 'view_item'
  GROUP BY user_pseudo_id
),
carted AS (
  SELECT e.user_pseudo_id, MIN(e.event_timestamp) AS t
  FROM events AS e
  JOIN viewed AS p ON e.user_pseudo_id = p.user_pseudo_id
  WHERE e.event_name = 'add_to_cart' AND e.event_timestamp >= p.t
  GROUP BY e.user_pseudo_id
),
checkout AS (
  SELECT e.user_pseudo_id, MIN(e.event_timestamp) AS t
  FROM events AS e
  JOIN carted AS p ON e.user_pseudo_id = p.user_pseudo_id
  WHERE e.event_name = 'begin_checkout' AND e.event_timestamp >= p.t
  GROUP BY e.user_pseudo_id
),
purchased AS (
  SELECT e.user_pseudo_id, MIN(e.event_timestamp) AS t
  FROM events AS e
  JOIN checkout AS p ON e.user_pseudo_id = p.user_pseudo_id
  WHERE e.event_name = 'purchase' AND e.event_timestamp >= p.t
  GROUP BY e.user_pseudo_id
),
funnel AS (
  SELECT '1 view' AS stage, COUNT(*) AS people FROM viewed
  UNION ALL SELECT '2 cart', COUNT(*) FROM carted
  UNION ALL SELECT '3 checkout', COUNT(*) FROM checkout
  UNION ALL SELECT '4 purchase', COUNT(*) FROM purchased
)
SELECT
  stage,
  people,
  ROUND(100 * people / LAG(people) OVER (ORDER BY stage), 2) AS kept_pct,
  ROUND(100 * people / FIRST_VALUE(people) OVER (ORDER BY stage), 2) AS total_pct
FROM funnel
ORDER BY stage;

-- 4. ADD-TO-CART RATE BY DEVICE AND TRAFFIC SOURCE
WITH first_view AS (
  SELECT
    user_pseudo_id,
    event_timestamp AS t,
    device.category AS device,
    traffic_source.medium AS source
  FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
  WHERE event_name = 'view_item'
  QUALIFY ROW_NUMBER() OVER (
    PARTITION BY user_pseudo_id ORDER BY event_timestamp) = 1
),
carted AS (
  SELECT DISTINCT e.user_pseudo_id
  FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*` AS e
  JOIN first_view AS f ON e.user_pseudo_id = f.user_pseudo_id
  WHERE e.event_name = 'add_to_cart' AND e.event_timestamp >= f.t
),
labeled AS (
  SELECT f.device, f.source, c.user_pseudo_id IS NOT NULL AS added
  FROM first_view AS f
  LEFT JOIN carted AS c ON f.user_pseudo_id = c.user_pseudo_id
)
SELECT
  CONCAT('device: ', IFNULL(device, 'unknown')) AS segment,
  COUNT(*) AS viewers,
  COUNTIF(added) AS added_to_cart,
  ROUND(100 * COUNTIF(added) / COUNT(*), 2) AS cart_pct
FROM labeled
GROUP BY segment
UNION ALL
SELECT
  CONCAT('source: ', IFNULL(source, 'unknown')) AS segment,
  COUNT(*) AS viewers,
  COUNTIF(added) AS added_to_cart,
  ROUND(100 * COUNTIF(added) / COUNT(*), 2) AS cart_pct
FROM labeled
GROUP BY segment
ORDER BY segment;

-- 5. WEEKLY RETENTION COHORTS: weeks without full data are left NULL
WITH activity AS (
  SELECT DISTINCT
    user_pseudo_id,
    PARSE_DATE('%Y%m%d', event_date) AS active_day
  FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
),
new_users AS (
  SELECT user_pseudo_id, MIN(PARSE_DATE('%Y%m%d', event_date)) AS first_day
  FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
  WHERE event_name = 'first_visit'
  GROUP BY user_pseudo_id
),
flags AS (
  SELECT
    n.user_pseudo_id,
    DATE_TRUNC(n.first_day, WEEK) AS cohort_week,
    MAX(IF(DATE_DIFF(a.active_day, n.first_day, DAY) BETWEEN 7 AND 13, 1, 0)) AS w1,
    MAX(IF(DATE_DIFF(a.active_day, n.first_day, DAY) BETWEEN 14 AND 20, 1, 0)) AS w2,
    MAX(IF(DATE_DIFF(a.active_day, n.first_day, DAY) BETWEEN 21 AND 27, 1, 0)) AS w3,
    MAX(IF(DATE_DIFF(a.active_day, n.first_day, DAY) BETWEEN 28 AND 34, 1, 0)) AS w4
  FROM new_users AS n
  JOIN activity AS a ON n.user_pseudo_id = a.user_pseudo_id
  GROUP BY n.user_pseudo_id, cohort_week
),
cohorts AS (
  SELECT
    cohort_week,
    COUNT(*) AS new_users,
    IF(DATE_ADD(cohort_week, INTERVAL 19 DAY) <= DATE '2021-01-31', SUM(w1), NULL) AS r1,
    IF(DATE_ADD(cohort_week, INTERVAL 26 DAY) <= DATE '2021-01-31', SUM(w2), NULL) AS r2,
    IF(DATE_ADD(cohort_week, INTERVAL 33 DAY) <= DATE '2021-01-31', SUM(w3), NULL) AS r3,
    IF(DATE_ADD(cohort_week, INTERVAL 40 DAY) <= DATE '2021-01-31', SUM(w4), NULL) AS r4
  FROM flags
  GROUP BY cohort_week
)
SELECT
  '0 overall' AS cohort,
  SUM(new_users) AS new_users,
  ROUND(100 * SUM(r1) / SUM(IF(r1 IS NULL, NULL, new_users)), 2) AS wk1,
  ROUND(100 * SUM(r2) / SUM(IF(r2 IS NULL, NULL, new_users)), 2) AS wk2,
  ROUND(100 * SUM(r3) / SUM(IF(r3 IS NULL, NULL, new_users)), 2) AS wk3,
  ROUND(100 * SUM(r4) / SUM(IF(r4 IS NULL, NULL, new_users)), 2) AS wk4
FROM cohorts
WHERE r1 IS NOT NULL
UNION ALL
SELECT
  CAST(cohort_week AS STRING),
  new_users,
  ROUND(100 * r1 / new_users, 2),
  ROUND(100 * r2 / new_users, 2),
  ROUND(100 * r3 / new_users, 2),
  ROUND(100 * r4 / new_users, 2)
FROM cohorts
WHERE r1 IS NOT NULL
ORDER BY cohort;

-- 6. A/B TEST SAMPLE SIZE AND LENGTH: 5% significance (two-sided), 80% power
WITH january AS (
  SELECT
    user_pseudo_id,
    event_name,
    event_timestamp,
    PARSE_DATE('%Y%m%d', event_date) AS event_day
  FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
  WHERE _TABLE_SUFFIX BETWEEN '20210101' AND '20210131'
    AND event_name IN ('view_item', 'add_to_cart')
),
entered AS (
  SELECT user_pseudo_id, MIN(event_timestamp) AS t
  FROM january
  WHERE event_name = 'view_item'
  GROUP BY user_pseudo_id
  HAVING MIN(event_day) <= DATE '2021-01-24'
),
outcome AS (
  SELECT
    n.user_pseudo_id,
    MAX(IF(j.event_timestamp >= n.t
       AND j.event_timestamp < n.t + 7 * 24 * 60 * 60 * 1000000, 1, 0)) AS added
  FROM entered AS n
  LEFT JOIN january AS j
    ON n.user_pseudo_id = j.user_pseudo_id
    AND j.event_name = 'add_to_cart'
  GROUP BY n.user_pseudo_id
),
base AS (
  SELECT AVG(added) AS p1, COUNT(*) / 24 AS per_day
  FROM outcome
),
scenarios AS (
  SELECT lift, p1, p1 * (1 + lift / 100) AS p2, per_day
  FROM base
  CROSS JOIN UNNEST([5, 10, 15]) AS lift
),
sized AS (
  SELECT
    *,
    CAST(CEIL(POW(1.96 + 0.8416, 2)
      * (p1 * (1 - p1) + p2 * (1 - p2))
      / POW(p2 - p1, 2)) AS INT64) AS per_group
  FROM scenarios
)
SELECT
  lift AS lift_pct,
  ROUND(100 * p1, 2) AS now_pct,
  ROUND(100 * p2, 2) AS goal_pct,
  per_group,
  2 * per_group AS total,
  ROUND(per_day) AS per_day,
  CAST(CEIL(2 * per_group / per_day / 7) AS INT64) AS weeks
FROM sized
ORDER BY lift_pct;

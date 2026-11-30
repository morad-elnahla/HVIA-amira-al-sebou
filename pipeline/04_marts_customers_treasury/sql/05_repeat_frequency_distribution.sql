-- =====================================================================
-- mart_s4.repeat_frequency_distribution | توزيع العملاء حسب عدد الفواتير
-- بيحسب إيه؟  لكل (نطاق × فئة عدد فواتير 1/2/3/4/5+): عملاء وإيراد ونسب.
-- ليه؟        رسم "سلوك الشراء" (أعمدة). مجموع العملاء = العملاء المحلّلين.
-- =====================================================================
CREATE TABLE mart_s4.repeat_frequency_distribution AS
WITH scopes(customer_scope) AS (VALUES ('all'), ('excl_test')),
buckets(orders_bucket, bucket_order, min_f, max_f) AS (VALUES
    ('1', 1, 1, 1), ('2', 2, 2, 2), ('3', 3, 3, 3), ('4', 4, 4, 4), ('5+', 5, 5, 100000)),
base AS (
    SELECT s.customer_scope, b.orders_bucket, b.bucket_order, r.customer_id, r.monetary
    FROM scopes s CROSS JOIN buckets b
    LEFT JOIN mart_s4.customer_rfm r
           ON r.frequency BETWEEN b.min_f AND b.max_f
          AND (s.customer_scope = 'all' OR NOT r.is_test_or_blank)
)
SELECT customer_scope, orders_bucket, bucket_order,
       count(customer_id)                                         AS customers,
       round(100.0 * count(customer_id) / NULLIF(sum(count(customer_id)) OVER (PARTITION BY customer_scope), 0), 1) AS customers_pct,
       COALESCE(sum(monetary), 0)                                 AS revenue
FROM base
GROUP BY customer_scope, orders_bucket, bucket_order
ORDER BY customer_scope, bucket_order;

-- =====================================================================
-- mart_s4.customer_segments_summary | ملخص الشرائح: عدد العملاء والإيراد لكل شريحة
-- بيحسب إيه؟  لكل (نطاق × شريحة): عملاء، إيراد، فواتير، نسب، متوسط Recency.
-- ليه؟        كروت وجدول الشرائح في الصفحة. customer_scope = all (كل المحلّلين)
--             أو excl_test (من غير التجريبي/الفاضي) عشان الفلتر من غير حساب.
-- قاعدة:      مجموع عملاء الشرائح في كل نطاق = عدد العملاء المحلّلين في النطاق ده.
-- =====================================================================
CREATE TABLE mart_s4.customer_segments_summary AS
WITH scopes(customer_scope) AS (VALUES ('all'), ('excl_test')),
segs(segment, segment_ar, segment_order) AS (VALUES
    ('champions',    'عملاء مميزون (High Value / Champions)',  1),
    ('loyal_repeat', 'عملاء متكررون (Loyal / Repeat Buyers)',  2),
    ('new_one_time', 'عملاء جدد - شراء مرة واحدة حديثة',        3),
    ('at_risk',      'معرّضون للفقد (At Risk / May Churn)',     4)),
base AS (
    SELECT s.customer_scope, g.segment, g.segment_ar, g.segment_order,
           r.customer_id, r.monetary, r.frequency, r.recency_days, r.is_repeat_buyer
    FROM scopes s
    CROSS JOIN segs g
    LEFT JOIN mart_s4.customer_rfm r
           ON r.segment = g.segment
          AND (s.customer_scope = 'all' OR NOT r.is_test_or_blank)
),
agg AS (
    SELECT customer_scope, segment, segment_ar, segment_order,
           count(customer_id)                                   AS customers,
           COALESCE(sum(monetary), 0)                           AS revenue,
           COALESCE(sum(frequency), 0)                          AS invoices,
           round(avg(recency_days), 1)                          AS avg_recency_days,
           count(*) FILTER (WHERE is_repeat_buyer)              AS repeat_buyers
    FROM base
    GROUP BY customer_scope, segment, segment_ar, segment_order
)
SELECT customer_scope, segment, segment_ar, segment_order,
       customers,
       round(100.0 * customers / NULLIF(sum(customers) OVER (PARTITION BY customer_scope), 0), 1) AS customers_pct,
       revenue,
       round(100.0 * revenue / NULLIF(sum(revenue) OVER (PARTITION BY customer_scope), 0), 1)     AS revenue_pct,
       invoices,
       round(revenue / NULLIF(customers, 0), 2)                 AS avg_revenue_per_customer,
       avg_recency_days,
       repeat_buyers
FROM agg
ORDER BY customer_scope, segment_order;

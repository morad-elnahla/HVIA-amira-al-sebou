-- =====================================================================
-- mart_s4.repeat_purchase_summary | مؤشرات Repeat Purchase و Retention (صف لكل نطاق)
-- بيحسب إيه؟  عملاء مرة واحدة/متكررين، نسبة التكرار، رجعوا في يوم تاني، At Risk، ونافذة الداتا.
-- ليه؟        كروت Retention KPIs. تنبيه: الفترة 44 يوم فقط، فالأرقام وصفية مش دورة شراء حقيقية.
-- تعريفات:
--   repeat = فاتورتين أو أكتر (ممكن في نفس اليوم).
--   returned_other_day = اشترى في يومين مختلفين أو أكتر (أقرب تعريف لـ "رجع").
--   retention_rate_pct = returned_other_day / العملاء المحلّلين.
--   at_risk_rate_pct   = نسبة At Risk (قاعدة Recency > 21 يوم)، مش churn حقيقي.
-- =====================================================================
CREATE TABLE mart_s4.repeat_purchase_summary AS
WITH scopes(customer_scope) AS (VALUES ('all'), ('excl_test')),
win AS (
    SELECT min(first_purchase_date) AS first_date, max(last_purchase_date) AS last_date FROM mart_s4.customer_rfm
)
SELECT s.customer_scope,
       (SELECT count(*) FROM clean.customers c
         WHERE s.customer_scope = 'all' OR NOT (COALESCE(c.name_normalized, '') = '' OR c.name_normalized = 'عميل تجريبي'))
                                                                  AS customers_in_table,
       count(r.customer_id)                                       AS customers_analyzed,
       (SELECT count(*) FROM clean.customers c
         WHERE (s.customer_scope = 'all' OR NOT (COALESCE(c.name_normalized, '') = '' OR c.name_normalized = 'عميل تجريبي'))
           AND NOT EXISTS (SELECT 1 FROM mart_s4.customer_rfm x WHERE x.customer_id = c.id))
                                                                  AS customers_without_purchases,
       count(*) FILTER (WHERE NOT r.is_repeat_buyer)              AS one_time_customers,
       count(*) FILTER (WHERE r.is_repeat_buyer)                  AS repeat_customers,
       round(100.0 * count(*) FILTER (WHERE r.is_repeat_buyer) / NULLIF(count(r.customer_id), 0), 1) AS repeat_rate_pct,
       count(*) FILTER (WHERE r.returned_on_other_day)            AS returned_other_day_customers,
       round(100.0 * count(*) FILTER (WHERE r.returned_on_other_day) / NULLIF(count(r.customer_id), 0), 1) AS retention_rate_pct,
       count(*) FILTER (WHERE r.segment = 'at_risk')              AS at_risk_customers,
       round(100.0 * count(*) FILTER (WHERE r.segment = 'at_risk') / NULLIF(count(r.customer_id), 0), 1) AS at_risk_rate_pct,
       COALESCE(sum(r.frequency), 0)                              AS invoices,
       COALESCE(sum(r.monetary), 0)                               AS revenue,
       round(sum(r.frequency)::numeric / NULLIF(count(r.customer_id), 0), 2) AS avg_invoices_per_customer,
       round(sum(r.monetary) / NULLIF(count(r.customer_id), 0), 2)           AS avg_revenue_per_customer,
       COALESCE(sum(r.monetary) FILTER (WHERE r.is_repeat_buyer), 0)         AS repeat_customers_revenue,
       round(100.0 * sum(r.monetary) FILTER (WHERE r.is_repeat_buyer) / NULLIF(sum(r.monetary), 0), 1) AS repeat_revenue_pct,
       max(r.frequency)                                           AS max_invoices_one_customer,
       count(*) FILTER (WHERE r.is_frequency_outlier)             AS frequency_outlier_customers,
       round(sum(r.frequency) FILTER (WHERE NOT r.is_frequency_outlier)::numeric
             / NULLIF(count(*) FILTER (WHERE NOT r.is_frequency_outlier), 0), 2) AS avg_invoices_per_customer_excl_outlier,
       (SELECT first_date FROM win)                               AS data_first_date,
       (SELECT last_date  FROM win)                               AS data_last_date,
       ((SELECT last_date FROM win) - (SELECT first_date FROM win) + 1) AS data_window_days
FROM scopes s
LEFT JOIN mart_s4.customer_rfm r ON (s.customer_scope = 'all' OR NOT r.is_test_or_blank)
GROUP BY s.customer_scope
ORDER BY s.customer_scope;

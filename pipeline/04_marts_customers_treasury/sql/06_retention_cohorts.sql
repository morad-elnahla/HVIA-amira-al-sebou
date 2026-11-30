-- =====================================================================
-- mart_s4.retention_cohorts | مجموعات العملاء حسب أسبوع أول شراء ومين رجع
-- بيحسب إيه؟  لكل (نطاق × أسبوع أول شراء): حجم المجموعة، اللي رجعوا في يوم تاني،
--             واللي كرروا (فاتورتين+)، ومتوسط الأيام اللي اتراقبوا فيها بعد أول شراء.
-- ليه؟        رسم Retention. المجموعات الأحدث مراقبتها أقصر، فنسبة رجوعها أقل بالضرورة.
-- ملحوظة:     الداتا بدأت 2026-10-09 (خميس)، فأسبوع أول مجموعة ناقص.
-- =====================================================================
CREATE TABLE mart_s4.retention_cohorts AS
WITH ref AS (SELECT max(last_purchase_date) AS ref_date FROM mart_s4.customer_rfm),
scopes(customer_scope) AS (VALUES ('all'), ('excl_test'))
SELECT s.customer_scope,
       date_trunc('week', r.first_purchase_date)::date             AS cohort_week_start,
       count(*)                                                    AS cohort_customers,
       count(*) FILTER (WHERE r.returned_on_other_day)             AS returned_other_day_customers,
       round(100.0 * count(*) FILTER (WHERE r.returned_on_other_day) / count(*), 1) AS returned_other_day_pct,
       count(*) FILTER (WHERE r.is_repeat_buyer)                   AS repeat_customers,
       round(100.0 * count(*) FILTER (WHERE r.is_repeat_buyer) / count(*), 1)       AS repeat_pct,
       round(avg((SELECT ref_date FROM ref) - r.first_purchase_date), 1)           AS avg_days_observed
FROM scopes s
JOIN mart_s4.customer_rfm r ON (s.customer_scope = 'all' OR NOT r.is_test_or_blank)
GROUP BY s.customer_scope, date_trunc('week', r.first_purchase_date)::date
ORDER BY s.customer_scope, cohort_week_start;

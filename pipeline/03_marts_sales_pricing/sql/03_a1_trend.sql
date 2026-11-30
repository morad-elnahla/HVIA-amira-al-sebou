-- =====================================================================
-- mart.a1_trend | الاتجاه الزمني (يوم / أسبوع / شهر) لكل نطاق عملاء
-- بيحسب إيه؟  لكل فترة: الأوردرات، المبيعات الصافية، الخصومات، التحصيلات،
--             والفواتير الملغاة (منفصلة).
-- ليه؟        رسم خطي/أعمدة: المبيعات مقابل التحصيلات عبر الزمن.
-- ملاحظة:     المبيعات والملغاة على تاريخ الفاتورة؛ التحصيلات على تاريخ الدفع.
--             الفترة الأولى (أكتوبر) جزئية (الداتا تبدأ 9 أكتوبر) والأخيرة جزئية كمان.
-- =====================================================================
CREATE TABLE mart.a1_trend AS
WITH scopes(customer_scope) AS (VALUES ('all'), ('excl_test')),
periods(period_type) AS (VALUES ('day'), ('week'), ('month')),
-- أحداث المبيعات/الإلغاء (على تاريخ الفاتورة)
sales_ev AS (
    SELECT p.period_type,
           CASE p.period_type WHEN 'day' THEN i.invoice_date
                              WHEN 'week' THEN i.week_start
                              ELSE i.month_start END AS period_start,
           i.is_test_customer, i.is_cancelled, i.net_amount, i.gross_amount, i.discount_amount
    FROM mart.a1_invoices i CROSS JOIN periods p
),
-- أحداث التحصيل (على تاريخ الدفع) من payments_effective
pay_ev AS (
    SELECT p.period_type,
           CASE p.period_type WHEN 'day' THEN (py.paid_at AT TIME ZONE 'Africa/Cairo')::date
                              WHEN 'week' THEN date_trunc('week',  py.paid_at AT TIME ZONE 'Africa/Cairo')::date
                              ELSE date_trunc('month', py.paid_at AT TIME ZONE 'Africa/Cairo')::date END AS period_start,
           i.is_test_customer, py.amount
    FROM clean.payments_effective py
    JOIN mart.a1_invoices i ON i.invoice_id = py.invoice_id
    CROSS JOIN periods p
),
s AS (
    SELECT sc.customer_scope, e.period_type, e.period_start,
           COUNT(*)            FILTER (WHERE NOT e.is_cancelled) AS orders,
           SUM(e.net_amount)   FILTER (WHERE NOT e.is_cancelled) AS sales_net,
           SUM(e.gross_amount) FILTER (WHERE NOT e.is_cancelled) AS sales_gross,
           SUM(e.discount_amount) FILTER (WHERE NOT e.is_cancelled) AS discounts,
           COUNT(*)            FILTER (WHERE e.is_cancelled)     AS cancelled_orders,
           SUM(e.net_amount)   FILTER (WHERE e.is_cancelled)     AS cancelled_value
    FROM scopes sc JOIN sales_ev e ON sc.customer_scope = 'all' OR NOT e.is_test_customer
    GROUP BY 1, 2, 3
),
c AS (
    SELECT sc.customer_scope, e.period_type, e.period_start, SUM(e.amount) AS collections
    FROM scopes sc JOIN pay_ev e ON sc.customer_scope = 'all' OR NOT e.is_test_customer
    GROUP BY 1, 2, 3
)
SELECT
    COALESCE(s.customer_scope, c.customer_scope) AS customer_scope,
    COALESCE(s.period_type,   c.period_type)     AS period_type,
    COALESCE(s.period_start,  c.period_start)    AS period_start,
    COALESCE(s.orders, 0)               AS orders,
    ROUND(COALESCE(s.sales_net, 0), 2)  AS sales_net,
    ROUND(COALESCE(s.sales_gross, 0), 2) AS sales_gross,
    ROUND(COALESCE(s.discounts, 0), 2)  AS discounts,
    ROUND(COALESCE(c.collections, 0), 2) AS collections,
    COALESCE(s.cancelled_orders, 0)     AS cancelled_orders,
    ROUND(COALESCE(s.cancelled_value, 0), 2) AS cancelled_value
FROM s
FULL JOIN c ON c.customer_scope = s.customer_scope AND c.period_type = s.period_type AND c.period_start = s.period_start
ORDER BY 1 DESC, 2, 3;

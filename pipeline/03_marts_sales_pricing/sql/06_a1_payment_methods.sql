-- =====================================================================
-- mart.a1_payment_methods | التحصيلات حسب وسيلة الدفع
-- بيحسب إيه؟  عدد الدفعات ومجموعها لكل وسيلة (كاش / إنستاباي / محفظة) ونسبتها.
-- ليه؟        رسم دائري/أعمدة لتوزيع التحصيلات. المصدر payments_effective فقط،
--             فالمجموع لازم = 923,747.50 (all).
-- =====================================================================
CREATE TABLE mart.a1_payment_methods AS
WITH scopes(customer_scope) AS (VALUES ('all'), ('excl_test')),
agg AS (
    SELECT s.customer_scope, py.method,
           COUNT(*) AS payments_count, SUM(py.amount) AS amount
    FROM scopes s
    JOIN clean.payments_effective py ON TRUE
    JOIN mart.a1_invoices i ON i.invoice_id = py.invoice_id
                           AND (s.customer_scope = 'all' OR NOT i.is_test_customer)
    GROUP BY s.customer_scope, py.method
)
SELECT
    customer_scope,
    method,
    CASE method WHEN 'cash' THEN 'نقدي' WHEN 'instapay' THEN 'إنستاباي'
                WHEN 'wallet' THEN 'محفظة إلكترونية' ELSE method END AS method_ar,
    payments_count,
    ROUND(amount, 2) AS amount,
    ROUND(100.0 * amount / SUM(amount) OVER (PARTITION BY customer_scope), 2) AS share_pct
FROM agg
ORDER BY customer_scope DESC, amount DESC;

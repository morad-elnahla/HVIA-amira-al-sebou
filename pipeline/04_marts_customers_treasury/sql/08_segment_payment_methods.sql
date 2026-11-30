-- =====================================================================
-- mart_s4.segment_payment_methods | وسيلة الدفع لكل شريحة (بديل "القناة")
-- بيحسب إيه؟  لكل (نطاق × شريحة × وسيلة دفع): مبلغ محصّل وعدد دفعات وعدد عملاء.
-- ليه؟        مفيش عمود "قناة بيع" في الداتا. اللي موجود وسيلة الدفع فقط (cash/instapay/wallet)،
--             فالواجهة لازم تسمّيها "وسيلة الدفع" مش "قناة المبيعات".
-- المصدر:     clean.payments_effective (من غير المكرر على الملغاة).
-- =====================================================================
CREATE TABLE mart_s4.segment_payment_methods AS
WITH scopes(customer_scope) AS (VALUES ('all'), ('excl_test'))
SELECT s.customer_scope, r.segment, r.segment_ar, p.method AS payment_method,
       sum(p.amount)                      AS collected_amount,
       count(*)                           AS payments_count,
       count(DISTINCT r.customer_id)      AS customers
FROM scopes s
JOIN mart_s4.customer_rfm r ON (s.customer_scope = 'all' OR NOT r.is_test_or_blank)
JOIN clean.invoices_active i ON i.customer_id = r.customer_id
JOIN clean.payments_effective p ON p.invoice_id = i.id
GROUP BY s.customer_scope, r.segment, r.segment_ar, p.method
ORDER BY s.customer_scope, r.segment, p.method;

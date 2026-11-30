-- =====================================================================
-- mart.a1_payment_status | حالة السداد للفواتير غير الملغاة
-- بيحسب إيه؟  عدد الفواتير والمبيعات والمحصّل والمتبقي لكل حالة سداد
--             (مدفوعة / جزئي / غير مدفوعة).
-- ليه؟        يوضّح من أين جاء المتبقي: مجموع المتبقي لازم = 122,226.72 (all).
-- ملاحظة:     بنستخدم payment_status للسداد (status = NEW حتى بعد السداد).
-- =====================================================================
CREATE TABLE mart.a1_payment_status AS
WITH scopes(customer_scope) AS (VALUES ('all'), ('excl_test'))
SELECT
    s.customer_scope,
    i.payment_status,
    CASE i.payment_status WHEN 'PAID' THEN 'مدفوعة بالكامل' WHEN 'PARTIAL' THEN 'مدفوعة جزئيًا'
                          WHEN 'UNPAID' THEN 'غير مدفوعة' ELSE i.payment_status END AS payment_status_ar,
    COUNT(*)                                  AS invoices,
    ROUND(SUM(i.net_amount), 2)               AS sales_net,
    ROUND(SUM(i.collected_amount), 2)         AS collected,
    ROUND(SUM(i.remaining_amount_active), 2)  AS outstanding
FROM scopes s
JOIN mart.a1_invoices i ON NOT i.is_cancelled AND (s.customer_scope = 'all' OR NOT i.is_test_customer)
GROUP BY s.customer_scope, i.payment_status
ORDER BY s.customer_scope DESC, outstanding DESC;

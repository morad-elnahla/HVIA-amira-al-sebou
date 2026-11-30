-- =====================================================================
-- mart.a1_branch_summary | ملخص الفروع (صف لكل فرع × نطاق عملاء)
-- بيحسب إيه؟  أوردرات/مبيعات/تحصيلات/متبقي/ملغاة لكل فرع.
-- ليه؟        مؤشر "Branches". الفروع اللي مفيهاش نشاط بتظهر بأصفار (مش بتتشال)
--             عشان الواجهة توضّح إن كل المبيعات على فرع واحد.
-- =====================================================================
CREATE TABLE mart.a1_branch_summary AS
WITH scopes(customer_scope) AS (VALUES ('all'), ('excl_test'))
SELECT
    s.customer_scope,
    b.id   AS branch_id,
    b.name AS branch_name,
    COUNT(i.invoice_id) FILTER (WHERE NOT i.is_cancelled)                       AS orders,
    ROUND(COALESCE(SUM(i.net_amount) FILTER (WHERE NOT i.is_cancelled), 0), 2)  AS sales_net,
    ROUND(COALESCE(SUM(i.collected_amount) FILTER (WHERE NOT i.is_cancelled), 0), 2) AS collections,
    ROUND(COALESCE(SUM(i.remaining_amount_active), 0), 2)                       AS outstanding,
    COUNT(i.invoice_id) FILTER (WHERE i.is_cancelled)                           AS cancelled_orders,
    ROUND(COALESCE(SUM(i.net_amount) FILTER (WHERE i.is_cancelled), 0), 2)      AS cancelled_value,
    (COUNT(i.invoice_id) FILTER (WHERE NOT i.is_cancelled) > 0)                 AS has_sales
FROM scopes s
CROSS JOIN clean.branches b
LEFT JOIN mart.a1_invoices i
       ON i.branch_id = b.id AND (s.customer_scope = 'all' OR NOT i.is_test_customer)
GROUP BY s.customer_scope, b.id, b.name
ORDER BY s.customer_scope DESC, b.id;

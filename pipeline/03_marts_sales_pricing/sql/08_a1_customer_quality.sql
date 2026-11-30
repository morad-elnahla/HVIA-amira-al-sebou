-- =====================================================================
-- mart.a1_customer_quality | أثر العملاء التجريبيين/الفاضيين على الأرقام
-- بيحسب إيه؟  لكل نوع عميل (عادي / تجريبي / اسم فاضي): عدد العملاء،
--             الفواتير غير الملغاة، والمبيعات، وحصتها.
-- ليه؟        تحذير الجودة في الواجهة: "X% من المبيعات على عملاء تجريبيين/فاضيين".
-- ملاحظة:     ما استبعدناهمش من الأرقام؛ الفلتر في الواجهة (excl_test).
-- =====================================================================
CREATE TABLE mart.a1_customer_quality AS
WITH t AS (
    SELECT customer_type,
           COUNT(DISTINCT customer_id)                       AS customers_with_invoices,
           COUNT(*) FILTER (WHERE NOT is_cancelled)          AS orders,
           SUM(net_amount) FILTER (WHERE NOT is_cancelled)   AS sales_net
    FROM mart.a1_invoices GROUP BY customer_type
)
SELECT
    customer_type,
    CASE customer_type WHEN 'normal' THEN 'عميل عادي' WHEN 'test' THEN 'عميل تجريبي'
                       ELSE 'اسم فاضي' END                   AS customer_type_ar,
    (SELECT COUNT(*) FROM clean.customers c
      WHERE CASE WHEN c.name_clean IS NULL THEN 'blank' WHEN c.name_clean = 'عميل تجريبي' THEN 'test'
                 ELSE 'normal' END = t.customer_type)        AS customers_total,
    customers_with_invoices,
    orders,
    ROUND(COALESCE(sales_net, 0), 2)                         AS sales_net,
    ROUND(100.0 * sales_net / SUM(sales_net) OVER (), 2)     AS sales_share_pct
FROM t
ORDER BY sales_net DESC;

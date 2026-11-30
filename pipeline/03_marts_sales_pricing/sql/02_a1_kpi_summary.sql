-- =====================================================================
-- mart.a1_kpi_summary | كروت الصفحة الرئيسية (صفّين: all و excl_test)
-- بيحسب إيه؟  المبيعات، الأوردرات، متوسط الأوردر، التحصيلات، المتبقي،
--             الفواتير الملغاة (منفصلة)، المرتجعات المسجلة، الفروع، المندوبين.
-- ليه؟        الكروت تتعرض مباشرة من صف واحد. customer_scope = 'all' الافتراضي،
--             و 'excl_test' لما المستخدم يستبعد العملاء التجريبيين/الفاضيين.
-- قواعد:
--   * المبيعات والأوردرات من الفواتير غير الملغاة فقط.
--   * التحصيلات = مجموع collected_amount (مصدره payments_effective).
--   * المتبقي على الفواتير غير الملغاة فقط.
--   * المرتجعات من جدول refunds (فاضي = 0). الملغاة مؤشر منفصل.
--   * test_customers_sales = مبيعات العملاء التجريبيين/الفاضيين داخل النطاق (للتحذير W3).
-- =====================================================================
CREATE TABLE mart.a1_kpi_summary AS
WITH scopes(customer_scope) AS (VALUES ('all'), ('excl_test')),
inv AS (   -- الفواتير داخل كل نطاق
    SELECT s.customer_scope, i.*
    FROM scopes s
    JOIN mart.a1_invoices i ON s.customer_scope = 'all' OR NOT i.is_test_customer
),
refunds AS (SELECT COUNT(*) AS n, COALESCE(SUM(amount), 0) AS amt FROM clean.refunds)
SELECT
    customer_scope,
    ROUND(SUM(net_amount)   FILTER (WHERE NOT is_cancelled), 2)                 AS sales_net,
    ROUND(SUM(gross_amount) FILTER (WHERE NOT is_cancelled), 2)                 AS sales_gross,
    ROUND(SUM(discount_amount) FILTER (WHERE NOT is_cancelled), 2)              AS discounts,
    COUNT(*) FILTER (WHERE NOT is_cancelled)                                    AS orders,
    ROUND(SUM(net_amount) FILTER (WHERE NOT is_cancelled)
          / NULLIF(COUNT(*) FILTER (WHERE NOT is_cancelled), 0), 2)             AS avg_order_value,
    ROUND(SUM(collected_amount) FILTER (WHERE NOT is_cancelled), 2)             AS collections,
    ROUND(SUM(remaining_amount_active), 2)                                      AS outstanding,
    ROUND(100.0 * SUM(collected_amount) FILTER (WHERE NOT is_cancelled)
          / NULLIF(SUM(net_amount) FILTER (WHERE NOT is_cancelled), 0), 2)      AS collection_rate_pct,
    COUNT(*) FILTER (WHERE is_cancelled)                                        AS cancelled_orders,
    ROUND(COALESCE(SUM(net_amount) FILTER (WHERE is_cancelled), 0), 2)          AS cancelled_value,
    (SELECT n   FROM refunds)                                                   AS refunds_recorded_count,
    (SELECT amt FROM refunds)                                                   AS refunds_recorded_amount,
    ROUND(COALESCE(SUM(net_amount) FILTER (WHERE NOT is_cancelled AND is_test_customer), 0), 2) AS test_customers_sales,
    ROUND(100.0 * COALESCE(SUM(net_amount) FILTER (WHERE NOT is_cancelled AND is_test_customer), 0)
          / NULLIF(SUM(net_amount) FILTER (WHERE NOT is_cancelled), 0), 2)      AS test_customers_sales_share_pct,
    COUNT(DISTINCT customer_id) FILTER (WHERE NOT is_cancelled)                 AS active_customers,
    COUNT(DISTINCT rep_id)      FILTER (WHERE NOT is_cancelled)                 AS active_reps,
    COUNT(DISTINCT branch_id)   FILTER (WHERE NOT is_cancelled)                 AS active_branches,
    MIN(invoice_date) FILTER (WHERE NOT is_cancelled)                           AS first_invoice_date,
    MAX(invoice_date) FILTER (WHERE NOT is_cancelled)                           AS last_invoice_date
FROM inv
GROUP BY customer_scope
ORDER BY customer_scope DESC;   -- all أولًا

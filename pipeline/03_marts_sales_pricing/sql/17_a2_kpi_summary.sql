-- =====================================================================
-- mart.a2_kpi_summary | كروت صفحة Product Pricing & Profit Lab (صفّين: all و excl_test)
-- بيحسب إيه؟  إيراد كل البنود، الإيراد/التكلفة/الربح المعروف، الهامش، وتغطية التكلفة
--             (إيراد معروف التكلفة / إيراد كل البنود)، البنود المجهولة، تنبيهات
--             الأسعار، وعدد المنتجات في كل شريحة هامش.
-- ليه؟        تغطية التكلفة لازم تتعرض جنب أي هامش أو ربح (قاعدة 5).
-- ملاحظة:     إيراد البنود (قبل خصم الفاتورة) أكبر من مبيعات App 1 الصافية بقيمة الخصم.
-- =====================================================================
CREATE TABLE mart.a2_kpi_summary AS
WITH scopes(customer_scope) AS (VALUES ('all'), ('excl_test')),
l AS (SELECT s.customer_scope, x.* FROM scopes s JOIN mart.a2_line_facts x ON s.customer_scope = 'all' OR NOT x.is_test_customer),
lines AS (
    SELECT customer_scope,
           COUNT(*)                                        AS lines_total,
           COUNT(*) FILTER (WHERE cost_known)              AS lines_cost_known,
           COUNT(*) FILTER (WHERE NOT cost_known)          AS lines_cost_unknown,
           SUM(line_revenue)                               AS revenue_all_lines,
           SUM(line_revenue) FILTER (WHERE cost_known)     AS revenue_cost_known,
           SUM(line_cost)                                  AS cost_known_total,
           SUM(line_profit)                                AS profit_known,
           SUM(line_revenue) FILTER (WHERE NOT cost_known) AS revenue_cost_unknown,
           COUNT(DISTINCT product_id)                      AS products_sold,
           COUNT(DISTINCT product_id) FILTER (WHERE reference_price IS NOT NULL) AS products_with_reference,
           COUNT(*) FILTER (WHERE price_flag = 'high')     AS price_anomaly_high,
           COUNT(*) FILTER (WHERE price_flag = 'low')      AS price_anomaly_low,
           COUNT(*) FILTER (WHERE price_flag IN ('normal', 'high', 'low')) AS lines_with_reference,
           COUNT(*) FILTER (WHERE is_loss_line)            AS loss_lines,
           COUNT(*) FILTER (WHERE catalog_price > 0)       AS lines_with_catalog_price,
           COUNT(*) FILTER (WHERE catalog_price > 0 AND ABS(unit_sale_price - catalog_price) < 0.01) AS lines_equal_catalog
    FROM l GROUP BY customer_scope
),
bands AS (
    SELECT customer_scope,
           COUNT(*) FILTER (WHERE margin_band = 'high')   AS products_high,
           COUNT(*) FILTER (WHERE margin_band = 'normal') AS products_normal,
           COUNT(*) FILTER (WHERE margin_band = 'low')    AS products_low,
           COUNT(*) FILTER (WHERE is_loss)                AS products_in_loss
    FROM mart.a2_product_margin GROUP BY customer_scope
)
SELECT
    li.customer_scope,
    li.lines_total, li.lines_cost_known, li.lines_cost_unknown,
    ROUND(li.revenue_all_lines, 2)     AS revenue_all_lines,
    ROUND(li.revenue_cost_known, 2)    AS revenue_cost_known,
    ROUND(li.cost_known_total, 2)      AS cost_known_total,
    ROUND(li.profit_known, 2)          AS profit_known,
    ROUND(100.0 * li.profit_known / NULLIF(li.revenue_cost_known, 0), 2)       AS margin_known_pct,
    ROUND(100.0 * li.revenue_cost_known / NULLIF(li.revenue_all_lines, 0), 2)  AS cost_coverage_pct,
    ROUND(li.revenue_cost_unknown, 2)  AS revenue_cost_unknown,
    ROUND(100.0 * li.revenue_cost_unknown / NULLIF(li.revenue_all_lines, 0), 2) AS unknown_revenue_share_pct,
    li.products_sold, li.products_with_reference,
    li.lines_with_reference, li.price_anomaly_high, li.price_anomaly_low,
    li.price_anomaly_high + li.price_anomaly_low AS price_anomaly_lines,
    li.loss_lines,
    li.lines_with_catalog_price, li.lines_equal_catalog,
    b.products_high, b.products_normal, b.products_low, b.products_in_loss
FROM lines li JOIN bands b USING (customer_scope)
ORDER BY li.customer_scope DESC;

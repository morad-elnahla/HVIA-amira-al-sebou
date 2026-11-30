-- =====================================================================
-- mart.a2_whatif_portfolio | أثر تغيير السعر على المنتجات المربوطة كلها
-- بيحسب إيه؟  لكل نسبة تغيير سعر: إجمالي الإيراد والتكلفة والربح والهامش،
--             وعدد المنتجات في كل شريحة هامش.
-- ليه؟        كارت/رسم السيناريو الإجمالي فوق سلايدر المنتج الواحد.
-- ملاحظة:     محسوب على المنتجات المربوطة بس (تغطية التكلفة العامة في a2_kpi_summary).
-- =====================================================================
CREATE TABLE mart.a2_whatif_portfolio AS
SELECT
    customer_scope, scenario_pct,
    COUNT(*)                                   AS products,
    ROUND(SUM(new_revenue), 2)                 AS revenue,
    ROUND(SUM(new_revenue) - SUM(new_profit), 2) AS cost,
    ROUND(SUM(new_profit), 2)                  AS profit,
    ROUND(100.0 * SUM(new_profit) / NULLIF(SUM(new_revenue), 0), 2) AS margin_pct,
    ROUND(SUM(profit_delta), 2)                AS profit_delta,
    COUNT(*) FILTER (WHERE new_margin_band = 'high')   AS products_high,
    COUNT(*) FILTER (WHERE new_margin_band = 'normal') AS products_normal,
    COUNT(*) FILTER (WHERE new_margin_band = 'low')    AS products_low
FROM mart.a2_whatif_products
GROUP BY customer_scope, scenario_pct
ORDER BY customer_scope DESC, scenario_pct;

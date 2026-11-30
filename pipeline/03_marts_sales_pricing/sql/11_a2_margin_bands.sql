-- =====================================================================
-- mart.a2_margin_bands | توزيع المنتجات على شرائح الهامش
-- بيحسب إيه؟  لكل شريحة (عالي >= 40% / عادي 20-40% / منخفض < 20%): عدد المنتجات،
--             الإيراد، الربح، الهامش المرجّح، وحصتها من الإيراد.
-- ليه؟        رسم أعمدة/دائري "Margins Comparison" جاهز.
-- ملاحظة:     محسوب على المنتجات المربوطة (تغطية التكلفة العامة في a2_kpi_summary).
-- =====================================================================
CREATE TABLE mart.a2_margin_bands AS
WITH scopes(customer_scope) AS (VALUES ('all'), ('excl_test')),
bands(margin_band, margin_band_ar, band_order, band_range) AS (
    VALUES ('high', 'هامش مرتفع', 1, '40% فأكثر'),
           ('normal', 'هامش عادي', 2, '20% إلى أقل من 40%'),
           ('low', 'هامش منخفض', 3, 'أقل من 20%')
)
SELECT
    s.customer_scope, b.margin_band, b.margin_band_ar, b.band_order, b.band_range,
    COUNT(p.product_id)                          AS products,
    COUNT(p.product_id) FILTER (WHERE p.is_loss) AS products_in_loss,
    ROUND(COALESCE(SUM(p.revenue), 0), 2)        AS revenue,
    ROUND(COALESCE(SUM(p.cost), 0), 2)           AS cost,
    ROUND(COALESCE(SUM(p.profit), 0), 2)         AS profit,
    ROUND(100.0 * SUM(p.profit) / NULLIF(SUM(p.revenue), 0), 2) AS margin_pct,
    ROUND(100.0 * COALESCE(SUM(p.revenue), 0)
          / NULLIF(SUM(SUM(p.revenue)) OVER (PARTITION BY s.customer_scope), 0), 2) AS revenue_share_pct
FROM scopes s CROSS JOIN bands b
LEFT JOIN mart.a2_product_margin p ON p.customer_scope = s.customer_scope AND p.margin_band = b.margin_band
GROUP BY s.customer_scope, b.margin_band, b.margin_band_ar, b.band_order, b.band_range
ORDER BY s.customer_scope DESC, b.band_order;

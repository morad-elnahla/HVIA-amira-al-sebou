-- =====================================================================
-- mart.a2_product_margin | هامش ربح كل منتج (صف لكل منتج × نطاق عملاء)
-- بيحسب إيه؟  إيراد/تكلفة/ربح/هامش كل منتج على بنوده المعروفة التكلفة، وشريحة
--             الهامش، متوسط سعر البيع الفعلي، السعر المرجعي، سعر الكتالوج وفرقه،
--             والسعر اللازم للوصول لهامش 20% و40%.
-- ليه؟        جدول Margins الرئيسي ورسم الهوامش.
-- قواعد:
--   * المنتجات المربوطة بـ product_id فقط (كل بنودها cost_known = true).
--     البنود اليدوية (324 بند) في a2_unknown_profit_items، مش هنا.
--   * الهامش = الربح / الإيراد. السعر الفعلي = إيراد / كمية (مرجّح بالكمية).
--   * سعر الكتالوج للمقارنة بس؛ catalog_usable = false لو NULL أو صفر أو وهمي.
--   * تغطية التكلفة (cost_coverage_pct) رقم عام للمحل في a2_kpi_summary.
-- =====================================================================
CREATE TABLE mart.a2_product_margin AS
WITH scopes(customer_scope) AS (VALUES ('all'), ('excl_test')),
agg AS (
    SELECT s.customer_scope, l.product_id,
           COUNT(*)                  AS lines,
           SUM(l.quantity)           AS qty,
           SUM(l.line_revenue)       AS revenue,
           SUM(l.line_cost)          AS cost,
           SUM(l.line_profit)        AS profit,
           MIN(l.unit_sale_price)    AS min_unit_price,
           MAX(l.unit_sale_price)    AS max_unit_price,
           COUNT(*) FILTER (WHERE l.price_flag IN ('high', 'low')) AS price_anomaly_lines
    FROM scopes s
    JOIN mart.a2_line_facts l ON l.has_product_link AND l.cost_known
                             AND (s.customer_scope = 'all' OR NOT l.is_test_customer)
    GROUP BY s.customer_scope, l.product_id
),
refp AS (SELECT product_id, MAX(reference_price) AS reference_price FROM mart.a2_line_facts GROUP BY product_id),
m AS (
    SELECT a.*, 100.0 * a.profit / NULLIF(a.revenue, 0) AS margin_pct,
           a.cost / NULLIF(a.qty, 0) AS avg_unit_cost
    FROM agg a
)
SELECT
    m.customer_scope,
    m.product_id,
    p.name_clean AS product_name,
    p.sku,
    m.lines,
    m.qty,
    ROUND(m.revenue, 2) AS revenue,
    ROUND(m.cost, 2)    AS cost,
    ROUND(m.profit, 2)  AS profit,
    ROUND(m.margin_pct, 2) AS margin_pct,
    CASE WHEN m.margin_pct >= 40 THEN 'high' WHEN m.margin_pct >= 20 THEN 'normal' ELSE 'low' END AS margin_band,
    CASE WHEN m.margin_pct >= 40 THEN 'مرتفع' WHEN m.margin_pct >= 20 THEN 'عادي' ELSE 'منخفض' END AS margin_band_ar,
    (m.profit < 0) AS is_loss,
    ROUND(m.revenue / NULLIF(m.qty, 0), 2) AS avg_unit_price,
    ROUND(m.avg_unit_cost, 2)              AS avg_unit_cost,
    m.min_unit_price, m.max_unit_price,
    ROUND(r.reference_price, 2) AS reference_price,
    CASE WHEN r.reference_price IS NULL THEN 'insufficient_history' ELSE 'median_invoice_price' END AS reference_basis,
    m.price_anomaly_lines,
    p.sale_price AS catalog_price,
    p.cost_price AS catalog_cost,
    (p.sale_price > 0 AND NOT COALESCE(p.price_is_placeholder, FALSE)) AS catalog_usable,
    ROUND(100.0 * (m.revenue / NULLIF(m.qty, 0) / NULLIF(p.sale_price, 0) - 1), 2) AS gap_vs_catalog_pct,
    ROUND(m.avg_unit_cost / 0.80, 2) AS price_for_margin_20,
    ROUND(m.avg_unit_cost / 0.60, 2) AS price_for_margin_40,
    RANK() OVER (PARTITION BY m.customer_scope ORDER BY m.revenue DESC) AS revenue_rank
FROM m
JOIN clean.products p ON p.id = m.product_id
LEFT JOIN refp r ON r.product_id = m.product_id
ORDER BY m.customer_scope DESC, revenue_rank;

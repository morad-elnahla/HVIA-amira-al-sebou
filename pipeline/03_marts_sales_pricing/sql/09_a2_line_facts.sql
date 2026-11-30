-- =====================================================================
-- mart.a2_line_facts | بنود الفواتير غير الملغاة (صف لكل بند) مع فحص السعر والهامش
-- بيحسب إيه؟  لكل بند: الإيراد، التكلفة والربح (لما التكلفة معروفة فقط)،
--             السعر المرجعي المتوقع، انحراف السعر، وتنبيه السعر.
-- ليه؟        ده أساس App 2: جدول Price Anomalies والـ drill-down. الواجهة بتفلتر
--             price_flag و is_test_customer من غير حساب.
-- قواعد:
--   * سعر الفاتورة (unit_sale_price) هو الحقيقة؛ سعر الكتالوج للمقارنة فقط.
--   * السعر المرجعي المتوقع = وسيط (median) سعر بيع المنتج في كل بنوده،
--     ولازم 3 بنود على الأقل، وإلا price_flag = 'no_reference' (مبنخترعش مرجع).
--   * تنبيه السعر: 'high' لو السعر أعلى من المرجع بـ 50%+، 'low' لو أقل بـ 50%+.
--   * الربح بس لما cost_known = true. البند اليدوي (من غير product_id) تكلفته
--     صفر في الأصل: line_cost / line_profit = NULL و price_flag = 'not_applicable'.
--   * الهامش: عالي >= 40%، عادي 20-40%، منخفض < 20%.
-- =====================================================================
CREATE TABLE mart.a2_line_facts AS
WITH base AS (
    SELECT ii.id AS line_id, ii.invoice_id, i.invoice_number, i.invoice_date,
           i.month_start, i.week_start, i.customer_type, i.is_test_customer,
           ii.product_id, ii.product_name_clean, ii.product_name_normalized,
           ii.quantity, ii.unit_sale_price, ii.unit_cost_price, ii.line_total,
           ii.cost_known, ii.line_cost, ii.line_profit
    FROM clean.invoice_items_profit ii
    JOIN mart.a1_invoices i ON i.invoice_id = ii.invoice_id AND NOT i.is_cancelled
),
ref AS (   -- السعر المرجعي لكل منتج (3 بنود فأكتر)
    SELECT product_id, COUNT(*) AS reference_lines,
           (percentile_cont(0.5) WITHIN GROUP (ORDER BY unit_sale_price))::numeric AS reference_price
    FROM base WHERE product_id IS NOT NULL
    GROUP BY product_id HAVING COUNT(*) >= 3
),
j AS (
    SELECT b.*, r.reference_price, r.reference_lines,
           p.sale_price AS catalog_price,
           CASE WHEN b.cost_known AND b.line_total > 0 THEN 100.0 * b.line_profit / b.line_total END AS line_margin_pct
    FROM base b
    LEFT JOIN ref r ON r.product_id = b.product_id
    LEFT JOIN clean.products p ON p.id = b.product_id
)
SELECT
    line_id, invoice_id, invoice_number, invoice_date, month_start, week_start,
    customer_type, is_test_customer,
    product_id,
    product_name_clean   AS product_name,
    product_name_normalized AS product_name_key,
    (product_id IS NOT NULL) AS has_product_link,
    quantity,
    unit_sale_price,
    CASE WHEN cost_known THEN unit_cost_price END AS unit_cost_price,
    line_total           AS line_revenue,
    cost_known,
    ROUND(line_cost, 2)   AS line_cost,
    ROUND(line_profit, 2) AS line_profit,
    ROUND(line_margin_pct, 2) AS line_margin_pct,
    CASE WHEN NOT cost_known THEN 'unknown'
         WHEN line_margin_pct >= 40 THEN 'high'
         WHEN line_margin_pct >= 20 THEN 'normal'
         ELSE 'low' END AS margin_band,
    (cost_known AND unit_cost_price > unit_sale_price) AS is_loss_line,
    ROUND(reference_price, 2) AS reference_price,
    reference_lines,
    ROUND(100.0 * (unit_sale_price / NULLIF(reference_price, 0) - 1), 2) AS price_deviation_pct,
    CASE WHEN product_id IS NULL THEN 'not_applicable'
         WHEN reference_price IS NULL OR reference_price = 0 THEN 'no_reference'
         WHEN unit_sale_price >= reference_price * 1.5 THEN 'high'
         WHEN unit_sale_price <= reference_price * 0.5 THEN 'low'
         ELSE 'normal' END AS price_flag,
    ROUND(CASE WHEN reference_price > 0 AND (unit_sale_price >= reference_price * 1.5 OR unit_sale_price <= reference_price * 0.5)
               THEN (unit_sale_price - reference_price) * quantity END, 2) AS revenue_vs_reference,
    catalog_price,
    ROUND(100.0 * (unit_sale_price / NULLIF(catalog_price, 0) - 1), 2) AS gap_vs_catalog_pct
FROM j
ORDER BY line_id;

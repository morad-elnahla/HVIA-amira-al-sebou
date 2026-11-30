-- =====================================================================
-- mart.a2_cost_analysis | تحليل التكلفة لكل منتج (صف لكل منتج × نطاق عملاء)
-- بيحسب إيه؟  إجمالي تكلفة المنتج وحصته من إجمالي التكلفة (وترتيب باريتو التراكمي)،
--             متوسط/أقل/أعلى تكلفة وحدة، تغيّر التكلفة، وتفصيل الوحدة:
--             سعر البيع = تكلفة + ربح، ونسبة التكلفة من السعر.
-- ليه؟        قسم Cost Analysis. مهم: الداتا فيها تكلفة وحدة واحدة فقط، مفيش
--             تقسيم خامات/تغليف/أخرى، فمتخترعش التقسيم ده في الواجهة.
-- =====================================================================
CREATE TABLE mart.a2_cost_analysis AS
WITH scopes(customer_scope) AS (VALUES ('all'), ('excl_test')),
agg AS (
    SELECT s.customer_scope, l.product_id,
           SUM(l.line_cost)        AS total_cost,
           SUM(l.line_revenue)     AS revenue,
           SUM(l.quantity)         AS qty,
           MIN(l.unit_cost_price)  AS min_unit_cost,
           MAX(l.unit_cost_price)  AS max_unit_cost
    FROM scopes s
    JOIN mart.a2_line_facts l ON l.has_product_link AND l.cost_known
                             AND (s.customer_scope = 'all' OR NOT l.is_test_customer)
    GROUP BY s.customer_scope, l.product_id
),
r AS (
    SELECT a.*,
           100.0 * a.total_cost / SUM(a.total_cost) OVER (PARTITION BY a.customer_scope) AS cost_share_pct,
           RANK() OVER (PARTITION BY a.customer_scope ORDER BY a.total_cost DESC, a.product_id) AS cost_rank
    FROM agg a
)
SELECT
    r.customer_scope, r.product_id, p.name_clean AS product_name, r.cost_rank,
    ROUND(r.total_cost, 2)  AS total_cost,
    ROUND(r.cost_share_pct, 2) AS cost_share_pct,
    ROUND(SUM(r.cost_share_pct) OVER (PARTITION BY r.customer_scope ORDER BY r.cost_rank
                                      ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW), 2) AS cumulative_cost_share_pct,
    r.qty,
    ROUND(r.total_cost / NULLIF(r.qty, 0), 2) AS avg_unit_cost,
    r.min_unit_cost, r.max_unit_cost,
    (r.min_unit_cost <> r.max_unit_cost) AS unit_cost_varies,
    ROUND(r.revenue / NULLIF(r.qty, 0), 2) AS avg_unit_price,
    ROUND((r.revenue - r.total_cost) / NULLIF(r.qty, 0), 2) AS avg_unit_profit,
    ROUND(100.0 * r.total_cost / NULLIF(r.revenue, 0), 2) AS cost_to_price_pct
FROM r JOIN clean.products p ON p.id = r.product_id
ORDER BY r.customer_scope DESC, r.cost_rank;

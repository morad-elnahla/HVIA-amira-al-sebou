-- =====================================================================
-- mart.a2_unknown_profit_items | البنود اللي ربحها "غير قابل للحساب"
-- بيحسب إيه؟  البنود اليدوية (من غير product_id، تكلفتها صفر في الأصل) متجمعة بالاسم
--             الموحّد: عدد البنود، الكمية، الإيراد، متوسط/أقل/أعلى سعر.
-- ليه؟        قاعدة 8: نعرضهم منفصلين، مش بنحسب لهم ربح ولا بنخترع تكلفة.
--             عمود profit دايمًا NULL، و profit_status يشرح السبب.
-- ملاحظة:     312 بند في الفواتير غير الملغاة (الـ 324 بند فيهم 12 بند على فواتير ملغاة).
-- =====================================================================
CREATE TABLE mart.a2_unknown_profit_items AS
WITH scopes(customer_scope) AS (VALUES ('all'), ('excl_test')),
agg AS (
    SELECT s.customer_scope, l.product_name_key,
           MIN(l.product_name)            AS product_name,
           COUNT(*)                       AS lines,
           SUM(l.quantity)                AS qty,
           SUM(l.line_revenue)            AS revenue,
           MIN(l.unit_sale_price)         AS min_unit_price,
           MAX(l.unit_sale_price)         AS max_unit_price
    FROM scopes s
    JOIN mart.a2_line_facts l ON NOT l.cost_known AND (s.customer_scope = 'all' OR NOT l.is_test_customer)
    GROUP BY s.customer_scope, l.product_name_key
)
SELECT
    customer_scope, product_name_key, product_name, lines, qty,
    ROUND(revenue, 2) AS revenue,
    ROUND(revenue / NULLIF(qty, 0), 2) AS avg_unit_price,
    min_unit_price, max_unit_price,
    NULL::numeric AS profit,
    'غير قابل للحساب: بند يدوي بدون product_id وتكلفته مجهولة' AS profit_status,
    ROUND(100.0 * revenue / SUM(revenue) OVER (PARTITION BY customer_scope), 2) AS revenue_share_pct,
    RANK() OVER (PARTITION BY customer_scope ORDER BY revenue DESC, product_name_key) AS revenue_rank
FROM agg
ORDER BY customer_scope DESC, revenue_rank;

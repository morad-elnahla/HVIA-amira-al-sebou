-- =====================================================================
-- mart.a2_profit_trend | الربح عبر الزمن (أسبوع / شهر) مع تغطية التكلفة
-- بيحسب إيه؟  لكل فترة: إيراد كل البنود، الإيراد معروف التكلفة، التكلفة، الربح،
--             الهامش على المعروف، وتغطية التكلفة = إيراد معروف / إيراد كل البنود.
-- ليه؟        يمنع قراءة الربح غلط: لازم تغطية التكلفة تتعرض جنب كل نقطة.
-- ملاحظة:     إيراد البنود قبل خصم الفاتورة (الخصم على مستوى الفاتورة مش البند).
-- =====================================================================
CREATE TABLE mart.a2_profit_trend AS
WITH scopes(customer_scope) AS (VALUES ('all'), ('excl_test')),
periods(period_type) AS (VALUES ('week'), ('month')),
x AS (
    SELECT s.customer_scope, p.period_type,
           CASE p.period_type WHEN 'week' THEN l.week_start ELSE l.month_start END AS period_start,
           l.*
    FROM scopes s CROSS JOIN periods p
    JOIN mart.a2_line_facts l ON s.customer_scope = 'all' OR NOT l.is_test_customer
)
SELECT
    customer_scope, period_type, period_start,
    COUNT(*)                                                AS lines_total,
    COUNT(*) FILTER (WHERE cost_known)                      AS lines_cost_known,
    COUNT(*) FILTER (WHERE NOT cost_known)                  AS lines_cost_unknown,
    ROUND(SUM(line_revenue), 2)                             AS revenue_all_lines,
    ROUND(COALESCE(SUM(line_revenue) FILTER (WHERE cost_known), 0), 2) AS revenue_cost_known,
    ROUND(COALESCE(SUM(line_cost), 0), 2)                   AS cost_known_total,
    ROUND(COALESCE(SUM(line_profit), 0), 2)                 AS profit_known,
    ROUND(100.0 * SUM(line_profit) / NULLIF(SUM(line_revenue) FILTER (WHERE cost_known), 0), 2) AS margin_known_pct,
    ROUND(100.0 * COALESCE(SUM(line_revenue) FILTER (WHERE cost_known), 0) / NULLIF(SUM(line_revenue), 0), 2) AS cost_coverage_pct,
    ROUND(COALESCE(SUM(line_revenue) FILTER (WHERE NOT cost_known), 0), 2) AS revenue_cost_unknown
FROM x
GROUP BY customer_scope, period_type, period_start
ORDER BY customer_scope DESC, period_type, period_start;

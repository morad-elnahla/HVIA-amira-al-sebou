-- =====================================================================
-- mart.a1_rep_summary | أداء المندوبين (صف لكل مندوب × نطاق عملاء)
-- بيحسب إيه؟  أوردرات، مبيعات، متوسط الأوردر، تحصيلات، متبقي، ملغاة،
--             حصة المندوب من المبيعات، وترتيبه.
-- ليه؟        مؤشر "Sales Reps" + رسم أعمدة مقارنة.
-- ملاحظة:     المندوبين 5 و 6 اسمهم "اميره السبوع" (غالبًا نفس الشخص، ISS-052).
--             ما دمجناهمش (قرار مفتوح)، بس علّمناهم possible_duplicate_rep = true.
-- =====================================================================
CREATE TABLE mart.a1_rep_summary AS
WITH scopes(customer_scope) AS (VALUES ('all'), ('excl_test')),
reps AS (
    SELECT sp.id AS rep_id, sp.name_clean AS rep_name, sp.active AS rep_is_active,
           b.name AS rep_branch_name,
           (COUNT(*) OVER (PARTITION BY sp.name_normalized) > 1) AS possible_duplicate_rep
    FROM clean.sales_people sp
    LEFT JOIN clean.branches b ON b.id = sp.branch_id
),
agg AS (
    SELECT s.customer_scope, r.*,
           COUNT(i.invoice_id) FILTER (WHERE NOT i.is_cancelled)                  AS orders,
           COALESCE(SUM(i.net_amount) FILTER (WHERE NOT i.is_cancelled), 0)       AS sales_net,
           COALESCE(SUM(i.collected_amount) FILTER (WHERE NOT i.is_cancelled), 0) AS collections,
           COALESCE(SUM(i.remaining_amount_active), 0)                            AS outstanding,
           COUNT(i.invoice_id) FILTER (WHERE i.is_cancelled)                      AS cancelled_orders,
           COALESCE(SUM(i.net_amount) FILTER (WHERE i.is_cancelled), 0)           AS cancelled_value
    FROM scopes s CROSS JOIN reps r
    LEFT JOIN mart.a1_invoices i
           ON i.rep_id = r.rep_id AND (s.customer_scope = 'all' OR NOT i.is_test_customer)
    GROUP BY s.customer_scope, r.rep_id, r.rep_name, r.rep_is_active, r.rep_branch_name, r.possible_duplicate_rep
)
SELECT
    customer_scope, rep_id, rep_name, rep_is_active, rep_branch_name, possible_duplicate_rep,
    orders,
    ROUND(sales_net, 2)    AS sales_net,
    ROUND(sales_net / NULLIF(orders, 0), 2)                                    AS avg_order_value,
    ROUND(collections, 2)  AS collections,
    ROUND(outstanding, 2)  AS outstanding,
    cancelled_orders,
    ROUND(cancelled_value, 2) AS cancelled_value,
    ROUND(100.0 * sales_net / NULLIF(SUM(sales_net) OVER (PARTITION BY customer_scope), 0), 2) AS sales_share_pct,
    RANK() OVER (PARTITION BY customer_scope ORDER BY sales_net DESC)          AS rank_by_sales
FROM agg
ORDER BY customer_scope DESC, rank_by_sales, rep_id;

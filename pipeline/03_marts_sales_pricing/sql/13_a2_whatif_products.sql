-- =====================================================================
-- mart.a2_whatif_products | سيناريو What-If لكل منتج (جاهز مسبقًا)
-- بيحسب إيه؟  لو سعر البيع اتغيّر بنسبة (-20% ... +30%) والتكلفة ثابتة والكمية ثابتة:
--             السعر الجديد، الإيراد، الربح، الهامش، الشريحة، والفرق عن الوضع الحالي.
-- ليه؟        سلايدر What-If في الواجهة بيختار سيناريو من الجدول (بدون حساب).
-- طريقة الحساب: الإيراد الجديد = الإيراد الفعلي × (1 + النسبة)، والتكلفة الفعلية
--             زي ما هي، فسيناريو 0% بيطابق الربح الفعلي بالظبط (من غير فروق تقريب).
-- افتراض:     مفيش مرونة طلب (الكمية ثابتة)؛ ده تقدير بسيط مش توقع.
--             المنتجات اللي إيرادها 0 مستبعدة (الهامش غير معرّف).
-- =====================================================================
CREATE TABLE mart.a2_whatif_products AS
WITH steps(scenario_pct) AS (
    VALUES (-20), (-15), (-10), (-5), (0), (5), (10), (15), (20), (25), (30)
),
x AS (
    SELECT p.customer_scope, p.product_id, p.product_name, p.qty,
           p.avg_unit_price, p.avg_unit_cost, p.revenue, p.cost, p.profit,
           st.scenario_pct,
           p.revenue * (1 + st.scenario_pct / 100.0) AS new_revenue
    FROM mart.a2_product_margin p CROSS JOIN steps st
    WHERE p.revenue > 0
)
SELECT
    customer_scope, product_id, product_name, scenario_pct, qty,
    avg_unit_price                                  AS base_unit_price,
    ROUND(avg_unit_price * (1 + scenario_pct / 100.0), 2) AS new_unit_price,
    avg_unit_cost,
    ROUND(new_revenue, 2)                           AS new_revenue,
    ROUND(new_revenue - cost, 2)                    AS new_profit,
    ROUND(100.0 * (new_revenue - cost) / new_revenue, 2) AS new_margin_pct,
    CASE WHEN 100.0 * (new_revenue - cost) / new_revenue >= 40 THEN 'high'
         WHEN 100.0 * (new_revenue - cost) / new_revenue >= 20 THEN 'normal'
         ELSE 'low' END                             AS new_margin_band,
    ROUND(profit, 2)                                AS base_profit,
    ROUND(new_revenue - cost - profit, 2)           AS profit_delta
FROM x
ORDER BY customer_scope DESC, product_id, scenario_pct;

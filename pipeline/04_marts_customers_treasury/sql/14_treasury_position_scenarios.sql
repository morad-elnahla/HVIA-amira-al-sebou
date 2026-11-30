-- =====================================================================
-- mart_s4.treasury_position_scenarios | Cash Position بثلاث صيغ جنب بعض (+ حالة حساسية)
-- بيحسب إيه؟  الرصيد = تحصيلات الفواتير (payments_effective) + إضافات الخزنة - المصروفات.
--   A كما في الداتا                      : كل إضافات الخزنة (115 صف)
--   B بعد استبعاد الـ flags الواضحة      : من غير flag_outlier (المليونيات) و flag_suspicious (السالب/الصفر)
--   C بعد استبعاد المحتمل عدّه مرتين     : B + من غير الـ 66 صف flag_possible_double_count
--   C_alt (حساسية)                       : B + استبعاد Matched و Probable فقط من الـ 66
-- ليه؟        ما فيش رصيد واحد "حقيقي": الفرق بين الصيغ هو حجم عدم اليقين. الواجهة تعرضهم جنب بعض.
-- ملاحظات:    المصروفات كلها cash. المرتجعات المحتملة (2,315) داخل المصروفات أصلًا ومش بتتعدّل.
--             رصيد أول المدة = صفر (صف "رصيد اول المده" بمبلغ 0).
-- =====================================================================
CREATE TABLE mart_s4.treasury_position_scenarios AS
WITH rec AS (
    SELECT sum(amount) AS receipts_total,
           sum(amount) FILTER (WHERE method = 'cash')     AS receipts_cash,
           sum(amount) FILTER (WHERE method = 'instapay') AS receipts_instapay,
           sum(amount) FILTER (WHERE method = 'wallet')   AS receipts_wallet,
           count(*) AS receipts_rows
    FROM clean.payments_effective
),
exp AS (SELECT sum(amount) AS expenses_total, count(*) AS expenses_rows,
               sum(amount) FILTER (WHERE method = 'cash') AS expenses_cash FROM clean.expenses),
sc(scenario_code, scenario_order, scenario_name_ar, description_ar, is_sensitivity) AS (VALUES
    ('A',     1, 'أ) كما في الداتا',                   'كل إضافات الخزنة بدون أي استبعاد', false),
    ('B',     2, 'ب) بعد استبعاد الـ flags الواضحة',    'من غير المليونيات (outlier) والمبالغ السالبة/الصفر', false),
    ('C',     3, 'ج) بعد استبعاد المحتمل عدّه مرتين',   'ب + من غير 66 صف "باقي أوردر/تحصيل" المعلّمين احتمال عدّ مزدوج', false),
    ('C_alt', 4, 'ج-بديل) استبعاد Matched و Probable فقط', 'ب + استبعاد الصفوف اللي لقينا لها دفعة مشابهة فقط (حالة حساسية)', true)),
add_rows AS (
    SELECT sc.scenario_code, t.id, t.amount, t.method
    FROM sc
    JOIN clean.treasury_additions t ON
         CASE sc.scenario_code
              WHEN 'A' THEN true
              WHEN 'B' THEN NOT t.flag_outlier AND NOT t.flag_suspicious
              WHEN 'C' THEN NOT t.flag_outlier AND NOT t.flag_suspicious AND NOT t.flag_possible_double_count
              WHEN 'C_alt' THEN NOT t.flag_outlier AND NOT t.flag_suspicious
                   AND NOT EXISTS (SELECT 1 FROM mart_s4.treasury_reconciliation_detail d
                                   WHERE d.treasury_id = t.id AND d.match_status IN ('Matched', 'Probable'))
         END
),
add_agg AS (
    SELECT scenario_code, sum(amount) AS additions_amount, count(*) AS additions_rows,
           sum(amount) FILTER (WHERE method = 'cash') AS additions_cash
    FROM add_rows GROUP BY scenario_code
),
tot AS (SELECT sum(amount) AS all_additions, count(*) AS all_rows FROM clean.treasury_additions)
SELECT sc.scenario_code, sc.scenario_order, sc.scenario_name_ar, sc.description_ar, sc.is_sensitivity,
       rec.receipts_total,
       rec.receipts_cash, rec.receipts_instapay, rec.receipts_wallet,
       a.additions_amount, a.additions_rows,
       (tot.all_additions - a.additions_amount)   AS additions_excluded_amount,
       (tot.all_rows - a.additions_rows)          AS additions_excluded_rows,
       exp.expenses_total,
       (rec.receipts_total + a.additions_amount - exp.expenses_total) AS cash_position,
       (rec.receipts_total + a.additions_amount - exp.expenses_total)
         - (rec.receipts_total + (SELECT additions_amount FROM add_agg WHERE scenario_code = 'A') - exp.expenses_total) AS diff_vs_a,
       (rec.receipts_cash + COALESCE(a.additions_cash, 0) - exp.expenses_cash) AS cash_only_position
FROM sc
JOIN add_agg a USING (scenario_code)
CROSS JOIN rec CROSS JOIN exp CROSS JOIN tot
ORDER BY sc.scenario_order;

-- =====================================================================
-- mart_s4.treasury_match_placebo | اختبار "الصدفة": كام تطابق ضعيف ممكن يطلع من غير أي علاقة حقيقية؟
-- بيحسب إيه؟  بنكرر نفس قاعدة المطابقة بعد ما نزحزح تاريخ صفوف الخزنة بعدد أيام (±3..±21)،
--             لو عدد "Probable" الحقيقي قريب من المزحزح، يبقى التطابق غالبًا صدفة.
-- ليه؟        فيه 9 لـ 38 دفعة كل يوم، فمبلغ قريب بنسبة 0.5% بيطلع بالصدفة. لازم المستخدم يشوف ده.
-- أنواع الصفوف: real (الإزاحة 0) | placebo (إزاحة) | placebo_avg (متوسط الـ placebo).
-- ملحوظة:     الإزاحات الكبيرة قرب حدود الفترة بتقلل الفرص شوية (أثر الحافة).
-- =====================================================================
CREATE TABLE mart_s4.treasury_match_placebo AS
WITH t AS (
    SELECT id, amount, (created_at AT TIME ZONE 'Africa/Cairo')::date AS d
    FROM clean.treasury_additions
    WHERE flag_possible_double_count AND amount > 0 AND NOT flag_outlier
),
p AS (SELECT amount, (paid_at AT TIME ZONE 'Africa/Cairo')::date AS d FROM clean.payments_effective),
s(shift_days) AS (VALUES (-21), (-14), (-10), (-7), (-3), (0), (3), (7), (10), (14), (21)),
res AS (
    SELECT s.shift_days,
           count(*) AS rows_tested,
           count(*) FILTER (WHERE EXISTS (SELECT 1 FROM p WHERE p.d BETWEEN t.d + s.shift_days - 1 AND t.d + s.shift_days + 1
                                            AND abs(p.amount - t.amount) <= 0.01)) AS exact_hits,
           count(*) FILTER (WHERE EXISTS (SELECT 1 FROM p WHERE p.d BETWEEN t.d + s.shift_days - 1 AND t.d + s.shift_days + 1
                                            AND abs(p.amount - t.amount) <= greatest(1, 0.005 * t.amount))) AS near_amount_hits
    FROM t CROSS JOIN s
    GROUP BY s.shift_days
)
SELECT CASE WHEN shift_days = 0 THEN 'real' ELSE 'placebo' END AS row_type,
       shift_days, rows_tested, exact_hits, near_amount_hits,
       round(100.0 * near_amount_hits / rows_tested, 1) AS near_amount_hits_pct
FROM res
UNION ALL
SELECT 'placebo_avg', NULL, max(rows_tested), round(avg(exact_hits), 1), round(avg(near_amount_hits), 1),
       round(100.0 * avg(near_amount_hits) / max(rows_tested), 1)
FROM res WHERE shift_days <> 0
ORDER BY 1 DESC, 2 NULLS LAST;

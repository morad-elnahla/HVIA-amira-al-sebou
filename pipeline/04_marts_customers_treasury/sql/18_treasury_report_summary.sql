-- =====================================================================
-- mart_s4.treasury_report_summary | بنود التقارير الثلاثة (Accounting / Treasury / Reconciliation)
-- بيحسب إيه؟  أسطر جاهزة (تقرير، قسم، بند، مبلغ، عدد صفوف) مسحوبة من جداول mart_s4 + clean.
-- ليه؟        الواجهة تعرض التقارير الثلاثة من غير أي حساب. كل بند معاه ملاحظة.
-- =====================================================================
CREATE TABLE mart_s4.treasury_report_summary AS
WITH l(report_name, section, line_order, line_label_ar, amount, row_count, note_ar) AS (
    -- Accounting Summary: التحصيلات والمصروفات والرصيد بالصيغ الثلاث
    SELECT 'Accounting Summary', 'receipts', 1, 'التحصيلات الفعلية من الفواتير (payments_effective)',
           s.receipts_total, (SELECT count(*) FROM clean.payments_effective), 'من غير 3 دفعات مكررة على فواتير ملغاة'
    FROM mart_s4.treasury_position_scenarios s WHERE s.scenario_code = 'A'
    UNION ALL
    SELECT 'Accounting Summary', 'receipts', 2, 'دفعات مكررة على فواتير ملغاة (مستبعدة)',
           (SELECT sum(amount) FROM clean.payments WHERE is_duplicate_of_cancelled),
           (SELECT count(*) FROM clean.payments WHERE is_duplicate_of_cancelled), 'مستبعدة من التحصيل الفعلي'
    UNION ALL
    SELECT 'Accounting Summary', 'payments_out', 3, 'المصروفات (Payments)', s.expenses_total,
           (SELECT count(*) FROM clean.expenses), 'كلها cash'
    FROM mart_s4.treasury_position_scenarios s WHERE s.scenario_code = 'A'
    UNION ALL
    SELECT 'Accounting Summary', 'refunds', 4, 'مرتجعات مسجّلة (جدول refunds)', 0, (SELECT count(*) FROM clean.refunds), 'الجدول فاضي'
    UNION ALL
    SELECT 'Accounting Summary', 'refunds', 5, 'مرتجعات محتملة داخل المصروفات (غير مؤكدة)',
           (SELECT sum(amount) FROM mart_s4.treasury_possible_refunds), (SELECT count(*) FROM mart_s4.treasury_possible_refunds),
           'مش متعدّلة؛ قرار إعادة التصنيف مفتوح'
    UNION ALL
    SELECT 'Accounting Summary', 'cash_position', 10 + s.scenario_order, 'رصيد الخزنة: ' || s.scenario_name_ar,
           s.cash_position, s.additions_rows, 'إضافات الخزنة المضمّنة: ' || s.additions_amount::text
    FROM mart_s4.treasury_position_scenarios s
    -- Treasury Report: تفصيل الخزنة
    UNION ALL
    SELECT 'Treasury Report', 'receipts_by_method', 20 + row_number() OVER (ORDER BY method), 'تحصيلات فواتير - ' || method,
           sum(amount), count(*), 'payments_effective'
    FROM clean.payments_effective GROUP BY method
    UNION ALL
    SELECT 'Treasury Report', 'additions_flags', 30, 'إضافات الخزنة - كلها (كما في الداتا)', sum(amount), count(*), 'treasury_additions'
    FROM clean.treasury_additions
    UNION ALL
    SELECT 'Treasury Report', 'additions_flags', 31, 'إضافات - مبالغ outlier (1,000,000)', sum(amount), count(*), 'flag_outlier'
    FROM clean.treasury_additions WHERE flag_outlier
    UNION ALL
    SELECT 'Treasury Report', 'additions_flags', 32, 'إضافات - صفر/سالب', sum(amount), count(*), 'flag_suspicious'
    FROM clean.treasury_additions WHERE flag_suspicious
    UNION ALL
    SELECT 'Treasury Report', 'additions_flags', 33, 'إضافات - باقي أوردر/تحصيل (محتمل عدّ مزدوج) من غير outlier/سالب', sum(amount), count(*), 'flag_possible_double_count'
    FROM clean.treasury_additions WHERE flag_possible_double_count AND NOT flag_outlier AND NOT flag_suspicious
    UNION ALL
    SELECT 'Treasury Report', 'additions_flags', 34, 'إضافات - من غير أي علامة', sum(amount), count(*), 'مفيش flags'
    FROM clean.treasury_additions WHERE NOT flag_outlier AND NOT flag_suspicious AND NOT flag_possible_double_count
    -- Reconciliation Report: نتايج المطابقة وعدد الاشتباهات
    UNION ALL
    SELECT 'Reconciliation Report', 'match_status', 40 + status_order, 'مطابقة الـ 66 صف - ' || match_status_ar,
           amount_as_recorded, rows_count, 'اشتباه محتاج مراجعة، مش حكم نهائي'
    FROM mart_s4.treasury_reconciliation_summary
    UNION ALL
    SELECT 'Reconciliation Report', 'placebo', 50, 'متوسط تطابقات ضعيفة بالصدفة (placebo) من 58 صف',
           NULL, (SELECT near_amount_hits FROM mart_s4.treasury_match_placebo WHERE row_type = 'placebo_avg'),
           'الحقيقي: ' || (SELECT near_amount_hits FROM mart_s4.treasury_match_placebo WHERE row_type = 'real') || ' من 58'
    UNION ALL
    SELECT 'Reconciliation Report', 'mismatches', 60 + row_number() OVER (ORDER BY mismatch_type), 'اشتباهات - ' || max(mismatch_type_ar),
           sum(amount), count(*), mismatch_type
    FROM mart_s4.treasury_mismatches GROUP BY mismatch_type
)
SELECT report_name, section, line_order::int AS line_order, line_label_ar, amount, row_count, note_ar
FROM l ORDER BY report_name, line_order;

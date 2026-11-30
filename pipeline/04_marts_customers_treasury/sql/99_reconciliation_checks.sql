-- =====================================================================
-- mart_s4.reconciliation_checks | فحوصات القبول: كل رقم مقابل مصدره في clean (استعلام مستقل)
-- بيحسب إيه؟  لكل فحص: القيمة المتوقعة (من clean مباشرة) والفعلية (من mart_s4) والفرق والحالة.
-- ليه؟        إثبات إن مفيش عميل ضايع/متكرر، المجاميع بتطابق، والمطابقة = 66، والتحصيل = 923,747.50،
--             ومفيش تعديل في public أو clean أو audit (لقطة قبل/بعد بعدد الصفوف و md5).
-- الحالة:     PASS لو الفرق صفر، وإلا FAIL (run_pipeline.sh بيوقف لو فيه FAIL).
-- =====================================================================
CREATE TABLE mart_s4.reconciliation_checks (
    check_id    serial PRIMARY KEY,
    check_group text,
    check_name  text,
    expected    numeric,
    actual      numeric,
    difference  numeric,
    status      text
);

-- دالة مساعدة صغيرة: تسجّل فحص واحد
CREATE FUNCTION mart_s4.fn_check(grp text, nm text, expected numeric, actual numeric) RETURNS void
LANGUAGE sql AS $$
    INSERT INTO mart_s4.reconciliation_checks (check_group, check_name, expected, actual, difference, status)
    VALUES (grp, nm, expected, actual, actual - expected,
            CASE WHEN actual IS NOT DISTINCT FROM expected THEN 'PASS' ELSE 'FAIL' END);
$$;

-- ---------- لقطة "بعد" لإثبات عدم تعديل public/clean/audit ----------
CREATE TEMP TABLE _integrity_after AS SELECT * FROM mart_s4.fn_snapshot();

-- ---------- App 3: العملاء ----------
SELECT mart_s4.fn_check('app3_customers', 'عدد العملاء المحلّلين = عملاء لهم فاتورة غير ملغاة (clean)',
       (SELECT count(DISTINCT customer_id) FROM clean.invoices_active), (SELECT count(*) FROM mart_s4.customer_rfm));
SELECT mart_s4.fn_check('app3_customers', 'customer_id فريد (مفيش تكرار)',
       (SELECT count(*) FROM mart_s4.customer_rfm), (SELECT count(DISTINCT customer_id) FROM mart_s4.customer_rfm));
SELECT mart_s4.fn_check('app3_customers', 'العملاء المحلّلين + بدون مشتريات = كل العملاء (335)',
       (SELECT count(*) FROM clean.customers),
       (SELECT count(*) FROM mart_s4.customer_rfm) + (SELECT customers_without_purchases FROM mart_s4.repeat_purchase_summary WHERE customer_scope = 'all'));
SELECT mart_s4.fn_check('app3_customers', 'مجموع إيراد العملاء = مجموع total للفواتير غير الملغاة',
       (SELECT sum(total) FROM clean.invoices_active), (SELECT sum(monetary) FROM mart_s4.customer_rfm));
SELECT mart_s4.fn_check('app3_customers', 'مجموع الفواتير في customer_rfm = 396',
       (SELECT count(*) FROM clean.invoices_active), (SELECT sum(frequency) FROM mart_s4.customer_rfm));
SELECT mart_s4.fn_check('app3_customers', 'العملاء التجريبيين/الفاضيين المعلّمين (19 في clean.customers)',
       (SELECT count(*) FROM clean.customers WHERE COALESCE(name_normalized, '') = '' OR name_normalized = 'عميل تجريبي'),
       (SELECT count(*) FROM mart_s4.customer_rfm WHERE is_test_or_blank)
       + (SELECT count(*) FROM clean.customers c WHERE (COALESCE(c.name_normalized, '') = '' OR c.name_normalized = 'عميل تجريبي')
            AND NOT EXISTS (SELECT 1 FROM mart_s4.customer_rfm r WHERE r.customer_id = c.id)));
SELECT mart_s4.fn_check('app3_customers', 'إيراد العملاء التجريبيين/الفاضيين = 45,147',
       45147.00, (SELECT sum(monetary) FROM mart_s4.customer_rfm WHERE is_test_or_blank));
SELECT mart_s4.fn_check('app3_customers', 'مجموع عملاء الشرائح (all) = العملاء المحلّلين',
       (SELECT count(*) FROM mart_s4.customer_rfm),
       (SELECT sum(customers) FROM mart_s4.customer_segments_summary WHERE customer_scope = 'all'));
SELECT mart_s4.fn_check('app3_customers', 'مجموع عملاء الشرائح (excl_test) = المحلّلين من غير التجريبي',
       (SELECT count(*) FROM mart_s4.customer_rfm WHERE NOT is_test_or_blank),
       (SELECT sum(customers) FROM mart_s4.customer_segments_summary WHERE customer_scope = 'excl_test'));
SELECT mart_s4.fn_check('app3_customers', 'مجموع إيراد الشرائح (all) = إيراد العملاء',
       (SELECT sum(total) FROM clean.invoices_active),
       (SELECT sum(revenue) FROM mart_s4.customer_segments_summary WHERE customer_scope = 'all'));
SELECT mart_s4.fn_check('app3_customers', 'كل شريحة فيها عملاء فعلًا (عدد الشرائح الفاضية = 0)',
       0, (SELECT count(*) FROM mart_s4.customer_segments_summary WHERE customers = 0));
SELECT mart_s4.fn_check('app3_customers', 'مرة واحدة + متكررين = العملاء المحلّلين',
       (SELECT count(*) FROM mart_s4.customer_rfm),
       (SELECT one_time_customers + repeat_customers FROM mart_s4.repeat_purchase_summary WHERE customer_scope = 'all'));
SELECT mart_s4.fn_check('app3_customers', 'مجموع توزيع التكرار = العملاء المحلّلين',
       (SELECT count(*) FROM mart_s4.customer_rfm),
       (SELECT sum(customers) FROM mart_s4.repeat_frequency_distribution WHERE customer_scope = 'all'));
SELECT mart_s4.fn_check('app3_customers', 'مجموع مجموعات الـ retention = العملاء المحلّلين',
       (SELECT count(*) FROM mart_s4.customer_rfm),
       (SELECT sum(cohort_customers) FROM mart_s4.retention_cohorts WHERE customer_scope = 'all'));
SELECT mart_s4.fn_check('app3_customers', 'مجموع شبكة RFM = العملاء المحلّلين',
       (SELECT count(*) FROM mart_s4.customer_rfm),
       (SELECT sum(customers) FROM mart_s4.rfm_heatmap WHERE customer_scope = 'all'));
SELECT mart_s4.fn_check('app3_customers', 'صفوف customer_next_actions = العملاء المحلّلين',
       (SELECT count(*) FROM mart_s4.customer_rfm), (SELECT count(*) FROM mart_s4.customer_next_actions));
SELECT mart_s4.fn_check('app3_customers', 'التحصيل حسب الشريحة ووسيلة الدفع (all) = التحصيل الفعلي للفواتير غير الملغاة',
       (SELECT sum(p.amount) FROM clean.payments_effective p JOIN clean.invoices_active i ON i.id = p.invoice_id),
       (SELECT sum(collected_amount) FROM mart_s4.segment_payment_methods WHERE customer_scope = 'all'));
SELECT mart_s4.fn_check('app3_customers', 'العملاء ما اتدمجوش بالاسم: صفوف customer_rfm = ids فريدة (مش أسماء)',
       (SELECT count(DISTINCT customer_id) FROM mart_s4.customer_rfm), (SELECT count(*) FROM mart_s4.customer_rfm));

-- ---------- App 4: الخزنة ----------
SELECT mart_s4.fn_check('app4_treasury', 'التحصيلات الفعلية (payments_effective) = 923,747.50',
       923747.50, (SELECT sum(amount) FROM clean.payments_effective));
SELECT mart_s4.fn_check('app4_treasury', 'التحصيلات في سيناريو A = 923,747.50',
       923747.50, (SELECT receipts_total FROM mart_s4.treasury_position_scenarios WHERE scenario_code = 'A'));
SELECT mart_s4.fn_check('app4_treasury', 'الدفعات المكررة المستبعدة = 2,300 (3 دفعات)',
       2300.00, (SELECT sum(amount) FROM clean.payments WHERE is_duplicate_of_cancelled));
SELECT mart_s4.fn_check('app4_treasury', 'payments - المكرر = payments_effective',
       (SELECT sum(amount) FROM clean.payments) - 2300.00, (SELECT sum(amount) FROM clean.payments_effective));
SELECT mart_s4.fn_check('app4_treasury', 'التحصيل الفعلي = paid_amount للفواتير غير الملغاة',
       (SELECT sum(paid_amount) FROM clean.invoices_active), (SELECT sum(amount) FROM clean.payments_effective));
SELECT mart_s4.fn_check('app4_treasury', 'مجموع إضافات الخزنة = 3,214,982.42',
       3214982.42, (SELECT sum(amount) FROM clean.treasury_additions));
SELECT mart_s4.fn_check('app4_treasury', 'عدد صفوف flag_possible_double_count = 66',
       66, (SELECT count(*) FROM clean.treasury_additions WHERE flag_possible_double_count));
SELECT mart_s4.fn_check('app4_treasury', 'صفوف flag_outlier = 3 ومجموعها 3,000,000',
       3000000.00, (SELECT sum(amount) FROM clean.treasury_additions WHERE flag_outlier));
SELECT mart_s4.fn_check('app4_treasury', 'صفوف flag_suspicious = 11',
       11, (SELECT count(*) FROM clean.treasury_additions WHERE flag_suspicious));
SELECT mart_s4.fn_check('app4_treasury', 'صفوف المطابقة (detail) = 66',
       66, (SELECT count(*) FROM mart_s4.treasury_reconciliation_detail));
SELECT mart_s4.fn_check('app4_treasury', 'Matched + Probable + Unmatched = 66',
       66, (SELECT sum(rows_count) FROM mart_s4.treasury_reconciliation_summary));
SELECT mart_s4.fn_check('app4_treasury', 'مجموع مبالغ المطابقة = مبالغ الـ 66 صف في treasury_additions',
       (SELECT sum(amount) FROM clean.treasury_additions WHERE flag_possible_double_count),
       (SELECT sum(amount_as_recorded) FROM mart_s4.treasury_reconciliation_summary));
SELECT mart_s4.fn_check('app4_treasury', 'كل دفعة مرشّحة اتاخدت لصف واحد بس (one-to-one)',
       0, (SELECT count(*) FROM (SELECT candidate_payment_id FROM mart_s4.treasury_reconciliation_detail
                                 WHERE candidate_payment_id IS NOT NULL GROUP BY 1 HAVING count(*) > 1) x));
SELECT mart_s4.fn_check('app4_treasury', 'كل Unmatched له سبب (unmatched_reason)',
       0, (SELECT count(*) FROM mart_s4.treasury_reconciliation_detail WHERE match_status = 'Unmatched' AND unmatched_reason IS NULL));
SELECT mart_s4.fn_check('app4_treasury', 'سيناريو A: الإضافات = كل الخزنة',
       3214982.42, (SELECT additions_amount FROM mart_s4.treasury_position_scenarios WHERE scenario_code = 'A'));
SELECT mart_s4.fn_check('app4_treasury', 'سيناريو B: الإضافات = من غير outlier والسالب/الصفر (clean مباشرة)',
       (SELECT sum(amount) FROM clean.treasury_additions WHERE NOT flag_outlier AND NOT flag_suspicious),
       (SELECT additions_amount FROM mart_s4.treasury_position_scenarios WHERE scenario_code = 'B'));
SELECT mart_s4.fn_check('app4_treasury', 'سيناريو C: الإضافات = من غير أي علامة (clean مباشرة)',
       (SELECT sum(amount) FROM clean.treasury_additions WHERE NOT flag_outlier AND NOT flag_suspicious AND NOT flag_possible_double_count),
       (SELECT additions_amount FROM mart_s4.treasury_position_scenarios WHERE scenario_code = 'C'));
SELECT mart_s4.fn_check('app4_treasury', 'سيناريو A: الرصيد = تحصيلات + إضافات - مصروفات (clean مباشرة)',
       (SELECT sum(amount) FROM clean.payments_effective) + (SELECT sum(amount) FROM clean.treasury_additions) - (SELECT sum(amount) FROM clean.expenses),
       (SELECT cash_position FROM mart_s4.treasury_position_scenarios WHERE scenario_code = 'A'));
SELECT mart_s4.fn_check('app4_treasury', 'الحركة اليومية: مجموع التحصيلات = 923,747.50',
       923747.50, (SELECT sum(receipts_total) FROM mart_s4.treasury_cash_movement_daily));
SELECT mart_s4.fn_check('app4_treasury', 'الحركة اليومية: مجموع الإضافات (A) = 3,214,982.42',
       3214982.42, (SELECT sum(additions_a) FROM mart_s4.treasury_cash_movement_daily));
SELECT mart_s4.fn_check('app4_treasury', 'الحركة اليومية: مجموع المصروفات = مجموع expenses',
       (SELECT sum(amount) FROM clean.expenses), (SELECT sum(expenses_total) FROM mart_s4.treasury_cash_movement_daily));
SELECT mart_s4.fn_check('app4_treasury', 'التراكمي النهائي A/B/C = رصيد السيناريو',
       (SELECT sum(cash_position) FROM mart_s4.treasury_position_scenarios WHERE scenario_code IN ('A', 'B', 'C')),
       (SELECT cumulative_a + cumulative_b + cumulative_c FROM mart_s4.treasury_cash_movement_daily ORDER BY movement_date DESC LIMIT 1));
SELECT mart_s4.fn_check('app4_treasury', 'جدول refunds فاضي (مفيش مرتجعات مخترعة)',
       0, (SELECT count(*) FROM clean.refunds));
SELECT mart_s4.fn_check('app4_treasury', 'المرتجعات المحتملة = 7 صفوف',
       7, (SELECT count(*) FROM mart_s4.treasury_possible_refunds));
SELECT mart_s4.fn_check('app4_treasury', 'المرتجعات المحتملة = 2,315',
       2315.00, (SELECT sum(amount) FROM mart_s4.treasury_possible_refunds));
SELECT mart_s4.fn_check('app4_treasury', 'اشتباهات: outlier = 3',
       3, (SELECT count(*) FROM mart_s4.treasury_mismatches WHERE mismatch_type = 'outlier_amount'));
SELECT mart_s4.fn_check('app4_treasury', 'اشتباهات: صفر/سالب = 11',
       11, (SELECT count(*) FROM mart_s4.treasury_mismatches WHERE mismatch_type = 'non_positive_amount'));
SELECT mart_s4.fn_check('app4_treasury', 'اشتباهات: دفعات مكررة على ملغاة = 3',
       3, (SELECT count(*) FROM mart_s4.treasury_mismatches WHERE mismatch_type = 'duplicate_payment_cancelled'));
SELECT mart_s4.fn_check('app4_treasury', 'اشتباهات: لا يوجد حكم نهائي (is_final_verdict = true)',
       0, (SELECT count(*) FROM mart_s4.treasury_mismatches WHERE is_final_verdict));
SELECT mart_s4.fn_check('app4_treasury', 'placebo: عدد Probable الحقيقي = الجدول detail',
       (SELECT count(*) FROM mart_s4.treasury_reconciliation_detail WHERE match_status = 'Probable'),
       (SELECT near_amount_hits - exact_hits FROM mart_s4.treasury_match_placebo WHERE row_type = 'real'));

-- ---------- لا تعديل في public / clean / audit ----------
SELECT mart_s4.fn_check('no_touch', 'عدد الجداول في public+clean+audit (قبل = بعد)',
       (SELECT count(*) FROM mart_s4._integrity_before), (SELECT count(*) FROM _integrity_after));
SELECT mart_s4.fn_check('no_touch', 'جداول اختلف عدد صفوفها (لازم 0)',
       0, (SELECT count(*) FROM mart_s4._integrity_before b JOIN _integrity_after a USING (schema_name, table_name) WHERE a.row_count <> b.row_count));
SELECT mart_s4.fn_check('no_touch', 'جداول اختلف محتواها md5 (لازم 0)',
       0, (SELECT count(*) FROM mart_s4._integrity_before b JOIN _integrity_after a USING (schema_name, table_name) WHERE a.content_md5 <> b.content_md5));
SELECT mart_s4.fn_check('no_touch', 'إجمالي صفوف clean (قبل = بعد)',
       (SELECT sum(row_count) FROM mart_s4._integrity_before WHERE schema_name = 'clean'),
       (SELECT sum(row_count) FROM _integrity_after WHERE schema_name = 'clean'));
SELECT mart_s4.fn_check('no_touch', 'public فيه الـ 42 جدول الأصلي بس (مفيش جدول اتضاف)',
       42, (SELECT count(*) FROM _integrity_after WHERE schema_name = 'public'));

-- تنضيف: نشيل اللقطة والدوال المساعدة عشان mart_s4 يفضل نضيف
DROP TABLE mart_s4._integrity_before;
DROP FUNCTION mart_s4.fn_snapshot();
DROP FUNCTION mart_s4.fn_check(text, text, numeric, numeric);

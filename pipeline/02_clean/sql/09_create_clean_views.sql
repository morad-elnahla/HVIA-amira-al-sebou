-- ============================================================
-- 09_create_clean_views.sql
-- بيعمل إيه: Views جاهزة للتحليل (BI) فوق clean:
--   payments_effective   = الدفعات من غير المكررة على الفواتير الملغاة (قرار 2)
--   invoices_active      = الفواتير غير الملغاة
--   invoice_items_profit = بنود الفواتير + التكلفة والربح (الربح NULL لو cost_known = false)
--   treasury_flag_summary = ملخص الخزنة حسب العلامات (من غير استبعاد، القرار للمرحلة 4)
-- ليه: عشان مراحل التحليل اللي بعدها ما تضطرش تفتكر تستبعد صفوف بإيدها.
-- وإزاي: Views بس (مفيش بيانات اتحذفت أو اتغيّرت). وبنسجّل استبعاد الدفعات والبنود في audit.repair_log كـ EXCLUDE_IN_VIEW.
-- الخطوات الأربعة: (1) عدّ قبل (2) إنشاء الـ views (3) سجّل (4) تحقق
-- ============================================================
BEGIN;

-- ===== الخطوة 1: عدّ قبل =====
CREATE TEMP TABLE _fix ON COMMIT DROP AS
SELECT (SELECT count(*) FROM clean.payments)::int                          AS payments_total,
       (SELECT count(*) FROM clean.payments WHERE is_duplicate_of_cancelled)::int AS payments_excluded,
       (SELECT count(*) FROM clean.invoice_items)::int                     AS items_total,
       (SELECT count(*) FROM clean.invoice_items WHERE NOT cost_known)::int AS items_unknown_cost;

-- ===== الخطوة 2: طبّق (إنشاء الـ views) =====
CREATE VIEW clean.payments_effective AS
SELECT * FROM clean.payments WHERE NOT is_duplicate_of_cancelled;
COMMENT ON VIEW clean.payments_effective IS 'الدفعات الفعّالة: بتستبعد الدفعات المكررة على الفواتير الملغاة (5 و21 و39). استخدمه بدل clean.payments في أي مجموع تحصيل.';

CREATE VIEW clean.invoices_active AS
SELECT * FROM clean.invoices WHERE status <> 'CANCELLED';
COMMENT ON VIEW clean.invoices_active IS 'الفواتير غير الملغاة (status <> CANCELLED). استخدمه للإيراد.';

CREATE VIEW clean.invoice_items_profit AS
SELECT ii.*,
       i.status AS invoice_status,
       i.created_at AS invoice_created_at,
       CASE WHEN ii.cost_known THEN ii.quantity * ii.unit_cost_price END AS line_cost,
       CASE WHEN ii.cost_known THEN ii.line_total - ii.quantity * ii.unit_cost_price END AS line_profit
FROM clean.invoice_items ii
JOIN clean.invoices i ON i.id = ii.invoice_id;
COMMENT ON VIEW clean.invoice_items_profit IS 'بنود الفواتير مع line_cost و line_profit. الاتنين NULL لما cost_known = false (324 بند): الربح مش قابل للحساب. فلتر invoice_status <> CANCELLED للإيراد.';

CREATE VIEW clean.treasury_flag_summary AS
SELECT flag_outlier, flag_suspicious, flag_possible_double_count,
       count(*) AS rows, sum(amount) AS total_amount
FROM clean.treasury_additions
GROUP BY flag_outlier, flag_suspicious, flag_possible_double_count
ORDER BY flag_outlier DESC, flag_suspicious DESC, flag_possible_double_count DESC;
COMMENT ON VIEW clean.treasury_flag_summary IS 'ملخص الخزنة حسب العلامات. مفيش استبعاد: قرار الحكم على العدّ المزدوج للمرحلة 4.';

-- ===== الخطوة 3: سجّل =====
INSERT INTO audit.repair_log (issue_id, table_name, column_name, action, rows_affected, before_example, after_example, reason, script_name)
SELECT 'ISS-080', 'payments', 'is_duplicate_of_cancelled', 'EXCLUDE_IN_VIEW', payments_excluded,
       'clean.payments = ' || payments_total || ' صف',
       'clean.payments_effective = ' || (SELECT count(*) FROM clean.payments_effective) || ' صف',
       'الدفعات المكررة على الفواتير الملغاة بتتستبعد في view payments_effective وبتفضل في clean.payments (قرار 2)', '09_create_clean_views.sql'
FROM _fix;

INSERT INTO audit.repair_log (issue_id, table_name, column_name, action, rows_affected, before_example, after_example, reason, script_name)
SELECT 'ISS-011', 'invoice_items', 'line_profit', 'EXCLUDE_IN_VIEW', items_unknown_cost,
       'line_profit كان هيطلع = line_total (التكلفة 0) لـ ' || items_unknown_cost || ' بند',
       'invoice_items_profit.line_profit = NULL لـ ' || (SELECT count(*) FROM clean.invoice_items_profit WHERE line_profit IS NULL) || ' بند',
       'البنود اللي تكلفتها مجهولة بتطلع بربح NULL في الـ view بدل ربح وهمي (قرار 5)', '09_create_clean_views.sql'
FROM _fix;

-- ===== الخطوة 4: تحقق =====
DO $$
BEGIN
    IF (SELECT count(*) FROM clean.payments_effective) <> (SELECT count(*) FROM clean.payments) - 3 THEN
        RAISE EXCEPTION 'فشل التحقق: payments_effective لازم يشيل 3 دفعات بالظبط';
    END IF;
    IF (SELECT sum(amount) FROM clean.payments_effective) <> (SELECT sum(paid_amount) FROM clean.invoices_active) THEN
        RAISE EXCEPTION 'فشل التحقق: مجموع payments_effective لازم يطابق مجموع paid_amount للفواتير غير الملغاة';
    END IF;
    IF (SELECT count(*) FROM clean.invoice_items_profit) <> (SELECT count(*) FROM clean.invoice_items) THEN
        RAISE EXCEPTION 'فشل التحقق: invoice_items_profit لازم يحتفظ بكل البنود';
    END IF;
    IF (SELECT count(*) FROM clean.invoice_items_profit WHERE line_profit IS NULL) <> 324 THEN
        RAISE EXCEPTION 'فشل التحقق: لازم 324 بند بربح NULL';
    END IF;
    IF (SELECT count(*) FROM clean.invoices_active) <> (SELECT count(*) FROM clean.invoices WHERE status <> 'CANCELLED') THEN
        RAISE EXCEPTION 'فشل التحقق: invoices_active';
    END IF;
END $$;

COMMIT;

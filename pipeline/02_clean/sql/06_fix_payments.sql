-- ============================================================
-- 06_fix_payments.sql
-- بيصلّح إيه: الدفعات على الفواتير الملغاة (5 و21 و39) اللي اتكررت على الفواتير البديلة (6 و22 و51).
-- ليه: الفلوس دي بتتعدّ مرتين في مجموع الدفعات (إجمالي 2,300). قرار 2: ما نمسحش، نعلّم ونستبعد في view.
-- وإزاي: بنضيف is_duplicate_of_cancelled (+ أرقام الفاتورة والدفعة البديلة). الاستبعاد الفعلي بيتم في view clean.payments_effective (ملف 09).
-- الخطوات الأربعة: (1) عدّ الصفوف قبل  (2) طبّق  (3) سجّل في audit.repair_log  (4) تحقق بعد
-- ============================================================
BEGIN;

CREATE TEMP TABLE _fix (
    issue_id text, table_name text, column_name text, action text,
    rows_affected integer, sample_ids integer[], reason text,
    before_example text, after_example text
) ON COMMIT DROP;

-- ===== الخطوة 1: عدّ الصفوف المتأثرة (قبل التصليح) =====
-- ISS-080: payments.is_duplicate_of_cancelled  [FLAG]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-080', 'payments', 'is_duplicate_of_cancelled', 'FLAG',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.payments t WHERE t.invoice_id IN (SELECT id FROM clean.invoices WHERE replaced_by_invoice_id IS NOT NULL)
  AND EXISTS (SELECT 1 FROM clean.payments po JOIN clean.invoices ci ON ci.id = t.invoice_id
              WHERE po.invoice_id = ci.replaced_by_invoice_id AND po.amount = t.amount
                AND po.paid_at >= t.paid_at AND po.paid_at < t.paid_at + interval '3 days') ORDER BY id LIMIT 2) smp),
       'دفعة على فاتورة ملغاة اتكررت بنفس المبلغ على الفاتورة البديلة: اتعلّمت is_duplicate_of_cancelled. ما اتمسحتش (قرار 2)، والـ view payments_effective بيستبعدها'
FROM clean.payments t WHERE t.invoice_id IN (SELECT id FROM clean.invoices WHERE replaced_by_invoice_id IS NOT NULL)
  AND EXISTS (SELECT 1 FROM clean.payments po JOIN clean.invoices ci ON ci.id = t.invoice_id
              WHERE po.invoice_id = ci.replaced_by_invoice_id AND po.amount = t.amount
                AND po.paid_at >= t.paid_at AND po.paid_at < t.paid_at + interval '3 days');

-- ===== الخطوة 2: طبّق الإصلاح =====
ALTER TABLE clean.payments
    ADD COLUMN is_duplicate_of_cancelled boolean NOT NULL DEFAULT false,
    ADD COLUMN replacement_invoice_id integer,
    ADD COLUMN replacement_payment_id integer;

-- لكل دفعة على فاتورة ملغاة ليها بديلة: لاقي دفعة بنفس المبلغ على البديلة (خلال 3 أيام بعدها)
UPDATE clean.payments t
SET is_duplicate_of_cancelled = true,
    replacement_invoice_id = ci.replaced_by_invoice_id,
    replacement_payment_id = (SELECT min(po.id) FROM clean.payments po
                              WHERE po.invoice_id = ci.replaced_by_invoice_id AND po.amount = t.amount
                                AND po.paid_at >= t.paid_at AND po.paid_at < t.paid_at + interval '3 days')
FROM clean.invoices ci
WHERE ci.id = t.invoice_id AND ci.replaced_by_invoice_id IS NOT NULL
  AND EXISTS (SELECT 1 FROM clean.payments po WHERE po.invoice_id = ci.replaced_by_invoice_id AND po.amount = t.amount
              AND po.paid_at >= t.paid_at AND po.paid_at < t.paid_at + interval '3 days');

-- ===== الخطوة 3: سجّل في audit.repair_log (مثال قبل/بعد من أول صفين متأثرين) =====
UPDATE _fix f SET
    before_example = (SELECT string_agg('payment ' || t.id || ' on inv ' || t.invoice_id || ' amount=' || t.amount, ' | ' ORDER BY t.id) FROM clean.payments t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('is_duplicate_of_cancelled=' || t.is_duplicate_of_cancelled::text || ' replacement_payment=' || coalesce(t.replacement_payment_id::text, 'NULL'), ' | ' ORDER BY t.id) FROM clean.payments t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-080' AND f.column_name = 'is_duplicate_of_cancelled';

INSERT INTO audit.repair_log (issue_id, table_name, column_name, action, rows_affected, before_example, after_example, reason, script_name)
SELECT issue_id, table_name, column_name, action, rows_affected, before_example, after_example, reason, '06_fix_payments.sql'
FROM _fix ORDER BY issue_id, column_name;

-- ===== الخطوة 4: تحقق إن التصليح نجح (لو فشل بيوقّف الملف ويرجّع كل حاجة) =====
DO $$
BEGIN
    IF NOT ((SELECT count(*) FROM clean.payments WHERE is_duplicate_of_cancelled) = 3) THEN
        RAISE EXCEPTION 'فشل التحقق: 3 دفعات معلّمة بالظبط';
    END IF;
    IF NOT ((SELECT sum(amount) FROM clean.payments WHERE is_duplicate_of_cancelled) = 2300) THEN
        RAISE EXCEPTION 'فشل التحقق: مجموعها 2300 (1500 + 200 + 600)';
    END IF;
    IF NOT ((SELECT array_agg(id ORDER BY id) FROM clean.payments WHERE is_duplicate_of_cancelled) = ARRAY[6, 23, 41] AND (SELECT array_agg(replacement_payment_id ORDER BY id) FROM clean.payments WHERE is_duplicate_of_cancelled) = ARRAY[7, 24, 54]) THEN
        RAISE EXCEPTION 'فشل التحقق: الدفعات المعلّمة 6 و23 و41، وبديلاتها 7 و24 و54';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.payments p JOIN clean.invoices i ON i.id = p.invoice_id WHERE p.is_duplicate_of_cancelled AND i.status <> 'CANCELLED')) THEN
        RAISE EXCEPTION 'فشل التحقق: كل المعلّمين على فواتير ملغاة';
    END IF;
    IF NOT ((SELECT count(*) FROM clean.payments) = (SELECT count(*) FROM public.payments) AND NOT EXISTS (SELECT 1 FROM clean.payments c JOIN public.payments p USING (id) WHERE (c.invoice_id, c.amount, c.paid_at, c.method) IS DISTINCT FROM (p.invoice_id, p.amount, p.paid_at, p.method))) THEN
        RAISE EXCEPTION 'فشل التحقق: مفيش دفعة اتمسحت ولا اتغيّر مبلغها';
    END IF;
END $$;

COMMIT;

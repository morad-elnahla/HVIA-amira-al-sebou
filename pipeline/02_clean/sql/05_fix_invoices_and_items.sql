-- ============================================================
-- 05_fix_invoices_and_items.sql
-- بيصلّح إيه: بنود الفواتير من غير تكلفة معروفة (324 بند)، والفواتير الملغاة اللي ليها فاتورة بديلة (5->6 و21->22 و39->51).
-- ليه: الفاتورة هي الحقيقة التاريخية: ما بنغيّرش أي قيمة فيها (قرار 3). بس لازم نعلّم اللي ناقص التكلفة، ونوثّق علاقة الإلغاء بالبديلة.
-- وإزاي: بنضيف cost_known (false لو التكلفة صفر) من غير ما نخترع تكلفة، وreplaced_by_invoice_id / replaces_invoice_id لتوثيق الفاتورة البديلة. التحقق بيثبت إن كل مبلغ في الفواتير والبنود زي الأصل بالظبط.
-- الخطوات الأربعة: (1) عدّ الصفوف قبل  (2) طبّق  (3) سجّل في audit.repair_log  (4) تحقق بعد
-- ============================================================
BEGIN;

CREATE TEMP TABLE _fix (
    issue_id text, table_name text, column_name text, action text,
    rows_affected integer, sample_ids integer[], reason text,
    before_example text, after_example text
) ON COMMIT DROP;

-- ===== الخطوة 1: عدّ الصفوف المتأثرة (قبل التصليح) =====
CREATE TEMP TABLE _repl ON COMMIT DROP AS
SELECT DISTINCT ON (c.id) c.id AS cancelled_id, o.id AS replacement_id
FROM clean.invoices c
JOIN clean.invoices o  ON o.customer_id = c.customer_id AND o.id <> c.id AND o.status <> 'CANCELLED' AND o.total = c.total
JOIN clean.payments pc ON pc.invoice_id = c.id
JOIN clean.payments po ON po.invoice_id = o.id AND po.amount = pc.amount
                      AND po.paid_at >= pc.paid_at AND po.paid_at < pc.paid_at + interval '3 days'
WHERE c.status = 'CANCELLED' AND c.paid_amount > 0
ORDER BY c.id, o.id;

-- ISS-011: invoice_items.cost_known  [FLAG]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-011', 'invoice_items', 'cost_known', 'FLAG',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.invoice_items t WHERE t.unit_cost_price = 0 ORDER BY id LIMIT 2) smp),
       'تكلفة صفر (بنود يدوية من غير product_id): cost_known = false. ما اتخترعتش تكلفة (قرار 5). أي حساب ربح لازم يستبعدهم'
FROM clean.invoice_items t WHERE t.unit_cost_price = 0;

-- ISS-079: invoices.replaced_by_invoice_id  [FLAG]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-079', 'invoices', 'replaced_by_invoice_id', 'FLAG',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.invoices t WHERE t.id IN (SELECT cancelled_id FROM _repl) ORDER BY id LIMIT 2) smp),
       'فاتورة ملغاة عليها دفعات وليها فاتورة بديلة (نفس العميل والإجمالي): اتوثّقت في replaced_by_invoice_id. قيم الفاتورة ما اتغيّرتش (قرار 2)'
FROM clean.invoices t WHERE t.id IN (SELECT cancelled_id FROM _repl);

-- ISS-079: invoices.replaces_invoice_id  [FLAG]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-079', 'invoices', 'replaces_invoice_id', 'FLAG',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.invoices t WHERE t.id IN (SELECT replacement_id FROM _repl) ORDER BY id LIMIT 2) smp),
       'الفاتورة البديلة: replaces_invoice_id بيشاور على الفاتورة الملغاة اللي حلّت محلها. قيمها ما اتغيّرتش'
FROM clean.invoices t WHERE t.id IN (SELECT replacement_id FROM _repl);

-- ===== الخطوة 2: طبّق الإصلاح =====
-- invoice_items.cost_known: true لو التكلفة معروفة (> 0)، false لو صفر (مجهولة)
ALTER TABLE clean.invoice_items ADD COLUMN cost_known boolean;
UPDATE clean.invoice_items SET cost_known = (unit_cost_price > 0);

-- invoices: توثيق الفاتورة الملغاة وبديلتها (من غير تغيير أي قيمة مالية)
ALTER TABLE clean.invoices ADD COLUMN replaced_by_invoice_id integer, ADD COLUMN replaces_invoice_id integer;
UPDATE clean.invoices i SET replaced_by_invoice_id = r.replacement_id FROM _repl r WHERE r.cancelled_id = i.id;
UPDATE clean.invoices i SET replaces_invoice_id    = r.cancelled_id   FROM _repl r WHERE r.replacement_id = i.id;

-- ===== الخطوة 3: سجّل في audit.repair_log (مثال قبل/بعد من أول صفين متأثرين) =====
UPDATE _fix f SET
    before_example = (SELECT string_agg('item=' || t.id || ' cost=' || t.unit_cost_price, ' | ' ORDER BY t.id) FROM clean.invoice_items t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('cost_known=' || t.cost_known::text, ' | ' ORDER BY t.id) FROM clean.invoice_items t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-011' AND f.column_name = 'cost_known';
UPDATE _fix f SET
    before_example = (SELECT string_agg('inv=' || t.id || ' status=' || t.status || ' paid=' || t.paid_amount, ' | ' ORDER BY t.id) FROM clean.invoices t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('replaced_by_invoice_id=' || coalesce(t.replaced_by_invoice_id::text, 'NULL'), ' | ' ORDER BY t.id) FROM clean.invoices t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-079' AND f.column_name = 'replaced_by_invoice_id';
UPDATE _fix f SET
    before_example = (SELECT string_agg('inv=' || t.id || ' status=' || t.status || ' total=' || t.total, ' | ' ORDER BY t.id) FROM clean.invoices t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('replaces_invoice_id=' || coalesce(t.replaces_invoice_id::text, 'NULL'), ' | ' ORDER BY t.id) FROM clean.invoices t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-079' AND f.column_name = 'replaces_invoice_id';

INSERT INTO audit.repair_log (issue_id, table_name, column_name, action, rows_affected, before_example, after_example, reason, script_name)
SELECT issue_id, table_name, column_name, action, rows_affected, before_example, after_example, reason, '05_fix_invoices_and_items.sql'
FROM _fix ORDER BY issue_id, column_name;

-- ===== الخطوة 4: تحقق إن التصليح نجح (لو فشل بيوقّف الملف ويرجّع كل حاجة) =====
DO $$
BEGIN
    IF NOT ((SELECT count(*) FROM _repl) = 3 AND (SELECT array_agg(cancelled_id ORDER BY cancelled_id) FROM _repl) = ARRAY[5, 21, 39]) THEN
        RAISE EXCEPTION 'فشل التحقق: لقينا 3 فواتير ملغاة ليها بديل بالظبط (5 و21 و39)';
    END IF;
    IF NOT ((SELECT array_agg(replacement_id ORDER BY replacement_id) FROM _repl) = ARRAY[6, 22, 51]) THEN
        RAISE EXCEPTION 'فشل التحقق: البدائل 6 و22 و51';
    END IF;
    IF NOT ((SELECT count(*) FROM clean.invoice_items WHERE NOT cost_known) = 324 AND NOT EXISTS (SELECT 1 FROM clean.invoice_items WHERE NOT cost_known AND product_id IS NOT NULL)) THEN
        RAISE EXCEPTION 'فشل التحقق: cost_known = false لـ 324 بند بالظبط، وكلهم من غير product_id';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.invoice_items WHERE cost_known AND unit_cost_price <= 0)) THEN
        RAISE EXCEPTION 'فشل التحقق: كل بند معروف التكلفة تكلفته > 0';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM public.invoices p JOIN clean.invoices c USING (id) WHERE (c.subtotal, c.discount_amount, c.shipping_price, c.total, c.paid_amount, c.remaining_amount, c.payment_status::text, c.status::text, c.customer_id, c.sales_person_id) IS DISTINCT FROM (p.subtotal, p.discount_amount, p.shipping_price, p.total, p.paid_amount, p.remaining_amount, p.payment_status::text, p.status::text, p.customer_id, p.sales_person_id))) THEN
        RAISE EXCEPTION 'فشل التحقق: قيم الفواتير المالية والعميل والمندوب ما اتغيّرتش (صفر فرق مع public)';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM public.invoice_items p JOIN clean.invoice_items c USING (id) WHERE (c.quantity, c.unit_sale_price, c.unit_cost_price, c.line_total, c.product_id, c.product_name) IS DISTINCT FROM (p.quantity, p.unit_sale_price, p.unit_cost_price, p.line_total, p.product_id, p.product_name))) THEN
        RAISE EXCEPTION 'فشل التحقق: قيم بنود الفواتير ما اتغيّرتش (الكمية والسعر والتكلفة والإجمالي)';
    END IF;
    IF NOT ((SELECT count(*) FROM clean.invoices) = (SELECT count(*) FROM public.invoices) AND (SELECT count(*) FROM clean.invoice_items) = (SELECT count(*) FROM public.invoice_items)) THEN
        RAISE EXCEPTION 'فشل التحقق: عدد الصفوف زي الأصل';
    END IF;
END $$;

COMMIT;

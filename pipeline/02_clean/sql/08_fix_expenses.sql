-- ============================================================
-- 08_fix_expenses.sql
-- بيصلّح إيه: نص سبب المصروف expenses.reason (مسافات زايدة، أرقام هندية، همزات).
-- ليه: نفس مشاكل النص العربي في باقي الجداول. المرتجعات المتسجلة كمصروفات متسابة مفتوحة لأن إعادة تصنيفها قرار مش اتاخد.
-- وإزاي: reason_original / reason_clean / reason_normalized من audit.arabic_text_map. مفيش تغيير في المبالغ.
-- الخطوات الأربعة: (1) عدّ الصفوف قبل  (2) طبّق  (3) سجّل في audit.repair_log  (4) تحقق بعد
-- ============================================================
BEGIN;

CREATE TEMP TABLE _fix (
    issue_id text, table_name text, column_name text, action text,
    rows_affected integer, sample_ids integer[], reason text,
    before_example text, after_example text
) ON COMMIT DROP;

-- ===== الخطوة 1: عدّ الصفوف المتأثرة (قبل التصليح) =====
-- ISS-019: expenses.reason_clean  [NORMALIZE]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-019', 'expenses', 'reason_clean', 'NORMALIZE',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.expenses t WHERE t.reason ~ '\s{2,}' OR t.reason ~ '^\s|\s$' ORDER BY id LIMIT 2) smp),
       'مسافات زايدة في expenses.reason: اتنضّفت في reason_clean. المبالغ والتصنيف ما اتغيّروش'
FROM clean.expenses t WHERE t.reason ~ '\s{2,}' OR t.reason ~ '^\s|\s$';

-- ===== الخطوة 2: طبّق الإصلاح =====
ALTER TABLE clean.expenses ADD COLUMN reason_original text, ADD COLUMN reason_clean text, ADD COLUMN reason_normalized text;
UPDATE clean.expenses x
SET reason_original = x.reason, reason_clean = m.clean_text, reason_normalized = m.normalized_text
FROM audit.arabic_text_map m
WHERE m.source_table = 'expenses' AND m.source_column = 'reason' AND m.original_text = x.reason;

-- ملحوظة: المرتجعات المتسجلة كمصروفات (7 صفوف، ISS-090) مش بتتصلّح هنا. إعادة تصنيفها قرار مفتوح (راجع open_issues.md).

-- ===== الخطوة 3: سجّل في audit.repair_log (مثال قبل/بعد من أول صفين متأثرين) =====
UPDATE _fix f SET
    before_example = (SELECT string_agg('"' || t.reason || '"', ' | ' ORDER BY t.id) FROM clean.expenses t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('"' || coalesce(t.reason_clean,'NULL') || '"', ' | ' ORDER BY t.id) FROM clean.expenses t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-019' AND f.column_name = 'reason_clean';

INSERT INTO audit.repair_log (issue_id, table_name, column_name, action, rows_affected, before_example, after_example, reason, script_name)
SELECT issue_id, table_name, column_name, action, rows_affected, before_example, after_example, reason, '08_fix_expenses.sql'
FROM _fix ORDER BY issue_id, column_name;

-- ===== الخطوة 4: تحقق إن التصليح نجح (لو فشل بيوقّف الملف ويرجّع كل حاجة) =====
DO $$
BEGIN
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.expenses WHERE reason IS NOT NULL AND reason_clean IS NULL)) THEN
        RAISE EXCEPTION 'فشل التحقق: reason_clean اتملّى لكل صف';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.expenses WHERE reason_clean ~ '\s{2,}|^\s|\s$|[\u064B-\u065F\u0640أإآى\u0660-\u0669\u06F0-\u06F9]')) THEN
        RAISE EXCEPTION 'فشل التحقق: reason_clean مفيهوش مسافات زايدة ولا أرقام هندية ولا همزات';
    END IF;
    IF NOT ((SELECT count(*) FROM clean.expenses) = (SELECT count(*) FROM public.expenses) AND NOT EXISTS (SELECT 1 FROM clean.expenses c JOIN public.expenses p USING (id) WHERE (c.amount, c.reason, c.method, c.created_at) IS DISTINCT FROM (p.amount, p.reason, p.method, p.created_at))) THEN
        RAISE EXCEPTION 'فشل التحقق: المبالغ والأسباب الأصلية ما اتغيّرتش';
    END IF;
END $$;

COMMIT;

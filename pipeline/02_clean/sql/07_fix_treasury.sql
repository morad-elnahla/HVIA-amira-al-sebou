-- ============================================================
-- 07_fix_treasury.sql
-- بيصلّح إيه: جدول الخزنة treasury_additions: مبالغ 1,000,000 و-250 والأصفار، وصفوف 'باقي أوردر/تحصيل'، ونصوص السبب العربي.
-- ليه: قرار 3: ما نحذفش ولا نغيّر مبلغ. نعلّم بس، وعلامة العدّ المزدوج تفضل مفتوحة للمرحلة 4.
-- وإزاي: بنضيف flag_outlier (>= 999999) وflag_suspicious (<= 0) وflag_possible_double_count (66 صف)، وreason_original/clean/normalized للنص العربي.
-- الخطوات الأربعة: (1) عدّ الصفوف قبل  (2) طبّق  (3) سجّل في audit.repair_log  (4) تحقق بعد
-- ============================================================
BEGIN;

CREATE TEMP TABLE _fix (
    issue_id text, table_name text, column_name text, action text,
    rows_affected integer, sample_ids integer[], reason text,
    before_example text, after_example text
) ON COMMIT DROP;

-- ===== الخطوة 1: عدّ الصفوف المتأثرة (قبل التصليح) =====
-- ISS-022: treasury_additions.reason_clean  [NORMALIZE]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-022', 'treasury_additions', 'reason_clean', 'NORMALIZE',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.treasury_additions t WHERE t.reason ~ '\s{2,}' OR t.reason ~ '^\s|\s$' ORDER BY id LIMIT 2) smp),
       'مسافات زايدة في treasury_additions.reason: اتنضّفت في reason_clean'
FROM clean.treasury_additions t WHERE t.reason ~ '\s{2,}' OR t.reason ~ '^\s|\s$';

-- ISS-025: treasury_additions.reason_clean  [NORMALIZE]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-025', 'treasury_additions', 'reason_clean', 'NORMALIZE',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.treasury_additions t WHERE t.reason ~ '[\u0660-\u0669\u06F0-\u06F9]' ORDER BY id LIMIT 2) smp),
       'أرقام هندية في treasury_additions.reason: اتحوّلت لـ 0-9 في reason_clean'
FROM clean.treasury_additions t WHERE t.reason ~ '[\u0660-\u0669\u06F0-\u06F9]';

-- ISS-034: treasury_additions.reason_normalized  [NORMALIZE]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-034', 'treasury_additions', 'reason_normalized', 'NORMALIZE',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.treasury_additions t WHERE trim(t.reason) <> '' AND EXISTS (SELECT 1 FROM clean.treasury_additions o WHERE audit.stage1_key(o.reason) = audit.stage1_key(t.reason) AND o.reason <> t.reason) ORDER BY id LIMIT 2) smp),
       'نفس السبب مكتوب بأشكال مختلفة (زيادة/زياده..): اتوحّد في reason_normalized'
FROM clean.treasury_additions t WHERE trim(t.reason) <> '' AND EXISTS (SELECT 1 FROM clean.treasury_additions o WHERE audit.stage1_key(o.reason) = audit.stage1_key(t.reason) AND o.reason <> t.reason);

-- ISS-060: treasury_additions.flag_outlier  [FLAG]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-060', 'treasury_additions', 'flag_outlier', 'FLAG',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.treasury_additions t WHERE t.amount >= 999999 ORDER BY id LIMIT 2) smp),
       'مبلغ 1,000,000 مش واقعي: flag_outlier. من غير حذف أو تغيير مبلغ (قرار 3)'
FROM clean.treasury_additions t WHERE t.amount >= 999999;

-- ISS-055: treasury_additions.flag_suspicious  [FLAG]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-055', 'treasury_additions', 'flag_suspicious', 'FLAG',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.treasury_additions t WHERE t.amount < 0 ORDER BY id LIMIT 2) smp),
       'مبلغ سالب (-250): flag_suspicious. من غير تغيير (قرار 3)'
FROM clean.treasury_additions t WHERE t.amount < 0;

-- ISS-057: treasury_additions.flag_suspicious  [FLAG]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-057', 'treasury_additions', 'flag_suspicious', 'FLAG',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.treasury_additions t WHERE t.amount = 0 ORDER BY id LIMIT 2) smp),
       'مبلغ صفر: flag_suspicious. من غير تغيير (قرار 3)'
FROM clean.treasury_additions t WHERE t.amount = 0;

-- ISS-094: treasury_additions.flag_suspicious  [FLAG]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-094', 'treasury_additions', 'flag_suspicious', 'FLAG',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.treasury_additions t WHERE t.reason ~ 'رصيد' AND t.amount = 0 ORDER BY id LIMIT 2) smp),
       'رصيد أول المدة = صفر: flag_suspicious (جزء من الأصفار). محتاج رصيد حقيقي من صاحب المحل'
FROM clean.treasury_additions t WHERE t.reason ~ 'رصيد' AND t.amount = 0;

-- ISS-091: treasury_additions.flag_possible_double_count  [FLAG]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-091', 'treasury_additions', 'flag_possible_double_count', 'FLAG',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.treasury_additions t WHERE t.reason ~ 'باقي|تحصيل|تحصل|سداد' ORDER BY id LIMIT 2) smp),
       'السبب ''باقي أوردر/تحصيل/سداد'': احتمال متسجل كمان في payments. اتعلّم فقط، والحكم متروك للمرحلة 4 (قرار 3)'
FROM clean.treasury_additions t WHERE t.reason ~ 'باقي|تحصيل|تحصل|سداد';

-- ===== الخطوة 2: طبّق الإصلاح =====
ALTER TABLE clean.treasury_additions
    ADD COLUMN reason_original text, ADD COLUMN reason_clean text, ADD COLUMN reason_normalized text,
    ADD COLUMN flag_outlier boolean, ADD COLUMN flag_suspicious boolean, ADD COLUMN flag_possible_double_count boolean;

-- النص العربي (من audit.arabic_text_map)
UPDATE clean.treasury_additions x
SET reason_original = x.reason, reason_clean = m.clean_text, reason_normalized = m.normalized_text
FROM audit.arabic_text_map m
WHERE m.source_table = 'treasury_additions' AND m.source_column = 'reason' AND m.original_text = x.reason;

-- العلامات (من غير تغيير أي مبلغ)
UPDATE clean.treasury_additions t
SET flag_outlier = (t.amount >= 999999),
    flag_suspicious = (t.amount <= 0),
    flag_possible_double_count = (t.reason ~ 'باقي|تحصيل|تحصل|سداد');

-- ===== الخطوة 3: سجّل في audit.repair_log (مثال قبل/بعد من أول صفين متأثرين) =====
UPDATE _fix f SET
    before_example = (SELECT string_agg('"' || t.reason || '"', ' | ' ORDER BY t.id) FROM clean.treasury_additions t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('"' || coalesce(t.reason_clean,'NULL') || '"', ' | ' ORDER BY t.id) FROM clean.treasury_additions t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-022' AND f.column_name = 'reason_clean';
UPDATE _fix f SET
    before_example = (SELECT string_agg('"' || t.reason || '"', ' | ' ORDER BY t.id) FROM clean.treasury_additions t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('"' || coalesce(t.reason_clean,'NULL') || '"', ' | ' ORDER BY t.id) FROM clean.treasury_additions t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-025' AND f.column_name = 'reason_clean';
UPDATE _fix f SET
    before_example = (SELECT string_agg('"' || t.reason || '"', ' | ' ORDER BY t.id) FROM clean.treasury_additions t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('"' || coalesce(t.reason_normalized,'NULL') || '"', ' | ' ORDER BY t.id) FROM clean.treasury_additions t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-034' AND f.column_name = 'reason_normalized';
UPDATE _fix f SET
    before_example = (SELECT string_agg('id=' || t.id || ' amount=' || t.amount, ' | ' ORDER BY t.id) FROM clean.treasury_additions t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('flag_outlier=' || t.flag_outlier::text, ' | ' ORDER BY t.id) FROM clean.treasury_additions t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-060' AND f.column_name = 'flag_outlier';
UPDATE _fix f SET
    before_example = (SELECT string_agg('id=' || t.id || ' amount=' || t.amount, ' | ' ORDER BY t.id) FROM clean.treasury_additions t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('flag_suspicious=' || t.flag_suspicious::text, ' | ' ORDER BY t.id) FROM clean.treasury_additions t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-055' AND f.column_name = 'flag_suspicious';
UPDATE _fix f SET
    before_example = (SELECT string_agg('id=' || t.id || ' amount=' || t.amount, ' | ' ORDER BY t.id) FROM clean.treasury_additions t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('flag_suspicious=' || t.flag_suspicious::text, ' | ' ORDER BY t.id) FROM clean.treasury_additions t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-057' AND f.column_name = 'flag_suspicious';
UPDATE _fix f SET
    before_example = (SELECT string_agg('id=' || t.id || ' "' || t.reason || '" amount=' || t.amount, ' | ' ORDER BY t.id) FROM clean.treasury_additions t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('flag_suspicious=' || t.flag_suspicious::text, ' | ' ORDER BY t.id) FROM clean.treasury_additions t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-094' AND f.column_name = 'flag_suspicious';
UPDATE _fix f SET
    before_example = (SELECT string_agg('id=' || t.id || ' ' || t.amount || ' "' || left(t.reason, 40) || '"', ' | ' ORDER BY t.id) FROM clean.treasury_additions t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('flag_possible_double_count=' || t.flag_possible_double_count::text, ' | ' ORDER BY t.id) FROM clean.treasury_additions t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-091' AND f.column_name = 'flag_possible_double_count';

INSERT INTO audit.repair_log (issue_id, table_name, column_name, action, rows_affected, before_example, after_example, reason, script_name)
SELECT issue_id, table_name, column_name, action, rows_affected, before_example, after_example, reason, '07_fix_treasury.sql'
FROM _fix ORDER BY issue_id, column_name;

-- ===== الخطوة 4: تحقق إن التصليح نجح (لو فشل بيوقّف الملف ويرجّع كل حاجة) =====
DO $$
BEGIN
    IF NOT ((SELECT count(*) FROM clean.treasury_additions WHERE flag_outlier) = 3) THEN
        RAISE EXCEPTION 'فشل التحقق: flag_outlier = 3 صفوف';
    END IF;
    IF NOT ((SELECT count(*) FROM clean.treasury_additions WHERE flag_suspicious) = 11) THEN
        RAISE EXCEPTION 'فشل التحقق: flag_suspicious = 11 صف (4 سالب + 7 صفر)';
    END IF;
    IF NOT ((SELECT count(*) FROM clean.treasury_additions WHERE flag_possible_double_count) = 66) THEN
        RAISE EXCEPTION 'فشل التحقق: flag_possible_double_count = 66 صف';
    END IF;
    IF NOT ((SELECT count(*) FROM clean.treasury_additions) = (SELECT count(*) FROM public.treasury_additions) AND NOT EXISTS (SELECT 1 FROM clean.treasury_additions c JOIN public.treasury_additions p USING (id) WHERE (c.amount, c.reason, c.created_at, c.method) IS DISTINCT FROM (p.amount, p.reason, p.created_at, p.method))) THEN
        RAISE EXCEPTION 'فشل التحقق: كل المبالغ زي الأصل (من غير حذف أو تغيير)';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.treasury_additions WHERE reason_clean ~ '\s{2,}|^\s|\s$|[\u064B-\u065F\u0640أإآى\u0660-\u0669\u06F0-\u06F9]')) THEN
        RAISE EXCEPTION 'فشل التحقق: reason_clean مفيهوش مسافات زايدة ولا أرقام هندية ولا همزات';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.treasury_additions WHERE trim(reason) <> '' GROUP BY audit.stage1_key(reason) HAVING count(DISTINCT reason_normalized) > 1)) THEN
        RAISE EXCEPTION 'فشل التحقق: نفس المجموعة = نفس reason_normalized';
    END IF;
END $$;

COMMIT;

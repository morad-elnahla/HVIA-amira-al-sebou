-- ============================================================
-- 01_fix_arabic_text.sql
-- بيصلّح إيه: النصوص العربي في 4 جداول: customers.name و products.name و invoice_items.product_name و sales_people.name (خزنة ومصاريف في 07 و08).
-- ليه: نفس الاسم المكتوب بأشكال مختلفة بيتعدّ كأنه أسماء مختلفة. المرحلة 1: مسافات زايدة، أرقام هندية، همزات وة/ه مختلفة.
-- وإزاي: بنضيف 3 أعمدة لكل نص: *_original (نسخة الأصل)، *_clean (أ/إ/آ->ا، ى->ي، من غير تشكيل/تطويل/مسافات زايدة، أرقام 0-9)، *_normalized (clean + lower + ة->ه للمطابقة). التنضيف بيتم في python/arabic_cleaner.py ويتحمّل في audit.arabic_text_map.
-- الخطوات الأربعة: (1) عدّ الصفوف قبل  (2) طبّق  (3) سجّل في audit.repair_log  (4) تحقق بعد
-- ============================================================
BEGIN;

CREATE TEMP TABLE _fix (
    issue_id text, table_name text, column_name text, action text,
    rows_affected integer, sample_ids integer[], reason text,
    before_example text, after_example text
) ON COMMIT DROP;

-- ===== الخطوة 1: عدّ الصفوف المتأثرة (قبل التصليح) =====
-- ISS-018: customers.name_clean  [NORMALIZE]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-018', 'customers', 'name_clean', 'NORMALIZE',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.customers t WHERE t.name ~ '\s{2,}' OR t.name ~ '^\s|\s$' ORDER BY id LIMIT 2) smp),
       'مسافات زايدة (أول/آخر/متكررة) في customers.name: اتنضّفت في name_clean والأصل في name ما اتغيّرش'
FROM clean.customers t WHERE t.name ~ '\s{2,}' OR t.name ~ '^\s|\s$';

-- ISS-030: customers.name_normalized  [NORMALIZE]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-030', 'customers', 'name_normalized', 'NORMALIZE',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.customers t WHERE trim(t.name) <> '' AND EXISTS (SELECT 1 FROM clean.customers o WHERE audit.stage1_key(o.name) = audit.stage1_key(t.name) AND o.name <> t.name) ORDER BY id LIMIT 2) smp),
       'نفس النص مكتوب بأشكال مختلفة (همزات/ة-ه/ى-ي/مسافات) في customers.name: اتوحّدت في name_normalized (مفتاح مطابقة)'
FROM clean.customers t WHERE trim(t.name) <> '' AND EXISTS (SELECT 1 FROM clean.customers o WHERE audit.stage1_key(o.name) = audit.stage1_key(t.name) AND o.name <> t.name);

-- ISS-024: products.name_clean  [NORMALIZE]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-024', 'products', 'name_clean', 'NORMALIZE',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.products t WHERE t.name ~ '[\u0660-\u0669\u06F0-\u06F9]' ORDER BY id LIMIT 2) smp),
       'أرقام هندية (٠-٩) في products.name: اتحوّلت لأرقام عربية موحّدة 0-9 في name_clean'
FROM clean.products t WHERE t.name ~ '[\u0660-\u0669\u06F0-\u06F9]';

-- ISS-032: products.name_normalized  [NORMALIZE]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-032', 'products', 'name_normalized', 'NORMALIZE',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.products t WHERE trim(t.name) <> '' AND EXISTS (SELECT 1 FROM clean.products o WHERE audit.stage1_key(o.name) = audit.stage1_key(t.name) AND o.name <> t.name) ORDER BY id LIMIT 2) smp),
       'نفس النص مكتوب بأشكال مختلفة (همزات/ة-ه/ى-ي/مسافات) في products.name: اتوحّدت في name_normalized (مفتاح مطابقة)'
FROM clean.products t WHERE trim(t.name) <> '' AND EXISTS (SELECT 1 FROM clean.products o WHERE audit.stage1_key(o.name) = audit.stage1_key(t.name) AND o.name <> t.name);

-- ISS-020: invoice_items.product_name_clean  [NORMALIZE]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-020', 'invoice_items', 'product_name_clean', 'NORMALIZE',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.invoice_items t WHERE t.product_name ~ '\s{2,}' OR t.product_name ~ '^\s|\s$' ORDER BY id LIMIT 2) smp),
       'مسافات زايدة (أول/آخر/متكررة) في invoice_items.product_name: اتنضّفت في product_name_clean والأصل في product_name ما اتغيّرش'
FROM clean.invoice_items t WHERE t.product_name ~ '\s{2,}' OR t.product_name ~ '^\s|\s$';

-- ISS-023: invoice_items.product_name_clean  [NORMALIZE]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-023', 'invoice_items', 'product_name_clean', 'NORMALIZE',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.invoice_items t WHERE t.product_name ~ '[\u0660-\u0669\u06F0-\u06F9]' ORDER BY id LIMIT 2) smp),
       'أرقام هندية (٠-٩) في invoice_items.product_name: اتحوّلت لأرقام عربية موحّدة 0-9 في product_name_clean'
FROM clean.invoice_items t WHERE t.product_name ~ '[\u0660-\u0669\u06F0-\u06F9]';

-- ISS-031: invoice_items.product_name_normalized  [NORMALIZE]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-031', 'invoice_items', 'product_name_normalized', 'NORMALIZE',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.invoice_items t WHERE trim(t.product_name) <> '' AND EXISTS (SELECT 1 FROM clean.invoice_items o WHERE audit.stage1_key(o.product_name) = audit.stage1_key(t.product_name) AND o.product_name <> t.product_name) ORDER BY id LIMIT 2) smp),
       'نفس النص مكتوب بأشكال مختلفة (همزات/ة-ه/ى-ي/مسافات) في invoice_items.product_name: اتوحّدت في product_name_normalized (مفتاح مطابقة)'
FROM clean.invoice_items t WHERE trim(t.product_name) <> '' AND EXISTS (SELECT 1 FROM clean.invoice_items o WHERE audit.stage1_key(o.product_name) = audit.stage1_key(t.product_name) AND o.product_name <> t.product_name);

-- ISS-021: sales_people.name_clean  [NORMALIZE]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-021', 'sales_people', 'name_clean', 'NORMALIZE',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.sales_people t WHERE t.name ~ '\s{2,}' OR t.name ~ '^\s|\s$' ORDER BY id LIMIT 2) smp),
       'مسافات زايدة (أول/آخر/متكررة) في sales_people.name: اتنضّفت في name_clean والأصل في name ما اتغيّرش'
FROM clean.sales_people t WHERE t.name ~ '\s{2,}' OR t.name ~ '^\s|\s$';

-- ISS-033: sales_people.name_normalized  [NORMALIZE]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-033', 'sales_people', 'name_normalized', 'NORMALIZE',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.sales_people t WHERE trim(t.name) <> '' AND EXISTS (SELECT 1 FROM clean.sales_people o WHERE audit.stage1_key(o.name) = audit.stage1_key(t.name) AND o.name <> t.name) ORDER BY id LIMIT 2) smp),
       'نفس النص مكتوب بأشكال مختلفة (همزات/ة-ه/ى-ي/مسافات) في sales_people.name: اتوحّدت في name_normalized (مفتاح مطابقة)'
FROM clean.sales_people t WHERE trim(t.name) <> '' AND EXISTS (SELECT 1 FROM clean.sales_people o WHERE audit.stage1_key(o.name) = audit.stage1_key(t.name) AND o.name <> t.name);

-- ===== الخطوة 2: طبّق الإصلاح =====
-- customers.name: الأصل -> name_original، النضيف -> name_clean، مفتاح المطابقة -> name_normalized
ALTER TABLE clean.customers ADD COLUMN name_original text, ADD COLUMN name_clean text, ADD COLUMN name_normalized text;
UPDATE clean.customers x
SET name_original = x.name, name_clean = m.clean_text, name_normalized = m.normalized_text
FROM audit.arabic_text_map m
WHERE m.source_table = 'customers' AND m.source_column = 'name' AND m.original_text = x.name;

-- products.name: الأصل -> name_original، النضيف -> name_clean، مفتاح المطابقة -> name_normalized
ALTER TABLE clean.products ADD COLUMN name_original text, ADD COLUMN name_clean text, ADD COLUMN name_normalized text;
UPDATE clean.products x
SET name_original = x.name, name_clean = m.clean_text, name_normalized = m.normalized_text
FROM audit.arabic_text_map m
WHERE m.source_table = 'products' AND m.source_column = 'name' AND m.original_text = x.name;

-- invoice_items.product_name: الأصل -> product_name_original، النضيف -> product_name_clean، مفتاح المطابقة -> product_name_normalized
ALTER TABLE clean.invoice_items ADD COLUMN product_name_original text, ADD COLUMN product_name_clean text, ADD COLUMN product_name_normalized text;
UPDATE clean.invoice_items x
SET product_name_original = x.product_name, product_name_clean = m.clean_text, product_name_normalized = m.normalized_text
FROM audit.arabic_text_map m
WHERE m.source_table = 'invoice_items' AND m.source_column = 'product_name' AND m.original_text = x.product_name;

-- sales_people.name: الأصل -> name_original، النضيف -> name_clean، مفتاح المطابقة -> name_normalized
ALTER TABLE clean.sales_people ADD COLUMN name_original text, ADD COLUMN name_clean text, ADD COLUMN name_normalized text;
UPDATE clean.sales_people x
SET name_original = x.name, name_clean = m.clean_text, name_normalized = m.normalized_text
FROM audit.arabic_text_map m
WHERE m.source_table = 'sales_people' AND m.source_column = 'name' AND m.original_text = x.name;

-- ===== الخطوة 3: سجّل في audit.repair_log (مثال قبل/بعد من أول صفين متأثرين) =====
UPDATE _fix f SET
    before_example = (SELECT string_agg('"' || t.name || '"', ' | ' ORDER BY t.id) FROM clean.customers t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('"' || coalesce(t.name_clean, 'NULL') || '"', ' | ' ORDER BY t.id) FROM clean.customers t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-018' AND f.column_name = 'name_clean';
UPDATE _fix f SET
    before_example = (SELECT string_agg('"' || left(t.name, 60) || '"', ' | ' ORDER BY t.id) FROM clean.customers t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('"' || left(t.name_normalized, 60) || '"', ' | ' ORDER BY t.id) FROM clean.customers t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-030' AND f.column_name = 'name_normalized';
UPDATE _fix f SET
    before_example = (SELECT string_agg('"' || left(t.name, 60) || '"', ' | ' ORDER BY t.id) FROM clean.products t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('"' || left(t.name_clean, 60) || '"', ' | ' ORDER BY t.id) FROM clean.products t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-024' AND f.column_name = 'name_clean';
UPDATE _fix f SET
    before_example = (SELECT string_agg('"' || left(t.name, 60) || '"', ' | ' ORDER BY t.id) FROM clean.products t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('"' || left(t.name_normalized, 60) || '"', ' | ' ORDER BY t.id) FROM clean.products t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-032' AND f.column_name = 'name_normalized';
UPDATE _fix f SET
    before_example = (SELECT string_agg('"' || t.product_name || '"', ' | ' ORDER BY t.id) FROM clean.invoice_items t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('"' || coalesce(t.product_name_clean, 'NULL') || '"', ' | ' ORDER BY t.id) FROM clean.invoice_items t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-020' AND f.column_name = 'product_name_clean';
UPDATE _fix f SET
    before_example = (SELECT string_agg('"' || left(t.product_name, 60) || '"', ' | ' ORDER BY t.id) FROM clean.invoice_items t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('"' || left(t.product_name_clean, 60) || '"', ' | ' ORDER BY t.id) FROM clean.invoice_items t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-023' AND f.column_name = 'product_name_clean';
UPDATE _fix f SET
    before_example = (SELECT string_agg('"' || left(t.product_name, 60) || '"', ' | ' ORDER BY t.id) FROM clean.invoice_items t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('"' || left(t.product_name_normalized, 60) || '"', ' | ' ORDER BY t.id) FROM clean.invoice_items t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-031' AND f.column_name = 'product_name_normalized';
UPDATE _fix f SET
    before_example = (SELECT string_agg('"' || t.name || '"', ' | ' ORDER BY t.id) FROM clean.sales_people t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('"' || coalesce(t.name_clean, 'NULL') || '"', ' | ' ORDER BY t.id) FROM clean.sales_people t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-021' AND f.column_name = 'name_clean';
UPDATE _fix f SET
    before_example = (SELECT string_agg('"' || left(t.name, 60) || '"', ' | ' ORDER BY t.id) FROM clean.sales_people t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('"' || left(t.name_normalized, 60) || '"', ' | ' ORDER BY t.id) FROM clean.sales_people t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-033' AND f.column_name = 'name_normalized';

INSERT INTO audit.repair_log (issue_id, table_name, column_name, action, rows_affected, before_example, after_example, reason, script_name)
SELECT issue_id, table_name, column_name, action, rows_affected, before_example, after_example, reason, '01_fix_arabic_text.sql'
FROM _fix ORDER BY issue_id, column_name;

-- ===== الخطوة 4: تحقق إن التصليح نجح (لو فشل بيوقّف الملف ويرجّع كل حاجة) =====
DO $$
BEGIN
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.customers WHERE name IS NOT NULL AND name_clean IS NULL)) THEN
        RAISE EXCEPTION 'فشل التحقق: customers.name_clean اتملّى لكل صف (الجدول بتاع الترجمة مغطّي كل القيم)';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.customers WHERE name_original IS DISTINCT FROM name)) THEN
        RAISE EXCEPTION 'فشل التحقق: customers.name_original = الأصل بالظبط';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.customers WHERE name_clean ~ '\s{2,}' OR name_clean ~ '^\s|\s$')) THEN
        RAISE EXCEPTION 'فشل التحقق: customers.name_clean مفيهوش مسافات زايدة';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.customers WHERE name_clean ~ '[\u064B-\u065F\u0670\u0640أإآٱى\u0660-\u0669\u06F0-\u06F9]')) THEN
        RAISE EXCEPTION 'فشل التحقق: customers.name_clean مفيهوش تشكيل أو تطويل أو همزات أو ى أو أرقام هندية';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.customers WHERE trim(name) <> '' GROUP BY audit.stage1_key(name) HAVING count(DISTINCT name_normalized) > 1)) THEN
        RAISE EXCEPTION 'فشل التحقق: customers: كل الصفوف في نفس المجموعة (مفتاح المرحلة 1) ليها نفس name_normalized';
    END IF;
    IF NOT ((SELECT count(*) FROM clean.customers) = (SELECT count(*) FROM public.customers)) THEN
        RAISE EXCEPTION 'فشل التحقق: customers: عدد الصفوف زي الأصل';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.products WHERE name IS NOT NULL AND name_clean IS NULL)) THEN
        RAISE EXCEPTION 'فشل التحقق: products.name_clean اتملّى لكل صف (الجدول بتاع الترجمة مغطّي كل القيم)';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.products WHERE name_original IS DISTINCT FROM name)) THEN
        RAISE EXCEPTION 'فشل التحقق: products.name_original = الأصل بالظبط';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.products WHERE name_clean ~ '\s{2,}' OR name_clean ~ '^\s|\s$')) THEN
        RAISE EXCEPTION 'فشل التحقق: products.name_clean مفيهوش مسافات زايدة';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.products WHERE name_clean ~ '[\u064B-\u065F\u0670\u0640أإآٱى\u0660-\u0669\u06F0-\u06F9]')) THEN
        RAISE EXCEPTION 'فشل التحقق: products.name_clean مفيهوش تشكيل أو تطويل أو همزات أو ى أو أرقام هندية';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.products WHERE trim(name) <> '' GROUP BY audit.stage1_key(name) HAVING count(DISTINCT name_normalized) > 1)) THEN
        RAISE EXCEPTION 'فشل التحقق: products: كل الصفوف في نفس المجموعة (مفتاح المرحلة 1) ليها نفس name_normalized';
    END IF;
    IF NOT ((SELECT count(*) FROM clean.products) = (SELECT count(*) FROM public.products)) THEN
        RAISE EXCEPTION 'فشل التحقق: products: عدد الصفوف زي الأصل';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.invoice_items WHERE product_name IS NOT NULL AND product_name_clean IS NULL)) THEN
        RAISE EXCEPTION 'فشل التحقق: invoice_items.product_name_clean اتملّى لكل صف (الجدول بتاع الترجمة مغطّي كل القيم)';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.invoice_items WHERE product_name_original IS DISTINCT FROM product_name)) THEN
        RAISE EXCEPTION 'فشل التحقق: invoice_items.product_name_original = الأصل بالظبط';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.invoice_items WHERE product_name_clean ~ '\s{2,}' OR product_name_clean ~ '^\s|\s$')) THEN
        RAISE EXCEPTION 'فشل التحقق: invoice_items.product_name_clean مفيهوش مسافات زايدة';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.invoice_items WHERE product_name_clean ~ '[\u064B-\u065F\u0670\u0640أإآٱى\u0660-\u0669\u06F0-\u06F9]')) THEN
        RAISE EXCEPTION 'فشل التحقق: invoice_items.product_name_clean مفيهوش تشكيل أو تطويل أو همزات أو ى أو أرقام هندية';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.invoice_items WHERE trim(product_name) <> '' GROUP BY audit.stage1_key(product_name) HAVING count(DISTINCT product_name_normalized) > 1)) THEN
        RAISE EXCEPTION 'فشل التحقق: invoice_items: كل الصفوف في نفس المجموعة (مفتاح المرحلة 1) ليها نفس product_name_normalized';
    END IF;
    IF NOT ((SELECT count(*) FROM clean.invoice_items) = (SELECT count(*) FROM public.invoice_items)) THEN
        RAISE EXCEPTION 'فشل التحقق: invoice_items: عدد الصفوف زي الأصل';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.sales_people WHERE name IS NOT NULL AND name_clean IS NULL)) THEN
        RAISE EXCEPTION 'فشل التحقق: sales_people.name_clean اتملّى لكل صف (الجدول بتاع الترجمة مغطّي كل القيم)';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.sales_people WHERE name_original IS DISTINCT FROM name)) THEN
        RAISE EXCEPTION 'فشل التحقق: sales_people.name_original = الأصل بالظبط';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.sales_people WHERE name_clean ~ '\s{2,}' OR name_clean ~ '^\s|\s$')) THEN
        RAISE EXCEPTION 'فشل التحقق: sales_people.name_clean مفيهوش مسافات زايدة';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.sales_people WHERE name_clean ~ '[\u064B-\u065F\u0670\u0640أإآٱى\u0660-\u0669\u06F0-\u06F9]')) THEN
        RAISE EXCEPTION 'فشل التحقق: sales_people.name_clean مفيهوش تشكيل أو تطويل أو همزات أو ى أو أرقام هندية';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.sales_people WHERE trim(name) <> '' GROUP BY audit.stage1_key(name) HAVING count(DISTINCT name_normalized) > 1)) THEN
        RAISE EXCEPTION 'فشل التحقق: sales_people: كل الصفوف في نفس المجموعة (مفتاح المرحلة 1) ليها نفس name_normalized';
    END IF;
    IF NOT ((SELECT count(*) FROM clean.sales_people) = (SELECT count(*) FROM public.sales_people)) THEN
        RAISE EXCEPTION 'فشل التحقق: sales_people: عدد الصفوف زي الأصل';
    END IF;
END $$;

COMMIT;

-- ============================================================
-- 02_fix_missing_and_placeholders.sql
-- بيصلّح إيه: القيم الفاضية والوهمية (N/A, NULL, invalid_email, مسافة، '00') في customers (الاسم، الإيميل، الملاحظات) وcustomer_addresses.address وbranches.
-- ليه: القيم الوهمية بتبوّظ العدّ (عميل من غير اسم) وبتتحسب كأنها معلومة حقيقية.
-- وإزاي: بنضيف أعمدة *_clean فيها NULL بدل القيمة الوهمية، والأصل (name/email/notes/address/phone) فاضل زي ما هو. مفيش صف اتمسح.
-- الخطوات الأربعة: (1) عدّ الصفوف قبل  (2) طبّق  (3) سجّل في audit.repair_log  (4) تحقق بعد
-- ============================================================
BEGIN;

CREATE TEMP TABLE _fix (
    issue_id text, table_name text, column_name text, action text,
    rows_affected integer, sample_ids integer[], reason text,
    before_example text, after_example text
) ON COMMIT DROP;

-- ===== الخطوة 1: عدّ الصفوف المتأثرة (قبل التصليح) =====
-- ISS-001: customers.name_clean  [NULLIFY]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-001', 'customers', 'name_clean', 'NULLIFY',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.customers t WHERE trim(t.name) = '' OR upper(trim(t.name)) IN ('N/A','NULL','-','UNKNOWN') ORDER BY id LIMIT 2) smp),
       'اسم العميل فاضي أو N/A: name_clean و name_normalized بقوا NULL. الأصل في name فاضل، والعميل نفسه متمسحش (عليه فواتير)'
FROM clean.customers t WHERE trim(t.name) = '' OR upper(trim(t.name)) IN ('N/A','NULL','-','UNKNOWN');

-- ISS-003: customers.email_clean  [NULLIFY]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-003', 'customers', 'email_clean', 'NULLIFY',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.customers t WHERE trim(t.email) = '' OR lower(trim(t.email)) IN ('n/a','null','invalid_email','email?') OR t.email ~* '@example\.invalid$' ORDER BY id LIMIT 2) smp),
       'الإيميل فاضي أو وهمي (N/A, NULL, invalid_email, email?, @example.invalid): email_clean = NULL. الأصل في email فاضل'
FROM clean.customers t WHERE trim(t.email) = '' OR lower(trim(t.email)) IN ('n/a','null','invalid_email','email?') OR t.email ~* '@example\.invalid$';

-- ISS-004: customers.notes_clean  [NULLIFY]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-004', 'customers', 'notes_clean', 'NULLIFY',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.customers t WHERE trim(t.notes) = '' OR upper(trim(t.notes)) = 'N/A' ORDER BY id LIMIT 2) smp),
       'الملاحظات فاضية أو مسافة أو N/A: notes_clean = NULL. الأصل في notes فاضل'
FROM clean.customers t WHERE trim(t.notes) = '' OR upper(trim(t.notes)) = 'N/A';

-- ISS-006: customer_addresses.address_clean  [NULLIFY]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-006', 'customer_addresses', 'address_clean', 'NULLIFY',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.customer_addresses t WHERE trim(t.address) = '' OR upper(trim(t.address)) = 'N/A' ORDER BY id LIMIT 2) smp),
       'العنوان فاضي أو N/A: address_clean = NULL. الأصل في address فاضل'
FROM clean.customer_addresses t WHERE trim(t.address) = '' OR upper(trim(t.address)) = 'N/A';

-- ISS-014: branches.phone_clean  [NULLIFY]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-014', 'branches', 'phone_clean', 'NULLIFY',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.branches t WHERE t.phone IN ('', '0', '00', '000') OR trim(t.address) = '' ORDER BY id LIMIT 2) smp),
       'تليفون الفرع ''00'' وعنوانه فاضي: phone_clean و address_clean = NULL. الأصل فاضل'
FROM clean.branches t WHERE t.phone IN ('', '0', '00', '000') OR trim(t.address) = '';

-- ===== الخطوة 2: طبّق الإصلاح =====
-- customers.name_clean / name_normalized: القيم الوهمية -> NULL (الأعمدة اتعملت في 01)
UPDATE clean.customers t SET name_clean = NULL, name_normalized = NULL WHERE trim(t.name) = '' OR upper(trim(t.name)) IN ('N/A','NULL','-','UNKNOWN');

-- customers.email_clean
ALTER TABLE clean.customers ADD COLUMN email_clean text;
UPDATE clean.customers t
SET email_clean = CASE WHEN trim(t.email) = '' OR lower(trim(t.email)) IN ('n/a','null','invalid_email','email?') OR t.email ~* '@example\.invalid$' THEN NULL ELSE lower(btrim(t.email)) END;

-- customers.notes_clean
ALTER TABLE clean.customers ADD COLUMN notes_clean text;
UPDATE clean.customers t
SET notes_clean = CASE WHEN trim(t.notes) = '' OR upper(trim(t.notes)) = 'N/A' THEN NULL ELSE regexp_replace(btrim(t.notes), '\s+', ' ', 'g') END;

-- customer_addresses.address_clean
ALTER TABLE clean.customer_addresses ADD COLUMN address_clean text;
UPDATE clean.customer_addresses t
SET address_clean = CASE WHEN trim(t.address) = '' OR upper(trim(t.address)) = 'N/A' THEN NULL ELSE regexp_replace(btrim(t.address), '\s+', ' ', 'g') END;

-- branches.phone_clean / address_clean
ALTER TABLE clean.branches ADD COLUMN phone_clean text, ADD COLUMN address_clean text;
UPDATE clean.branches t
SET phone_clean   = CASE WHEN t.phone IN ('', '0', '00', '000') THEN NULL ELSE btrim(t.phone) END,
    address_clean = CASE WHEN trim(t.address) = '' THEN NULL ELSE btrim(t.address) END;

-- ===== الخطوة 3: سجّل في audit.repair_log (مثال قبل/بعد من أول صفين متأثرين) =====
UPDATE _fix f SET
    before_example = (SELECT string_agg('"' || coalesce(t.name::text, 'NULL') || '"', ' | ' ORDER BY t.id) FROM clean.customers t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('"' || coalesce(t.name_clean::text, 'NULL') || '"', ' | ' ORDER BY t.id) FROM clean.customers t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-001' AND f.column_name = 'name_clean';
UPDATE _fix f SET
    before_example = (SELECT string_agg('"' || coalesce(t.email::text, 'NULL') || '"', ' | ' ORDER BY t.id) FROM clean.customers t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('"' || coalesce(t.email_clean::text, 'NULL') || '"', ' | ' ORDER BY t.id) FROM clean.customers t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-003' AND f.column_name = 'email_clean';
UPDATE _fix f SET
    before_example = (SELECT string_agg('"' || coalesce(t.notes::text, 'NULL') || '"', ' | ' ORDER BY t.id) FROM clean.customers t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('"' || coalesce(t.notes_clean::text, 'NULL') || '"', ' | ' ORDER BY t.id) FROM clean.customers t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-004' AND f.column_name = 'notes_clean';
UPDATE _fix f SET
    before_example = (SELECT string_agg('"' || coalesce(t.address::text, 'NULL') || '"', ' | ' ORDER BY t.id) FROM clean.customer_addresses t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('"' || coalesce(t.address_clean::text, 'NULL') || '"', ' | ' ORDER BY t.id) FROM clean.customer_addresses t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-006' AND f.column_name = 'address_clean';
UPDATE _fix f SET
    before_example = (SELECT string_agg('phone="' || t.phone || '" address="' || t.address || '"', ' | ' ORDER BY t.id) FROM clean.branches t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('phone_clean=' || coalesce(t.phone_clean, 'NULL') || ' address_clean=' || coalesce(t.address_clean, 'NULL'), ' | ' ORDER BY t.id) FROM clean.branches t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-014' AND f.column_name = 'phone_clean';

INSERT INTO audit.repair_log (issue_id, table_name, column_name, action, rows_affected, before_example, after_example, reason, script_name)
SELECT issue_id, table_name, column_name, action, rows_affected, before_example, after_example, reason, '02_fix_missing_and_placeholders.sql'
FROM _fix ORDER BY issue_id, column_name;

-- ===== الخطوة 4: تحقق إن التصليح نجح (لو فشل بيوقّف الملف ويرجّع كل حاجة) =====
DO $$
BEGIN
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.customers t WHERE (trim(t.name) = '' OR upper(trim(t.name)) IN ('N/A','NULL','-','UNKNOWN')) AND (t.name_clean IS NOT NULL OR t.name_normalized IS NOT NULL))) THEN
        RAISE EXCEPTION 'فشل التحقق: اسم العميل الفاضي/N/A بقى NULL في name_clean و name_normalized';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.customers t WHERE NOT (trim(t.name) = '' OR upper(trim(t.name)) IN ('N/A','NULL','-','UNKNOWN')) AND t.name_clean IS NULL)) THEN
        RAISE EXCEPTION 'فشل التحقق: مفيش اسم حقيقي اتحوّل NULL بالغلط';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.customers t WHERE t.email_clean IS NOT NULL AND (trim(t.email_clean) = '' OR lower(trim(t.email_clean)) IN ('n/a','null','invalid_email','email?') OR t.email_clean ~* '@example\.invalid$'))) THEN
        RAISE EXCEPTION 'فشل التحقق: email_clean مفيهوش قيم وهمية';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.customers t WHERE t.notes_clean IS NOT NULL AND (trim(t.notes_clean) = '' OR upper(t.notes_clean) = 'N/A'))) THEN
        RAISE EXCEPTION 'فشل التحقق: notes_clean مفيهوش فاضي/N/A';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.customer_addresses t WHERE t.address_clean IS NOT NULL AND (trim(t.address_clean) = '' OR upper(t.address_clean) = 'N/A'))) THEN
        RAISE EXCEPTION 'فشل التحقق: address_clean مفيهوش فاضي/N/A';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.branches t WHERE t.phone_clean IS NOT NULL OR t.address_clean IS NOT NULL)) THEN
        RAISE EXCEPTION 'فشل التحقق: branches: phone_clean و address_clean NULL';
    END IF;
    IF NOT ((SELECT count(*) FROM clean.customers c JOIN public.customers p USING (id) WHERE (c.name, c.email, c.notes, c.phone) IS DISTINCT FROM (p.name, p.email, p.notes, p.phone)) = 0) THEN
        RAISE EXCEPTION 'فشل التحقق: الأصل متغيّرش (name/email/notes/address/phone)';
    END IF;
    IF NOT ((SELECT count(*) FROM clean.customers) = (SELECT count(*) FROM public.customers) AND (SELECT count(*) FROM clean.customer_addresses) = (SELECT count(*) FROM public.customer_addresses)) THEN
        RAISE EXCEPTION 'فشل التحقق: عدد الصفوف زي الأصل';
    END IF;
END $$;

COMMIT;

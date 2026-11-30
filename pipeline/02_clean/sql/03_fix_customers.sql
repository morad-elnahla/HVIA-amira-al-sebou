-- ============================================================
-- 03_fix_customers.sql
-- بيصلّح إيه: عملاء: التليفونات الوهمية (335 من 335) والتكرار بالاسم (الأسماء مجهّلة).
-- ليه: التليفون الوهمي مينفعش يتستخدم كمفتاح، والاسم المكرر مش معناه نفس الشخص (قرار 1 من مرحلة الفحص).
-- وإزاي: بنضيف phone_is_valid (false لكل TEST/N-A/000) من غير ما نمسح التليفون الأصلي، وبنوثّق إن name_normalized للمطابقة بس والهوية = customers.id. مفيش دمج.
-- الخطوات الأربعة: (1) عدّ الصفوف قبل  (2) طبّق  (3) سجّل في audit.repair_log  (4) تحقق بعد
-- ============================================================
BEGIN;

CREATE TEMP TABLE _fix (
    issue_id text, table_name text, column_name text, action text,
    rows_affected integer, sample_ids integer[], reason text,
    before_example text, after_example text
) ON COMMIT DROP;

-- ===== الخطوة 1: عدّ الصفوف المتأثرة (قبل التصليح) =====
-- ISS-002: customers.phone_is_valid  [FLAG]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-002', 'customers', 'phone_is_valid', 'FLAG',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.customers t WHERE NOT (regexp_replace(t.phone, '[\s\-]', '', 'g') ~ '^(\+?20|0)?1[0125][0-9]{8}$') ORDER BY id LIMIT 2) smp),
       'كل أرقام التليفون وهمية (TEST/N-A/000/XXX/TEL): phone_is_valid = false. التليفون الأصلي في phone ما اتمسحش'
FROM clean.customers t WHERE NOT (regexp_replace(t.phone, '[\s\-]', '', 'g') ~ '^(\+?20|0)?1[0125][0-9]{8}$');

-- ISS-043: customers.name_normalized  [NORMALIZE]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-043', 'customers', 'name_normalized', 'NORMALIZE',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.customers t WHERE t.name IS NOT NULL AND trim(t.name) <> '' AND upper(trim(t.name)) NOT IN ('N/A','NULL') AND EXISTS (SELECT 1 FROM clean.customers o WHERE o.name = t.name AND o.id <> t.id) ORDER BY id LIMIT 2) smp),
       'تكرار الاسم: ما اتدمجش (قرار 1: الأسماء مجهّلة، الهوية = customers.id). اتضاف name_normalized للمطابقة بس، وكل id فاضل'
FROM clean.customers t WHERE t.name IS NOT NULL AND trim(t.name) <> '' AND upper(trim(t.name)) NOT IN ('N/A','NULL') AND EXISTS (SELECT 1 FROM clean.customers o WHERE o.name = t.name AND o.id <> t.id);

-- ISS-044: customers.name_normalized  [NORMALIZE]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-044', 'customers', 'name_normalized', 'NORMALIZE',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.customers t WHERE trim(t.name) <> '' AND upper(trim(t.name)) NOT IN ('N/A','NULL') AND EXISTS (SELECT 1 FROM clean.customers o WHERE audit.stage1_key(o.name) = audit.stage1_key(t.name) AND o.id <> t.id AND trim(o.name) <> '' AND upper(trim(o.name)) NOT IN ('N/A','NULL')) ORDER BY id LIMIT 2) smp),
       'تكرار الاسم بعد توحيد الهمزات/ة-ه: ما اتدمجش (قرار 1). name_normalized مفتاح مطابقة وليس هوية. كل id فاضل'
FROM clean.customers t WHERE trim(t.name) <> '' AND upper(trim(t.name)) NOT IN ('N/A','NULL') AND EXISTS (SELECT 1 FROM clean.customers o WHERE audit.stage1_key(o.name) = audit.stage1_key(t.name) AND o.id <> t.id AND trim(o.name) <> '' AND upper(trim(o.name)) NOT IN ('N/A','NULL'));

-- ===== الخطوة 2: طبّق الإصلاح =====
-- phone_is_valid: true بس لو الرقم موبايل مصري صالح (بعد شيل المسافات والشرطات)
ALTER TABLE clean.customers ADD COLUMN phone_is_valid boolean;
UPDATE clean.customers t SET phone_is_valid = (regexp_replace(t.phone, '[\s\-]', '', 'g') ~ '^(\+?20|0)?1[0125][0-9]{8}$');

-- التكرار بالاسم: مفيش دمج ولا حذف (قرار 1). name_normalized اتعمل في 01 واتنضّف في 02.
-- (مفيش UPDATE هنا بقصد.)

-- ===== الخطوة 3: سجّل في audit.repair_log (مثال قبل/بعد من أول صفين متأثرين) =====
UPDATE _fix f SET
    before_example = (SELECT string_agg('"' || coalesce(t.phone::text, 'NULL') || '"', ' | ' ORDER BY t.id) FROM clean.customers t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('phone_is_valid=' || t.phone_is_valid::text, ' | ' ORDER BY t.id) FROM clean.customers t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-002' AND f.column_name = 'phone_is_valid';
UPDATE _fix f SET
    before_example = (SELECT string_agg('"' || coalesce(t.name::text, 'NULL') || '"', ' | ' ORDER BY t.id) FROM clean.customers t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('"' || coalesce(t.name_normalized::text, 'NULL') || '"', ' | ' ORDER BY t.id) FROM clean.customers t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-043' AND f.column_name = 'name_normalized';
UPDATE _fix f SET
    before_example = (SELECT string_agg('"' || coalesce(t.name::text, 'NULL') || '"', ' | ' ORDER BY t.id) FROM clean.customers t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('"' || coalesce(t.name_normalized::text, 'NULL') || '"', ' | ' ORDER BY t.id) FROM clean.customers t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-044' AND f.column_name = 'name_normalized';

INSERT INTO audit.repair_log (issue_id, table_name, column_name, action, rows_affected, before_example, after_example, reason, script_name)
SELECT issue_id, table_name, column_name, action, rows_affected, before_example, after_example, reason, '03_fix_customers.sql'
FROM _fix ORDER BY issue_id, column_name;

-- ===== الخطوة 4: تحقق إن التصليح نجح (لو فشل بيوقّف الملف ويرجّع كل حاجة) =====
DO $$
BEGIN
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.customers WHERE phone_is_valid IS NULL)) THEN
        RAISE EXCEPTION 'فشل التحقق: phone_is_valid اتملّى لكل صف';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.customers t WHERE t.phone_is_valid AND t.phone ~* 'TEST|XXX|TEL|N/A|null')) THEN
        RAISE EXCEPTION 'فشل التحقق: مفيش تليفون وهمي معلّم valid';
    END IF;
    IF NOT ((SELECT count(*) FROM clean.customers c JOIN public.customers p USING (id) WHERE c.phone IS DISTINCT FROM p.phone) = 0) THEN
        RAISE EXCEPTION 'فشل التحقق: التليفون الأصلي ما اتغيّرش';
    END IF;
    IF NOT ((SELECT count(*) FROM clean.customers) = (SELECT count(*) FROM public.customers) AND (SELECT count(DISTINCT id) FROM clean.customers) = (SELECT count(*) FROM public.customers)) THEN
        RAISE EXCEPTION 'فشل التحقق: ما فيش دمج: 335 عميل بنفس الـ ids';
    END IF;
    IF NOT ((SELECT count(*) FROM clean.invoices c JOIN public.invoices p USING (id) WHERE c.customer_id IS DISTINCT FROM p.customer_id) = 0) THEN
        RAISE EXCEPTION 'فشل التحقق: الفواتير لسه مربوطة بنفس العميل';
    END IF;
END $$;

COMMIT;

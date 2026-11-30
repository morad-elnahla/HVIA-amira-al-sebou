-- ============================================================
-- 00_create_schemas.sql
-- بيعمل إيه: بيجهّز 3 طبقات في القاعدة:
--   public = الأصل (ما بنلمسوش)      clean = نسخة من كل جدول (هنصلّح فيها)      audit = التوثيق
-- ليه: عشان الأصل يفضل زي ما هو، وكل تصليح يتسجّل ويتثبت.
-- وإزاي:
--   1) بنصوّر "بصمة" (checksum) لكل جدول في public قبل أي حاجة.
--   2) بننشئ audit (repair_log, validation_results, ...) ونحمّل فيه قايمة مشاكل المرحلة 1 (94 مشكلة).
--   3) بننسخ كل الجداول الـ 42 من public لـ clean (نفس الصفوف والـ Keys)، وبنعيد الـ Foreign Keys جوه clean.
-- ملحوظة: الملف بيمسح clean و audit ويبنيهم من جديد (آمن للتشغيل أكتر من مرة). public مش بيتلمس.
-- ============================================================
BEGIN;

DROP SCHEMA IF EXISTS clean CASCADE;
DROP SCHEMA IF EXISTS audit CASCADE;
CREATE SCHEMA clean;
CREATE SCHEMA audit;
COMMENT ON SCHEMA clean IS 'النسخة النضيفة: نسخ من جداول public + أعمدة تنضيف وFlags. الأصل في public ما اتغيّرش.';
COMMENT ON SCHEMA audit IS 'التوثيق: repair_log و validation_results وجداول مساعدة.';

-- ---------- audit: قايمة مشاكل المرحلة 1 (مرجع الـ issue_id) ----------
CREATE TABLE audit.stage1_issues (
    issue_id      text PRIMARY KEY,
    table_name    text NOT NULL,
    column_name   text NOT NULL,
    issue_type    text NOT NULL,
    severity      text NOT NULL CHECK (severity IN ('High', 'Med', 'Low')),
    rows_affected integer NOT NULL
);
INSERT INTO audit.stage1_issues (issue_id, table_name, column_name, issue_type, severity, rows_affected) VALUES
  ('ISS-001', 'customers', 'name', 'customers_blank_or_na_name', 'Med', 11),
  ('ISS-002', 'customers', 'phone', 'customers_phone_placeholder', 'High', 335),
  ('ISS-003', 'customers', 'email', 'customers_email_placeholder', 'Med', 335),
  ('ISS-004', 'customers', 'notes', 'customers_notes_placeholder', 'Low', 102),
  ('ISS-005', 'customers', 'name', 'customers_test_names', 'Med', 8),
  ('ISS-006', 'customer_addresses', 'address', 'customer_addresses_placeholder', 'Low', 111),
  ('ISS-007', 'products', 'category_id', 'products_missing_category', 'Med', 461),
  ('ISS-008', 'products', 'image_url', 'products_missing_image', 'Low', 461),
  ('ISS-009', 'products', 'sale_price/cost_price', 'products_zero_price_and_cost', 'Med', 21),
  ('ISS-010', 'invoice_items', 'product_id', 'invoice_items_without_product_link', 'Med', 324),
  ('ISS-011', 'invoice_items', 'unit_cost_price', 'invoice_items_zero_cost', 'High', 324),
  ('ISS-012', 'invoice_items', 'unit_sale_price', 'invoice_items_zero_price', 'Med', 3),
  ('ISS-013', 'sales_people', 'phone', 'sales_people_missing_phone', 'Low', 6),
  ('ISS-014', 'branches', 'phone/address', 'branches_placeholder_contact', 'Low', 2),
  ('ISS-015', 'payments', 'notes', 'payments_expenses_treasury_blank_notes', 'Low', 554),
  ('ISS-016', 'expenses', 'notes', 'payments_expenses_treasury_blank_notes', 'Low', 359),
  ('ISS-017', 'treasury_additions', 'notes', 'payments_expenses_treasury_blank_notes', 'Low', 112),
  ('ISS-018', 'customers', 'name', 'arabic_extra_spaces', 'Med', 22),
  ('ISS-019', 'expenses', 'reason', 'arabic_extra_spaces', 'Med', 3),
  ('ISS-020', 'invoice_items', 'product_name', 'arabic_extra_spaces', 'Med', 7),
  ('ISS-021', 'sales_people', 'name', 'arabic_extra_spaces', 'Med', 1),
  ('ISS-022', 'treasury_additions', 'reason', 'arabic_extra_spaces', 'Med', 1),
  ('ISS-023', 'invoice_items', 'product_name', 'arabic_indic_digits', 'Low', 1),
  ('ISS-024', 'products', 'name', 'arabic_indic_digits', 'Low', 1),
  ('ISS-025', 'treasury_additions', 'reason', 'arabic_indic_digits', 'Low', 1),
  ('ISS-026', 'invoice_items', 'product_name', 'mixed_arabic_latin', 'Low', 3),
  ('ISS-027', 'products', 'name', 'mixed_arabic_latin', 'Low', 2),
  ('ISS-028', 'customers', 'name', 'latin_only_values', 'Med', 6),
  ('ISS-029', 'sales_people', 'name', 'latin_only_values', 'Low', 4),
  ('ISS-030', 'customers', 'name', 'orthography_variant_groups', 'Med', 127),
  ('ISS-031', 'invoice_items', 'product_name', 'orthography_variant_groups', 'Med', 9),
  ('ISS-032', 'products', 'name', 'orthography_variant_groups', 'Med', 2),
  ('ISS-033', 'sales_people', 'name', 'orthography_variant_groups', 'Med', 2),
  ('ISS-034', 'treasury_additions', 'reason', 'orthography_variant_groups', 'Med', 8),
  ('ISS-035', 'products', 'name', 'common_word_spelling_split', 'Low', 1),
  ('ISS-036', 'products', 'name', 'common_word_spelling_split', 'Low', 1),
  ('ISS-037', 'products', 'name', 'common_word_spelling_split', 'Low', 5),
  ('ISS-038', 'products', 'name', 'common_word_spelling_split', 'Low', 24),
  ('ISS-039', 'invoice_items', 'product_name', 'common_word_spelling_split', 'Low', 11),
  ('ISS-040', 'invoice_items', 'product_name', 'common_word_spelling_split', 'Low', 11),
  ('ISS-041', 'invoice_items', 'product_name', 'common_word_spelling_split', 'Low', 17),
  ('ISS-042', 'invoice_items', 'product_name', 'common_word_spelling_split', 'Low', 123),
  ('ISS-043', 'customers', 'name', 'duplicate_customers_exact_name', 'High', 307),
  ('ISS-044', 'customers', 'name', 'duplicate_customers_normalized_name', 'High', 322),
  ('ISS-045', 'customers', 'phone', 'duplicate_customers_phone_digits', 'Med', 17),
  ('ISS-046', 'customers', 'name', 'duplicate_customers_cross_script', 'Med', 6),
  ('ISS-047', 'products', 'name', 'duplicate_products_exact_name', 'Med', 2),
  ('ISS-048', 'products', 'name', 'duplicate_products_normalized_name', 'Med', 4),
  ('ISS-049', 'invoice_items', 'invoice_id+product_name+quantity+unit_sale_price', 'duplicate_invoice_item_rows', 'Low', 6),
  ('ISS-050', 'payments', 'invoice_id+amount', 'repeated_payments_same_invoice_amount', 'Low', 18),
  ('ISS-051', 'invoices', 'customer_id+total+created_at', 'near_identical_invoices_same_customer', 'Low', 6),
  ('ISS-052', 'sales_people', 'name', 'duplicate_sales_people', 'Med', 2),
  ('ISS-053', 'products', 'cost_price', 'negative_values', 'High', 11),
  ('ISS-054', 'products', 'sale_price', 'negative_values', 'High', 11),
  ('ISS-055', 'treasury_additions', 'amount', 'negative_values', 'High', 4),
  ('ISS-056', 'invoices', 'total', 'zero_values', 'Med', 1),
  ('ISS-057', 'treasury_additions', 'amount', 'zero_values', 'Med', 7),
  ('ISS-058', 'products', 'cost_price', 'sentinel_values', 'High', 6),
  ('ISS-059', 'products', 'sale_price', 'sentinel_values', 'High', 6),
  ('ISS-060', 'treasury_additions', 'amount', 'sentinel_values', 'High', 3),
  ('ISS-061', 'expenses', 'amount', 'iqr_outliers', 'Low', 27),
  ('ISS-062', 'invoice_items', 'line_total', 'iqr_outliers', 'Low', 108),
  ('ISS-063', 'invoice_items', 'quantity', 'iqr_outliers', 'Low', 90),
  ('ISS-064', 'invoice_items', 'unit_cost_price', 'iqr_outliers', 'Low', 119),
  ('ISS-065', 'invoice_items', 'unit_sale_price', 'iqr_outliers', 'Low', 134),
  ('ISS-066', 'invoices', 'total', 'iqr_outliers', 'Low', 20),
  ('ISS-067', 'payments', 'amount', 'iqr_outliers', 'Low', 32),
  ('ISS-068', 'products', 'cost_price', 'iqr_outliers', 'Low', 72),
  ('ISS-069', 'products', 'sale_price', 'iqr_outliers', 'Low', 63),
  ('ISS-070', 'treasury_additions', 'amount', 'iqr_outliers', 'Low', 10),
  ('ISS-071', 'invoice_items', 'quantity', 'fractional_quantities', 'Low', 2),
  ('ISS-072', 'products', 'sale_price', 'product_catalog_price_vs_sold_price', 'High', 38),
  ('ISS-073', 'invoice_items', 'product_name vs products.name', 'invoice_item_name_vs_catalog_name', 'Med', 1),
  ('ISS-074', 'invoice_items', 'unit_sale_price vs products.sale_price', 'invoice_item_price_vs_catalog_price', 'Low', 889),
  ('ISS-075', 'invoice_items', 'manual_product vs product_id', 'manual_flag_vs_product_link', 'Low', 876),
  ('ISS-076', 'invoices', 'id', 'invoice_id_gaps', 'Low', 11),
  ('ISS-077', 'invoice_items', 'product_id', 'links_to_archived_or_inactive_records', 'Low', 1),
  ('ISS-078', 'invoices', 'customer_id', 'links_to_archived_or_inactive_records', 'Low', 1),
  ('ISS-079', 'invoices', 'status/paid_amount', 'cancelled_invoices_with_payments', 'High', 3),
  ('ISS-080', 'payments', 'invoice_id/amount', 'cancelled_invoice_payments_repeated_on_replacement', 'High', 3),
  ('ISS-081', 'invoices', 'status vs payment_status', 'invoice_status_vs_payment_status', 'Med', 346),
  ('ISS-082', 'invoices', 'party_type', 'constant_or_unused_invoice_columns', 'Low', 409),
  ('ISS-083', 'invoices', 'shipping_status', 'constant_or_unused_invoice_columns', 'Low', 409),
  ('ISS-084', 'invoices', 'discount_type', 'constant_or_unused_invoice_columns', 'Low', 409),
  ('ISS-085', 'invoices', 'shipping_required', 'constant_or_unused_invoice_columns', 'Low', 409),
  ('ISS-086', 'invoices', 'is_supplier_importer', 'constant_or_unused_invoice_columns', 'Low', 409),
  ('ISS-087', 'invoice_items', 'unit_cost_price', 'items_cost_greater_than_price', 'Med', 14),
  ('ISS-088', 'products', 'cost_price', 'products_cost_greater_than_price', 'Med', 63),
  ('ISS-089', 'customers', 'updated_at', 'future_or_illogical_dates', 'Med', 26),
  ('ISS-090', 'expenses', 'reason', 'refunds_recorded_as_expenses', 'Med', 7),
  ('ISS-091', 'treasury_additions', 'reason', 'treasury_additions_look_like_collections', 'High', 66),
  ('ISS-092', 'invoices', 'customer_id', 'invoices_linked_to_test_or_blank_customers', 'Med', 15),
  ('ISS-093', 'invoice_items', 'price_review_status', 'pending_price_reviews', 'Med', 141),
  ('ISS-094', 'treasury_additions', 'amount', 'treasury_opening_balance_zero', 'Low', 1);

-- ---------- audit: سجل الإصلاحات (الشكل ثابت) ----------
CREATE TABLE audit.repair_log (
    repair_id      serial PRIMARY KEY,
    issue_id       text    NOT NULL REFERENCES audit.stage1_issues (issue_id),
    table_name     text    NOT NULL,
    column_name    text    NOT NULL,
    action         text    NOT NULL CHECK (action IN ('FLAG', 'NULLIFY', 'NORMALIZE', 'EXCLUDE_IN_VIEW')),
    rows_affected  integer NOT NULL,
    before_example text,
    after_example  text,
    reason         text    NOT NULL,
    applied_at     timestamptz NOT NULL DEFAULT now(),
    script_name    text    NOT NULL
);

-- ---------- audit: نتايج التحقق ----------
CREATE TABLE audit.validation_results (
    validation_id  serial PRIMARY KEY,
    check_id       text NOT NULL,
    issue_id       text,
    table_name     text,
    description    text NOT NULL,
    before_value   numeric,
    after_value    numeric,
    expected_after text,
    status         text NOT NULL CHECK (status IN ('PASS', 'FAIL', 'OPEN', 'NO_ACTION', 'INFO')),
    note           text,
    checked_at     timestamptz NOT NULL DEFAULT now()
);

-- ---------- audit: جدول ترجمة النصوص العربي (بيتملّى من clean.py) ----------
CREATE TABLE audit.arabic_text_map (
    source_table    text NOT NULL,
    source_column   text NOT NULL,
    original_text   text NOT NULL,
    clean_text      text,
    normalized_text text,
    PRIMARY KEY (source_table, source_column, original_text)
);

-- ---------- audit: بصمة public قبل التنضيف ----------
CREATE TABLE audit.public_fingerprint (
    table_name text PRIMARY KEY,
    row_count  integer NOT NULL,
    md5_hash   text NOT NULL,
    phase      text NOT NULL,
    captured_at timestamptz NOT NULL DEFAULT now()
);

-- دالة مساعدة: نفس مفتاح التوحيد اللي استخدمته المرحلة 1 (للمقارنة قبل/بعد)
CREATE FUNCTION audit.stage1_key(t text) RETURNS text
LANGUAGE sql IMMUTABLE AS $f$
    SELECT trim(regexp_replace(regexp_replace(translate(lower(t), 'أإآىة', 'ااايه'),
                '[\u064B-\u065F\u0640]', '', 'g'), '\s+', ' ', 'g'))
$f$;

-- ---------- خطوة 1: بصمة public (عدد الصفوف + md5 لمحتوى الجدول) ----------
DO $$
DECLARE
    tbl text;
    n   integer;
    h   text;
BEGIN
    FOR tbl IN SELECT table_name FROM information_schema.tables
               WHERE table_schema = 'public' AND table_type = 'BASE TABLE' ORDER BY table_name
    LOOP
        EXECUTE format('SELECT count(*), md5(coalesce(string_agg(t::text, ''|'' ORDER BY t::text), '''')) FROM public.%I t', tbl)
            INTO n, h;
        INSERT INTO audit.public_fingerprint (table_name, row_count, md5_hash, phase) VALUES (tbl, n, h, 'before');
    END LOOP;
END $$;

-- ---------- خطوة 2: نسخ كل جدول من public إلى clean ----------
-- LIKE بينسخ الأعمدة والـ NOT NULL والـ Primary/Unique Keys (من غير الـ defaults عشان ما نلمسش sequences الأصل).
DO $$
DECLARE
    tbl text;
BEGIN
    FOR tbl IN SELECT table_name FROM information_schema.tables
               WHERE table_schema = 'public' AND table_type = 'BASE TABLE' ORDER BY table_name
    LOOP
        EXECUTE format('CREATE TABLE clean.%I (LIKE public.%I INCLUDING CONSTRAINTS INCLUDING INDEXES)', tbl, tbl);
        EXECUTE format('INSERT INTO clean.%I SELECT * FROM public.%I', tbl, tbl);
    END LOOP;
END $$;

-- ---------- خطوة 3: إعادة الـ Foreign Keys جوه clean (بتشاور على جداول clean) ----------
DO $$
DECLARE
    fk record;
    def text;
BEGIN
    SET LOCAL search_path = public;
    FOR fk IN SELECT conrelid::regclass::text AS child, conname, pg_get_constraintdef(oid) AS d
              FROM pg_constraint WHERE contype = 'f' AND connamespace = 'public'::regnamespace ORDER BY 1, 2
    LOOP
        def := replace(fk.d, 'REFERENCES ', 'REFERENCES clean.');
        EXECUTE format('ALTER TABLE clean.%I ADD CONSTRAINT %I %s', fk.child, fk.conname, def);
    END LOOP;
END $$;

-- ---------- خطوة 4: تحقق (عدد صفوف clean = public لكل جدول) ----------
DO $$
DECLARE
    tbl text;
    a integer;
    b integer;
BEGIN
    FOR tbl IN SELECT table_name FROM information_schema.tables WHERE table_schema = 'public' AND table_type = 'BASE TABLE'
    LOOP
        EXECUTE format('SELECT count(*) FROM public.%I', tbl) INTO a;
        EXECUTE format('SELECT count(*) FROM clean.%I', tbl) INTO b;
        IF a <> b THEN
            RAISE EXCEPTION 'عدد الصفوف مختلف في %: public=% clean=%', tbl, a, b;
        END IF;
    END LOOP;
END $$;

COMMIT;

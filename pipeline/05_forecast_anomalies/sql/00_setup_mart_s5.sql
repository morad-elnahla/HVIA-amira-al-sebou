-- =====================================================================
-- 00_setup_mart_s5 | بيجهّز schema mart_s5 وبياخد "لقطة" من public و clean و audit
-- بيحسب إيه؟  بيعمل schema جديد اسمه mart_s5 (لو موجود بيتمسح ويتبني من الأول)،
--            وبيسجّل لكل جدول في public و clean و audit: عدد الصفوف + بصمة md5 للمحتوى.
-- ليه؟       عشان نثبت في الآخر (99_reconciliation_checks) إننا ما لمسناش أي داتا
--            موجودة: لو العدد أو البصمة اتغيّرت يبقى فيه مشكلة.
-- ملاحظة:    ده الملف الوحيد اللي بيمسح حاجة، ومش بيمسح غير mart_s5.
-- =====================================================================
DROP SCHEMA IF EXISTS mart_s5 CASCADE;
CREATE SCHEMA mart_s5;

CREATE TABLE mart_s5._no_touch (
    phase       text NOT NULL,        -- before / after
    schema_name text NOT NULL,
    table_name  text NOT NULL,
    row_count   bigint NOT NULL,
    md5_hash    text NOT NULL
);

-- لكل جدول عادي (مش view) في الـ 3 schemas: العدد + md5 لكل الصفوف (مرتبة)
DO $$
DECLARE r record; n bigint; h text;
BEGIN
    FOR r IN SELECT table_schema AS s, table_name AS t
             FROM information_schema.tables
             WHERE table_schema IN ('public','clean','audit') AND table_type = 'BASE TABLE'
             ORDER BY 1, 2
    LOOP
        EXECUTE format('SELECT count(*), coalesce(md5(string_agg(x::text, '','' ORDER BY x::text)), md5('''')) FROM %I.%I x', r.s, r.t)
           INTO n, h;
        INSERT INTO mart_s5._no_touch VALUES ('before', r.s, r.t, n, h);
    END LOOP;
END $$;

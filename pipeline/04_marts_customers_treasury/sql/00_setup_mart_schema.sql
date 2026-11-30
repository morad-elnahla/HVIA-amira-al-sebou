-- =====================================================================
-- 00 | إنشاء schema اسمه mart_s4 + لقطة "قبل" لإثبات إننا ما لمسناش public ولا clean
-- بيعمل إيه؟  بينشئ mart_s4 بس (إعادة التشغيل آمنة: بنمسحه ونبنيه من جديد)،
--             وبياخد لقطة (عدد صفوف + md5 للمحتوى) لكل جدول في public و clean و audit.
-- ليه؟        99_reconciliation_checks.sql هياخد لقطة "بعد" ويقارنها بالأولى.
-- =====================================================================
DROP SCHEMA IF EXISTS mart_s4 CASCADE;
CREATE SCHEMA mart_s4;

-- دالة اللقطة: لكل جدول في public/clean/audit ترجّع عدد الصفوف و md5 للمحتوى
CREATE FUNCTION mart_s4.fn_snapshot()
RETURNS TABLE (schema_name text, table_name text, row_count bigint, content_md5 text)
LANGUAGE plpgsql AS $$
DECLARE r record;
BEGIN
    FOR r IN SELECT t.schemaname AS s, t.tablename AS t
             FROM pg_tables t
             WHERE t.schemaname IN ('public', 'clean', 'audit')
             ORDER BY 1, 2
    LOOP
        schema_name := r.s;
        table_name  := r.t;
        EXECUTE format(
            'SELECT count(*), md5(coalesce(string_agg(x::text, ''|'' ORDER BY x::text), '''')) FROM %I.%I x',
            r.s, r.t)
        INTO row_count, content_md5;
        RETURN NEXT;
    END LOOP;
END $$;

CREATE TABLE mart_s4._integrity_before AS SELECT * FROM mart_s4.fn_snapshot();

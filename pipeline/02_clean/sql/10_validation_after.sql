-- ============================================================
-- 10_validation_after.sql
-- بيعمل إيه: بيشغّل نفس فحوصات المرحلة 1 تاني على clean ويقارن "قبل" (public) بـ "بعد" (clean)، وبيثبت معايير القبول.
-- ليه: عشان نثبت بالأرقام إن كل تصليح سليم، والحسابات المالية ما اتغيّرتش، والأصل في public ما اتلمسش.
-- وإزاي:
--   (1) audit.validation_defs: تعريف كل فحص (استعلام قبل على public + استعلام بعد على clean + المتوقع).
--   (2) نشغّل الاستعلامات ونسجّل النتيجة في audit.validation_results (PASS / FAIL).
--   (3) فحوصات جاهزة: تطابق عدد الصفوف، حفظ القيم الأصلية، وبصمة public.
--   (4) audit.issue_coverage: حالة كل مشكلة من الـ 94 (APPLIED / OPEN / NO_ACTION) + نتيجتها في validation_results.
-- المتوقع: 'SAME' = بعد = قبل، رقم = بعد لازم يساويه، 'INFO' = للمعلومية فقط.
-- الخطوات الأربعة: (1) قبل (2) تشغيل (3) تسجيل (4) لو أي FAIL بيوقّف الملف
-- ============================================================
BEGIN;

-- ---------- تعريفات الفحوصات ----------
CREATE TABLE audit.validation_defs (
    check_id    text PRIMARY KEY,
    issue_id    text,
    table_name  text,
    description text NOT NULL,
    before_sql  text NOT NULL,
    after_sql   text NOT NULL,
    expected    text NOT NULL
);
INSERT INTO audit.validation_defs (check_id, issue_id, table_name, description, before_sql, after_sql, expected) VALUES
  ('F01', NULL, NULL, 'إجمالي الفواتير (كل الحالات)', 'SELECT sum(total) FROM public.invoices', 'SELECT sum(total) FROM clean.invoices', 'SAME'),
  ('F02', NULL, NULL, 'إجمالي الفواتير غير الملغاة', 'SELECT sum(total) FROM public.invoices WHERE status <> ''CANCELLED''', 'SELECT sum(total) FROM clean.invoices_active', 'SAME'),
  ('F03', NULL, NULL, 'مجموع المدفوع في الفواتير', 'SELECT sum(paid_amount) FROM public.invoices', 'SELECT sum(paid_amount) FROM clean.invoices', 'SAME'),
  ('F04', NULL, NULL, 'مجموع المتبقي في الفواتير', 'SELECT sum(remaining_amount) FROM public.invoices', 'SELECT sum(remaining_amount) FROM clean.invoices', 'SAME'),
  ('F05', NULL, NULL, 'مجموع الخصومات', 'SELECT sum(discount_amount) FROM public.invoices', 'SELECT sum(discount_amount) FROM clean.invoices', 'SAME'),
  ('F06', NULL, NULL, 'مجموع line_total لبنود الفواتير', 'SELECT sum(line_total) FROM public.invoice_items', 'SELECT sum(line_total) FROM clean.invoice_items', 'SAME'),
  ('F07', NULL, NULL, 'مجموع كل الدفعات (clean.payments، بدون استبعاد)', 'SELECT sum(amount) FROM public.payments', 'SELECT sum(amount) FROM clean.payments', 'SAME'),
  ('F08', NULL, NULL, 'مجموع المصروفات', 'SELECT sum(amount) FROM public.expenses', 'SELECT sum(amount) FROM clean.expenses', 'SAME'),
  ('F09', NULL, NULL, 'مجموع الخزنة (من غير حذف أي مبلغ حتى 1,000,000)', 'SELECT sum(amount) FROM public.treasury_additions', 'SELECT sum(amount) FROM clean.treasury_additions', 'SAME'),
  ('F10', NULL, 'payments', 'مجموع payments_effective = مجموع الدفعات - دفعات الفواتير الملغاة 5 و21 و39', 'SELECT sum(amount) FROM public.payments WHERE invoice_id NOT IN (5, 21, 39)', 'SELECT sum(amount) FROM clean.payments_effective', 'SAME'),
  ('F11', NULL, 'payments', 'تسوية: مجموع payments_effective = مجموع paid_amount للفواتير غير الملغاة', 'SELECT sum(paid_amount) FROM public.invoices WHERE status <> ''CANCELLED''', 'SELECT sum(amount) FROM clean.payments_effective', 'SAME'),
  ('F12', NULL, 'invoices', 'إجمالي الفاتورة = subtotal - خصم + شحن (عدد المخالفات)', 'SELECT count(*) FROM public.invoices WHERE round(subtotal - discount_amount + shipping_price, 2) <> total', 'SELECT count(*) FROM clean.invoices WHERE round(subtotal - discount_amount + shipping_price, 2) <> total', '0'),
  ('F13', NULL, 'invoices', 'subtotal = مجموع line_total للبنود (عدد المخالفات)', 'SELECT count(*) FROM public.invoices i LEFT JOIN (SELECT invoice_id, sum(line_total) s FROM public.invoice_items GROUP BY 1) x ON x.invoice_id = i.id WHERE x.s IS DISTINCT FROM i.subtotal', 'SELECT count(*) FROM clean.invoices i LEFT JOIN (SELECT invoice_id, sum(line_total) s FROM clean.invoice_items GROUP BY 1) x ON x.invoice_id = i.id WHERE x.s IS DISTINCT FROM i.subtotal', '0'),
  ('F14', NULL, 'invoice_items', 'line_total = الكمية × السعر (عدد المخالفات)', 'SELECT count(*) FROM public.invoice_items WHERE round(quantity * unit_sale_price, 2) <> line_total', 'SELECT count(*) FROM clean.invoice_items WHERE round(quantity * unit_sale_price, 2) <> line_total', '0'),
  ('F15', NULL, 'invoices', 'المدفوع = مجموع الدفعات في clean.payments (عدد المخالفات)', 'SELECT count(*) FROM public.invoices i LEFT JOIN (SELECT invoice_id, sum(amount) a FROM public.payments GROUP BY 1) p ON p.invoice_id = i.id WHERE coalesce(p.a, 0) <> i.paid_amount', 'SELECT count(*) FROM clean.invoices i LEFT JOIN (SELECT invoice_id, sum(amount) a FROM clean.payments GROUP BY 1) p ON p.invoice_id = i.id WHERE coalesce(p.a, 0) <> i.paid_amount', '0'),
  ('F16', NULL, 'invoices', 'المدفوع <= الإجمالي (عدد المخالفات)', 'SELECT count(*) FROM public.invoices WHERE paid_amount > total', 'SELECT count(*) FROM clean.invoices WHERE paid_amount > total', '0'),
  ('F17', NULL, 'invoices', 'المتبقي = الإجمالي - المدفوع (عدد المخالفات)', 'SELECT count(*) FROM public.invoices WHERE round(total - paid_amount, 2) <> remaining_amount', 'SELECT count(*) FROM clean.invoices WHERE round(total - paid_amount, 2) <> remaining_amount', '0'),
  ('F18', NULL, 'invoices', 'حالة السداد تطابق المبالغ (عدد المخالفات)', 'SELECT count(*) FROM public.invoices WHERE total > 0 AND ((payment_status = ''PAID'' AND paid_amount < total) OR (payment_status = ''UNPAID'' AND paid_amount > 0) OR (payment_status = ''PARTIAL'' AND (paid_amount <= 0 OR paid_amount >= total)))', 'SELECT count(*) FROM clean.invoices WHERE total > 0 AND ((payment_status = ''PAID'' AND paid_amount < total) OR (payment_status = ''UNPAID'' AND paid_amount > 0) OR (payment_status = ''PARTIAL'' AND (paid_amount <= 0 OR paid_amount >= total)))', '0'),
  ('F19', NULL, NULL, 'عدد الـ Foreign Keys في clean = public', 'SELECT count(*) FROM pg_constraint WHERE contype = ''f'' AND connamespace = ''public''::regnamespace', 'SELECT count(*) FROM pg_constraint WHERE contype = ''f'' AND connamespace = ''clean''::regnamespace', 'SAME'),
  ('F20', NULL, 'customers', 'ما فيش دمج عملاء: عدد العملاء بنفس الـ ids', 'SELECT count(*) FROM public.customers', 'SELECT count(DISTINCT id) FROM clean.customers', 'SAME'),
  ('B01', 'ISS-001', 'customers', 'اسم فاضي/N/A: مفيش اسم نضيف لسه مش NULL', 'SELECT count(*) FROM public.customers WHERE trim(name) = '''' OR upper(trim(name)) IN (''N/A'',''NULL'',''-'',''UNKNOWN'')', 'SELECT count(*) FROM clean.customers WHERE (trim(name) = '''' OR upper(trim(name)) IN (''N/A'',''NULL'',''-'',''UNKNOWN'')) AND (name_clean IS NOT NULL OR name_normalized IS NOT NULL)', '0'),
  ('B02', 'ISS-002', 'customers', 'تليفون غير صالح: مفيش واحد لسه مش معلّم phone_is_valid = false', 'SELECT count(*) FROM public.customers WHERE NOT (regexp_replace(phone, ''[\s\-]'', '''', ''g'') ~ ''^(\+?20|0)?1[0125][0-9]{8}$'')', 'SELECT count(*) FROM clean.customers WHERE NOT (regexp_replace(phone, ''[\s\-]'', '''', ''g'') ~ ''^(\+?20|0)?1[0125][0-9]{8}$'') AND phone_is_valid IS NOT FALSE', '0'),
  ('B03', 'ISS-003', 'customers', 'إيميل وهمي: مفيش email_clean غير NULL', 'SELECT count(*) FROM public.customers WHERE trim(email) = '''' OR lower(trim(email)) IN (''n/a'',''null'',''invalid_email'',''email?'') OR email ~* ''@example\.invalid$''', 'SELECT count(*) FROM clean.customers WHERE (trim(email) = '''' OR lower(trim(email)) IN (''n/a'',''null'',''invalid_email'',''email?'') OR email ~* ''@example\.invalid$'') AND email_clean IS NOT NULL', '0'),
  ('B04', 'ISS-004', 'customers', 'ملاحظات فاضية/N/A: مفيش notes_clean غير NULL', 'SELECT count(*) FROM public.customers WHERE trim(notes) = '''' OR upper(trim(notes)) = ''N/A''', 'SELECT count(*) FROM clean.customers WHERE (trim(notes) = '''' OR upper(trim(notes)) = ''N/A'') AND notes_clean IS NOT NULL', '0'),
  ('B05', 'ISS-006', 'customer_addresses', 'عنوان فاضي/N/A: مفيش address_clean غير NULL', 'SELECT count(*) FROM public.customer_addresses WHERE trim(address) = '''' OR upper(trim(address)) = ''N/A''', 'SELECT count(*) FROM clean.customer_addresses WHERE (trim(address) = '''' OR upper(trim(address)) = ''N/A'') AND address_clean IS NOT NULL', '0'),
  ('B06', 'ISS-014', 'branches', 'تليفون فرع ''00''/عنوان فاضي: مفيش *_clean غير NULL', 'SELECT count(*) FROM public.branches WHERE phone IN ('''', ''0'', ''00'', ''000'') OR trim(address) = ''''', 'SELECT count(*) FROM clean.branches WHERE (phone IN ('''', ''0'', ''00'', ''000'') OR trim(address) = '''') AND (phone_clean IS NOT NULL OR address_clean IS NOT NULL)', '0'),
  ('B07', 'ISS-011', 'invoice_items', 'تكلفة صفر: كل البنود معلّمة cost_known = false', 'SELECT count(*) FROM public.invoice_items WHERE unit_cost_price = 0', 'SELECT count(*) FROM clean.invoice_items WHERE unit_cost_price = 0 AND cost_known IS NOT FALSE', '0'),
  ('B08', 'ISS-054', 'products', 'سعر بيع -10: مفيش واحد لسه في clean.products', 'SELECT count(*) FROM public.products WHERE sale_price = -10', 'SELECT count(*) FROM clean.products WHERE sale_price = -10', '0'),
  ('B09', 'ISS-053', 'products', 'تكلفة -10: مفيش واحد لسه في clean.products', 'SELECT count(*) FROM public.products WHERE cost_price = -10', 'SELECT count(*) FROM clean.products WHERE cost_price = -10', '0'),
  ('B10', 'ISS-059', 'products', 'سعر بيع 999999.99: مفيش واحد لسه', 'SELECT count(*) FROM public.products WHERE sale_price = 999999.99', 'SELECT count(*) FROM clean.products WHERE sale_price = 999999.99', '0'),
  ('B11', 'ISS-058', 'products', 'تكلفة 999999.99: مفيش واحد لسه', 'SELECT count(*) FROM public.products WHERE cost_price = 999999.99', 'SELECT count(*) FROM clean.products WHERE cost_price = 999999.99', '0'),
  ('B12', 'ISS-072', 'invoice_items', 'بنود سعرها بعيد 10 أضعاف عن الكتالوج: مفيش بند منتجه غير معلّم', 'SELECT count(*) FROM public.invoice_items ii JOIN public.products p ON p.id = ii.product_id WHERE p.sale_price > 0 AND p.sale_price < 999999 AND ii.unit_sale_price > 0 AND (ii.unit_sale_price > p.sale_price * 10 OR ii.unit_sale_price < p.sale_price / 10)', 'SELECT count(*) FROM clean.invoice_items ii JOIN clean.products p ON p.id = ii.product_id WHERE p.sale_price_original > 0 AND p.sale_price_original < 999999 AND ii.unit_sale_price > 0 AND (ii.unit_sale_price > p.sale_price_original * 10 OR ii.unit_sale_price < p.sale_price_original / 10) AND NOT p.price_diverges_from_sales', '0'),
  ('B13', 'ISS-055', 'treasury_additions', 'خزنة سالب: كلها flag_suspicious', 'SELECT count(*) FROM public.treasury_additions WHERE amount < 0', 'SELECT count(*) FROM clean.treasury_additions WHERE amount < 0 AND flag_suspicious IS NOT TRUE', '0'),
  ('B14', 'ISS-057', 'treasury_additions', 'خزنة صفر: كلها flag_suspicious', 'SELECT count(*) FROM public.treasury_additions WHERE amount = 0', 'SELECT count(*) FROM clean.treasury_additions WHERE amount = 0 AND flag_suspicious IS NOT TRUE', '0'),
  ('B15', 'ISS-094', 'treasury_additions', 'رصيد أول المدة صفر: معلّم flag_suspicious', 'SELECT count(*) FROM public.treasury_additions WHERE reason ~ ''رصيد'' AND amount = 0', 'SELECT count(*) FROM clean.treasury_additions WHERE reason ~ ''رصيد'' AND amount = 0 AND flag_suspicious IS NOT TRUE', '0'),
  ('B16', 'ISS-060', 'treasury_additions', 'خزنة 1,000,000: كلها flag_outlier', 'SELECT count(*) FROM public.treasury_additions WHERE amount >= 999999', 'SELECT count(*) FROM clean.treasury_additions WHERE amount >= 999999 AND flag_outlier IS NOT TRUE', '0'),
  ('B17', 'ISS-091', 'treasury_additions', 'خزنة باقي/تحصيل: كلها flag_possible_double_count', 'SELECT count(*) FROM public.treasury_additions WHERE reason ~ ''باقي|تحصيل|تحصل|سداد''', 'SELECT count(*) FROM clean.treasury_additions WHERE reason ~ ''باقي|تحصيل|تحصل|سداد'' AND flag_possible_double_count IS NOT TRUE', '0'),
  ('B18', 'ISS-079', 'invoices', 'فواتير ملغاة عليها دفعات: كلها موثّق ليها بديل', 'SELECT count(*) FROM public.invoices WHERE status = ''CANCELLED'' AND paid_amount > 0', 'SELECT count(*) FROM clean.invoices WHERE status = ''CANCELLED'' AND paid_amount > 0 AND replaced_by_invoice_id IS NULL', '0'),
  ('B19', 'ISS-080', 'payments', 'دفعات الملغي المكررة: كلها معلّمة ومستبعدة من payments_effective', 'SELECT count(*) FROM public.payments p JOIN public.invoices i ON i.id = p.invoice_id WHERE i.status = ''CANCELLED'' AND p.invoice_id IN (5, 21, 39)', 'SELECT count(*) FROM clean.payments_effective e JOIN clean.invoices i ON i.id = e.invoice_id WHERE i.status = ''CANCELLED'' AND e.invoice_id IN (5, 21, 39)', '0'),
  ('B201', 'ISS-018', 'customers', 'customers.name_clean: مسافات زايدة (بعد التنضيف)', 'SELECT count(*) FROM public.customers WHERE name ~ ''\s{2,}|^\s|\s$''', 'SELECT count(*) FROM clean.customers WHERE name_clean ~ ''\s{2,}|^\s|\s$''', '0'),
  ('B202', 'ISS-030', 'customers', 'customers: صفوف في مجموعات إملاء مختلفة (نفس المجموعة لازم ليها نفس name_normalized)', 'SELECT coalesce(sum(c), 0) FROM (SELECT count(*) c FROM public.customers WHERE trim(name) <> '''' GROUP BY audit.stage1_key(name) HAVING count(DISTINCT name) > 1) g', 'SELECT coalesce(sum(c), 0) FROM (SELECT count(*) c FROM clean.customers WHERE trim(name) <> '''' GROUP BY audit.stage1_key(name) HAVING count(DISTINCT name_normalized) > 1) g', '0'),
  ('B203', 'ISS-024', 'products', 'products.name_clean: أرقام هندية (بعد التنضيف)', 'SELECT count(*) FROM public.products WHERE name ~ ''[\u0660-\u0669\u06F0-\u06F9]''', 'SELECT count(*) FROM clean.products WHERE name_clean ~ ''[\u0660-\u0669\u06F0-\u06F9]''', '0'),
  ('B204', 'ISS-032', 'products', 'products: صفوف في مجموعات إملاء مختلفة (نفس المجموعة لازم ليها نفس name_normalized)', 'SELECT coalesce(sum(c), 0) FROM (SELECT count(*) c FROM public.products WHERE trim(name) <> '''' GROUP BY audit.stage1_key(name) HAVING count(DISTINCT name) > 1) g', 'SELECT coalesce(sum(c), 0) FROM (SELECT count(*) c FROM clean.products WHERE trim(name) <> '''' GROUP BY audit.stage1_key(name) HAVING count(DISTINCT name_normalized) > 1) g', '0'),
  ('B205', 'ISS-020', 'invoice_items', 'invoice_items.product_name_clean: مسافات زايدة (بعد التنضيف)', 'SELECT count(*) FROM public.invoice_items WHERE product_name ~ ''\s{2,}|^\s|\s$''', 'SELECT count(*) FROM clean.invoice_items WHERE product_name_clean ~ ''\s{2,}|^\s|\s$''', '0'),
  ('B206', 'ISS-023', 'invoice_items', 'invoice_items.product_name_clean: أرقام هندية (بعد التنضيف)', 'SELECT count(*) FROM public.invoice_items WHERE product_name ~ ''[\u0660-\u0669\u06F0-\u06F9]''', 'SELECT count(*) FROM clean.invoice_items WHERE product_name_clean ~ ''[\u0660-\u0669\u06F0-\u06F9]''', '0'),
  ('B207', 'ISS-031', 'invoice_items', 'invoice_items: صفوف في مجموعات إملاء مختلفة (نفس المجموعة لازم ليها نفس product_name_normalized)', 'SELECT coalesce(sum(c), 0) FROM (SELECT count(*) c FROM public.invoice_items WHERE trim(product_name) <> '''' GROUP BY audit.stage1_key(product_name) HAVING count(DISTINCT product_name) > 1) g', 'SELECT coalesce(sum(c), 0) FROM (SELECT count(*) c FROM clean.invoice_items WHERE trim(product_name) <> '''' GROUP BY audit.stage1_key(product_name) HAVING count(DISTINCT product_name_normalized) > 1) g', '0'),
  ('B208', 'ISS-021', 'sales_people', 'sales_people.name_clean: مسافات زايدة (بعد التنضيف)', 'SELECT count(*) FROM public.sales_people WHERE name ~ ''\s{2,}|^\s|\s$''', 'SELECT count(*) FROM clean.sales_people WHERE name_clean ~ ''\s{2,}|^\s|\s$''', '0'),
  ('B209', 'ISS-033', 'sales_people', 'sales_people: صفوف في مجموعات إملاء مختلفة (نفس المجموعة لازم ليها نفس name_normalized)', 'SELECT coalesce(sum(c), 0) FROM (SELECT count(*) c FROM public.sales_people WHERE trim(name) <> '''' GROUP BY audit.stage1_key(name) HAVING count(DISTINCT name) > 1) g', 'SELECT coalesce(sum(c), 0) FROM (SELECT count(*) c FROM clean.sales_people WHERE trim(name) <> '''' GROUP BY audit.stage1_key(name) HAVING count(DISTINCT name_normalized) > 1) g', '0'),
  ('B210', 'ISS-022', 'treasury_additions', 'treasury_additions.reason_clean: مسافات زايدة (بعد التنضيف)', 'SELECT count(*) FROM public.treasury_additions WHERE reason ~ ''\s{2,}|^\s|\s$''', 'SELECT count(*) FROM clean.treasury_additions WHERE reason_clean ~ ''\s{2,}|^\s|\s$''', '0'),
  ('B211', 'ISS-025', 'treasury_additions', 'treasury_additions.reason_clean: أرقام هندية (بعد التنضيف)', 'SELECT count(*) FROM public.treasury_additions WHERE reason ~ ''[\u0660-\u0669\u06F0-\u06F9]''', 'SELECT count(*) FROM clean.treasury_additions WHERE reason_clean ~ ''[\u0660-\u0669\u06F0-\u06F9]''', '0'),
  ('B212', 'ISS-034', 'treasury_additions', 'treasury_additions: صفوف في مجموعات إملاء مختلفة (نفس المجموعة لازم ليها نفس reason_normalized)', 'SELECT coalesce(sum(c), 0) FROM (SELECT count(*) c FROM public.treasury_additions WHERE trim(reason) <> '''' GROUP BY audit.stage1_key(reason) HAVING count(DISTINCT reason) > 1) g', 'SELECT coalesce(sum(c), 0) FROM (SELECT count(*) c FROM clean.treasury_additions WHERE trim(reason) <> '''' GROUP BY audit.stage1_key(reason) HAVING count(DISTINCT reason_normalized) > 1) g', '0'),
  ('B213', 'ISS-019', 'expenses', 'expenses.reason_clean: مسافات زايدة (بعد التنضيف)', 'SELECT count(*) FROM public.expenses WHERE reason ~ ''\s{2,}|^\s|\s$''', 'SELECT count(*) FROM clean.expenses WHERE reason_clean ~ ''\s{2,}|^\s|\s$''', '0'),
  ('I01', 'ISS-043', 'customers', 'تكرار العملاء بنفس الاسم (صفوف في مجموعات): ما اتدمجوش بقرار 1', 'SELECT count(*) FROM public.customers t WHERE trim(name) <> '''' AND upper(trim(name)) NOT IN (''N/A'',''NULL'') AND EXISTS (SELECT 1 FROM public.customers o WHERE o.name = t.name AND o.id <> t.id)', 'SELECT count(*) FROM clean.customers t WHERE trim(name) <> '''' AND upper(trim(name)) NOT IN (''N/A'',''NULL'') AND EXISTS (SELECT 1 FROM clean.customers o WHERE o.name = t.name AND o.id <> t.id)', 'SAME'),
  ('I02', 'ISS-044', 'customers', 'أسماء العملاء الفريدة بعد التوحيد (name_normalized): للمعلومية فقط', 'SELECT count(DISTINCT audit.stage1_key(name)) FROM public.customers WHERE trim(name) <> '''' AND upper(trim(name)) NOT IN (''N/A'',''NULL'')', 'SELECT count(DISTINCT name_normalized) FROM clean.customers WHERE name_normalized IS NOT NULL', 'INFO');

-- ---------- تشغيل الفحوصات: قبل على public، بعد على clean ----------
DO $$
DECLARE
    d record;
    b numeric;
    a numeric;
    exp numeric;
    st text;
BEGIN
    FOR d IN SELECT * FROM audit.validation_defs ORDER BY check_id LOOP
        EXECUTE d.before_sql INTO b;
        EXECUTE d.after_sql  INTO a;
        IF d.expected = 'INFO' THEN
            st := 'INFO';
        ELSE
            exp := CASE WHEN d.expected = 'SAME' THEN b ELSE d.expected::numeric END;
            st := CASE WHEN a = exp THEN 'PASS' ELSE 'FAIL' END;
        END IF;
        INSERT INTO audit.validation_results (check_id, issue_id, table_name, description, before_value, after_value, expected_after, status)
        VALUES (d.check_id, d.issue_id, d.table_name, d.description, b, a, d.expected, st);
    END LOOP;
END $$;

-- ---------- عدد الصفوف: clean = public لكل جدول (صفر حذف) ----------
DO $$
DECLARE
    tbl text;
    a numeric;
    b numeric;
BEGIN
    FOR tbl IN SELECT table_name FROM information_schema.tables WHERE table_schema = 'public' AND table_type = 'BASE TABLE' ORDER BY table_name LOOP
        EXECUTE format('SELECT count(*) FROM public.%I', tbl) INTO b;
        EXECUTE format('SELECT count(*) FROM clean.%I', tbl) INTO a;
        INSERT INTO audit.validation_results (check_id, table_name, description, before_value, after_value, expected_after, status)
        VALUES ('R-' || tbl, tbl, 'عدد الصفوف في clean = public', b, a, 'SAME', CASE WHEN a = b THEN 'PASS' ELSE 'FAIL' END);
    END LOOP;
END $$;

-- ---------- القيم الأصلية محفوظة: كل الأعمدة الأصلية في clean = public (ما عدا أسعار products اللي NULLIFY) ----------
DO $$
DECLARE
    tbl text;
    cols text;
    hp text;
    hc text;
BEGIN
    FOR tbl IN SELECT table_name FROM information_schema.tables WHERE table_schema = 'public' AND table_type = 'BASE TABLE' ORDER BY table_name LOOP
        SELECT string_agg(format('%I', column_name), ', ' ORDER BY ordinal_position) INTO cols
        FROM information_schema.columns
        WHERE table_schema = 'public' AND table_name = tbl
          AND NOT (tbl = 'products' AND column_name IN ('sale_price', 'cost_price'));
        EXECUTE format('SELECT md5(coalesce(string_agg(r::text, ''|'' ORDER BY r::text), '''')) FROM (SELECT %s FROM public.%I) r', cols, tbl) INTO hp;
        EXECUTE format('SELECT md5(coalesce(string_agg(r::text, ''|'' ORDER BY r::text), '''')) FROM (SELECT %s FROM clean.%I) r', cols, tbl) INTO hc;
        INSERT INTO audit.validation_results (check_id, table_name, description, before_value, after_value, expected_after, status, note)
        VALUES ('O-' || tbl, tbl, 'الأعمدة الأصلية في clean مطابقة للأصل (بصمة md5)', 1, CASE WHEN hp = hc THEN 1 ELSE 0 END, 'SAME',
                CASE WHEN hp = hc THEN 'PASS' ELSE 'FAIL' END,
                CASE WHEN tbl = 'products' THEN 'من غير sale_price و cost_price (NULLIFY مقصود، والأصل في *_original)' END);
    END LOOP;
END $$;

-- products: الأسعار الأصلية محفوظة في *_original
INSERT INTO audit.validation_results (check_id, table_name, description, before_value, after_value, expected_after, status)
SELECT 'O-products-prices', 'products', 'sale_price_original / cost_price_original = أسعار public بالظبط (عدد المخالفات)', 0,
       (SELECT count(*) FROM clean.products c JOIN public.products p USING (id)
        WHERE c.sale_price_original IS DISTINCT FROM p.sale_price OR c.cost_price_original IS DISTINCT FROM p.cost_price),
       '0',
       CASE WHEN (SELECT count(*) FROM clean.products c JOIN public.products p USING (id)
                  WHERE c.sale_price_original IS DISTINCT FROM p.sale_price OR c.cost_price_original IS DISTINCT FROM p.cost_price) = 0 THEN 'PASS' ELSE 'FAIL' END;

-- ---------- public ما اتلمسش: نقارن بصمة دلوقتي ببصمة قبل التنضيف ----------
DO $$
DECLARE
    f record;
    n integer;
    h text;
BEGIN
    FOR f IN SELECT * FROM audit.public_fingerprint WHERE phase = 'before' ORDER BY table_name LOOP
        EXECUTE format('SELECT count(*), md5(coalesce(string_agg(t::text, ''|'' ORDER BY t::text), '''')) FROM public.%I t', f.table_name) INTO n, h;
        INSERT INTO audit.validation_results (check_id, table_name, description, before_value, after_value, expected_after, status, note)
        VALUES ('P-' || f.table_name, f.table_name, 'public ما اتغيّرش (بصمة قبل = بصمة بعد)', f.row_count, n, 'SAME',
                CASE WHEN h = f.md5_hash AND n = f.row_count THEN 'PASS' ELSE 'FAIL' END, 'md5=' || h);
        INSERT INTO audit.public_fingerprint (table_name, row_count, md5_hash, phase) VALUES (f.table_name, n, h, 'after')
        ON CONFLICT (table_name) DO NOTHING;
    END LOOP;
END $$;

-- ---------- تغطية الـ 94 مشكلة ----------
CREATE TABLE audit.issue_coverage (
    issue_id    text PRIMARY KEY REFERENCES audit.stage1_issues (issue_id),
    severity    text NOT NULL,
    status      text NOT NULL CHECK (status IN ('APPLIED', 'OPEN', 'NO_ACTION')),
    script_name text,
    note        text
);
CREATE TEMP TABLE _cov (issue_type text, table_name text, status text, script_name text, note text) ON COMMIT DROP;
INSERT INTO _cov VALUES
  ('customers_blank_or_na_name', '*', 'APPLIED', '02', 'name_clean/name_normalized = NULL؛ الأصل محفوظ'),
  ('customers_phone_placeholder', '*', 'APPLIED', '03', 'phone_is_valid = false (قرار 1)'),
  ('customers_email_placeholder', '*', 'APPLIED', '02', 'email_clean = NULL'),
  ('customers_notes_placeholder', '*', 'APPLIED', '02', 'notes_clean = NULL'),
  ('customers_test_names', '*', 'OPEN', '-', 'عملاء تجريبيين: استبعادهم قرار مفتوح (لم يكن في القرارات المعتمدة)'),
  ('customer_addresses_placeholder', '*', 'APPLIED', '02', 'address_clean = NULL'),
  ('products_missing_category', '*', 'OPEN', '-', 'بناء تصنيفات من أسماء المنتجات: محتاج موافقتك على قايمة التصنيفات'),
  ('products_missing_image', '*', 'NO_ACTION', '-', 'مفيش مصدر للصور'),
  ('products_zero_price_and_cost', '*', 'OPEN', '-', 'أسعار صفر (21 منتج): مش ضمن القرارات؛ محتاج تسعير من صاحب المحل'),
  ('invoice_items_without_product_link', '*', 'OPEN', '-', 'ربط البنود اليدوية بمنتجات (324 بند): محتاج قرار؛ التكلفة معلّمة cost_known = false'),
  ('invoice_items_zero_cost', '*', 'APPLIED', '05', 'cost_known = false + view invoice_items_profit (قرار 5)'),
  ('invoice_items_zero_price', '*', 'NO_ACTION', '-', '3 بنود سعرها صفر (هدايا غالبًا): الفاتورة هي الحقيقة'),
  ('sales_people_missing_phone', '*', 'NO_ACTION', '-', 'مفيش مصدر للتليفون'),
  ('branches_placeholder_contact', '*', 'APPLIED', '02', 'phone_clean / address_clean = NULL'),
  ('payments_expenses_treasury_blank_notes', '*', 'NO_ACTION', '-', 'ملاحظات اختيارية'),
  ('arabic_extra_spaces', '*', 'APPLIED', '01/07/08', '*_clean (قرار 6)'),
  ('arabic_indic_digits', '*', 'APPLIED', '01/07', '*_clean: أرقام 0-9 (قرار 6)'),
  ('mixed_arabic_latin', '*', 'NO_ACTION', '-', 'اختلاط طبيعي (أسماء تجارية)'),
  ('latin_only_values', '*', 'OPEN', '-', 'أسماء إنجليزي: محتاج جدول مطابقة يدوي'),
  ('orthography_variant_groups', '*', 'APPLIED', '01/07', '*_normalized (مفتاح مطابقة)؛ النص الأصلي والـ *_clean يفضلوا كما هم'),
  ('common_word_spelling_split', '*', 'OPEN', '-', 'توحيد الإملاء (شنطه/شنطة، اكليرك/اكليريك...): قرار مفتوح'),
  ('duplicate_customers_exact_name', '*', 'APPLIED', '03', 'ما اتدمجوش (قرار 1)؛ name_normalized للمطابقة فقط'),
  ('duplicate_customers_normalized_name', '*', 'APPLIED', '03', 'ما اتدمجوش (قرار 1)'),
  ('duplicate_customers_phone_digits', '*', 'NO_ACTION', '-', 'التليفونات وهمية ومعلّمة phone_is_valid = false'),
  ('duplicate_customers_cross_script', '*', 'OPEN', '-', 'جدول مطابقة إنجليزي/عربي: يدوي'),
  ('duplicate_products_exact_name', '*', 'OPEN', '-', 'منتجات مكررة: قرار الدمج مفتوح'),
  ('duplicate_products_normalized_name', '*', 'OPEN', '-', 'منتجات مكررة بعد التوحيد: قرار الدمج مفتوح'),
  ('duplicate_invoice_item_rows', '*', 'NO_ACTION', '-', 'ممكن بند مقصود؛ الفاتورة هي الحقيقة'),
  ('repeated_payments_same_invoice_amount', '*', 'NO_ACTION', '-', 'أقساط (الفاصل بالأيام)'),
  ('near_identical_invoices_same_customer', '*', 'NO_ACTION', '-', 'فاتورة اتلغت واتعملت من جديد؛ الحالات الـ3 اللي عليها دفعات متوثقة'),
  ('duplicate_sales_people', '*', 'OPEN', '-', 'أميره السبوع (id 5 و6): غالبًا نفس الشخص، محتاج تأكيد'),
  ('negative_values', 'products', 'APPLIED', '04', 'القيمة -10 -> NULL في clean.products؛ الأصل في *_original'),
  ('negative_values', 'treasury_additions', 'APPLIED', '07', 'flag_suspicious (المبلغ ما اتغيّرش)'),
  ('zero_values', 'invoices', 'NO_ACTION', '-', 'الفاتورة 1 ملغاة وإجماليها صفر'),
  ('zero_values', 'treasury_additions', 'APPLIED', '07', 'flag_suspicious'),
  ('sentinel_values', 'products', 'APPLIED', '04', 'القيمة 999999.99 -> NULL في clean.products؛ الأصل في *_original'),
  ('sentinel_values', 'treasury_additions', 'APPLIED', '07', 'flag_outlier (المبلغ ما اتغيّرش)'),
  ('iqr_outliers', '*', 'NO_ACTION', '-', 'مرشّحة مراجعة فقط (طلبيات جملة سليمة)'),
  ('fractional_quantities', '*', 'OPEN', '-', 'الكمية 1.001 في البند: محتاج تأكيد'),
  ('product_catalog_price_vs_sold_price', '*', 'APPLIED', '04', 'price_diverges_from_sales (قرار 4)'),
  ('invoice_item_name_vs_catalog_name', '*', 'NO_ACTION', '-', 'بند واحد (1144): سعره في الفاتورة هو الحقيقة'),
  ('invoice_item_price_vs_catalog_price', '*', 'NO_ACTION', '-', 'كل بنود الكتالوج مختلفة السعر: الكتالوج مش مرجع'),
  ('manual_flag_vs_product_link', '*', 'NO_ACTION', '-', 'سلوك النظام (بند يدوي اتربط بعدين)'),
  ('invoice_id_gaps', '*', 'NO_ACTION', '-', 'فجوات في ids الفواتير: موثّقة فقط'),
  ('links_to_archived_or_inactive_records', '*', 'NO_ACTION', '-', 'طبيعي'),
  ('cancelled_invoices_with_payments', '*', 'APPLIED', '05', 'replaced_by_invoice_id / replaces_invoice_id (قرار 2)'),
  ('cancelled_invoice_payments_repeated_on_replacement', '*', 'APPLIED', '06/09', 'is_duplicate_of_cancelled + payments_effective (قرار 2)'),
  ('invoice_status_vs_payment_status', '*', 'NO_ACTION', '-', 'تحذير للتحليل: استخدم payment_status للسداد، ولا تعتمد على status = NEW'),
  ('constant_or_unused_invoice_columns', '*', 'NO_ACTION', '-', 'أعمدة بلا معلومة'),
  ('items_cost_greater_than_price', '*', 'OPEN', '-', '14 بند تكلفة > سعر: قرار مفتوح (ممكن بيع بخسارة)'),
  ('products_cost_greater_than_price', '*', 'OPEN', '-', '63 منتج تكلفة > سعر: قرار مفتوح'),
  ('future_or_illogical_dates', '*', 'OPEN', '-', 'customers.updated_at < created_at (26): مش ضمن القرارات'),
  ('refunds_recorded_as_expenses', '*', 'OPEN', '-', 'إعادة تصنيف المرتجعات: قرار مفتوح (سؤال 6 في تقرير الفحص reports/profiling)'),
  ('treasury_additions_look_like_collections', '*', 'APPLIED', '07', 'flag_possible_double_count؛ الحكم للمرحلة 4 (قرار 3)'),
  ('invoices_linked_to_test_or_blank_customers', '*', 'OPEN', '-', 'استبعاد فواتير العملاء التجريبيين: قرار مفتوح'),
  ('pending_price_reviews', '*', 'NO_ACTION', '-', 'حالة pending متروكة كما هي'),
  ('treasury_opening_balance_zero', '*', 'APPLIED', '07', 'flag_suspicious');
INSERT INTO audit.issue_coverage (issue_id, severity, status, script_name, note)
SELECT s.issue_id, s.severity, c.status, c.script_name, c.note
FROM audit.stage1_issues s
JOIN _cov c ON c.issue_type = s.issue_type AND (c.table_name = '*' OR c.table_name = s.table_name)
ORDER BY s.issue_id;

-- كل issue مطبّق لازم يكون له صف في repair_log
INSERT INTO audit.validation_results (check_id, issue_id, description, before_value, after_value, expected_after, status, note)
SELECT 'L-' || c.issue_id, c.issue_id, 'مشكلة APPLIED لازم ليها صف في audit.repair_log', 1,
       (SELECT least(count(*), 1) FROM audit.repair_log r WHERE r.issue_id = c.issue_id), 'SAME',
       CASE WHEN EXISTS (SELECT 1 FROM audit.repair_log r WHERE r.issue_id = c.issue_id) THEN 'PASS' ELSE 'FAIL' END, c.note
FROM audit.issue_coverage c WHERE c.status = 'APPLIED';

-- المشاكل OPEN / NO_ACTION: بنسجّلها كما هي (before = rows_affected في المرحلة 1، after = نفسها لأن الأصل ما اتغيّرش)
INSERT INTO audit.validation_results (check_id, issue_id, table_name, description, before_value, after_value, expected_after, status, note)
SELECT 'U-' || c.issue_id, c.issue_id, s.table_name, 'مشكلة متروكة: ' || s.issue_type || ' (' || s.column_name || ')', s.rows_affected, s.rows_affected, 'SAME',
       c.status, c.note
FROM audit.issue_coverage c JOIN audit.stage1_issues s USING (issue_id) WHERE c.status IN ('OPEN', 'NO_ACTION');

-- ---------- الخطوة 4: لو في أي FAIL نوقّف ----------
DO $$
DECLARE
    fails integer;
BEGIN
    SELECT count(*) INTO fails FROM audit.validation_results WHERE status = 'FAIL';
    IF fails > 0 THEN
        RAISE EXCEPTION 'فيه % فحص فشل في audit.validation_results', fails;
    END IF;
    IF (SELECT count(*) FROM audit.issue_coverage) <> 94 THEN
        RAISE EXCEPTION 'لازم كل الـ 94 مشكلة تكون ليها حالة في issue_coverage';
    END IF;
END $$;

COMMIT;

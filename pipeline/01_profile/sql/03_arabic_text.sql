-- ============================================================
-- 03_arabic_text.sql
-- بيفحص إيه: مشاكل الكتابة العربية في الأعمدة النصية المهمة
--   (مسافات زيادة، تشكيل، تطويل، أرقام هندية، خلط عربي/إنجليزي، اختلاف الهمزات و ى/ي و ة/ه).
-- ليه: نفس الاسم المكتوب بطريقتين = صفين مختلفين في التحليل (تكرارات مخفية).
-- الأعمدة المفحوصة: customers.name, products.name, invoice_items.product_name,
--                   expenses.reason, treasury_additions.reason, sales_people.name
-- كل فحص بيرجّع: table_name, column_name, rows_affected, example_values
-- ============================================================

-- @check arabic_extra_spaces
-- مسافات زيادة: مسافتين ورا بعض، أو مسافة في أول/آخر النص.
WITH v AS (
  SELECT 'customers' AS t, 'name' AS c, id, name AS val FROM public.customers
  UNION ALL SELECT 'products', 'name', id, name FROM public.products
  UNION ALL SELECT 'invoice_items', 'product_name', id, product_name FROM public.invoice_items
  UNION ALL SELECT 'expenses', 'reason', id, reason FROM public.expenses
  UNION ALL SELECT 'treasury_additions', 'reason', id, reason FROM public.treasury_additions
  UNION ALL SELECT 'sales_people', 'name', id, name FROM public.sales_people
),
bad AS (
  SELECT t, c, val, id,
         row_number() OVER (PARTITION BY t, c ORDER BY id) AS rn,
         count(*)     OVER (PARTITION BY t, c)             AS cnt
  FROM v WHERE val ~ '\s{2,}' OR val ~ '^\s|\s$'
)
SELECT t AS table_name, c AS column_name, max(cnt)::int AS rows_affected,
       string_agg(CASE WHEN rn <= 5 THEN '"' || val || '"' END, ' | ' ORDER BY rn) AS example_values
FROM bad GROUP BY t, c ORDER BY t, c;

-- @check arabic_tashkeel_tatweel
-- تشكيل (فتحة/ضمة...) أو تطويل (ـ).
WITH v AS (
  SELECT 'customers' AS t, 'name' AS c, id, name AS val FROM public.customers
  UNION ALL SELECT 'products', 'name', id, name FROM public.products
  UNION ALL SELECT 'invoice_items', 'product_name', id, product_name FROM public.invoice_items
  UNION ALL SELECT 'expenses', 'reason', id, reason FROM public.expenses
  UNION ALL SELECT 'treasury_additions', 'reason', id, reason FROM public.treasury_additions
  UNION ALL SELECT 'sales_people', 'name', id, name FROM public.sales_people
),
bad AS (
  SELECT t, c, val, id,
         row_number() OVER (PARTITION BY t, c ORDER BY id) AS rn,
         count(*)     OVER (PARTITION BY t, c)             AS cnt
  FROM v WHERE val ~ '[\u064B-\u065F\u0640]'
)
SELECT t AS table_name, c AS column_name, max(cnt)::int AS rows_affected,
       string_agg(CASE WHEN rn <= 5 THEN '"' || val || '"' END, ' | ' ORDER BY rn) AS example_values
FROM bad GROUP BY t, c ORDER BY t, c;

-- @check arabic_indic_digits
-- أرقام هندية/عربية (٠-٩ أو ۰-۹) جوه النص، بدل الأرقام الإنجليزية.
WITH v AS (
  SELECT 'customers' AS t, 'name' AS c, id, name AS val FROM public.customers
  UNION ALL SELECT 'products', 'name', id, name FROM public.products
  UNION ALL SELECT 'invoice_items', 'product_name', id, product_name FROM public.invoice_items
  UNION ALL SELECT 'expenses', 'reason', id, reason FROM public.expenses
  UNION ALL SELECT 'treasury_additions', 'reason', id, reason FROM public.treasury_additions
  UNION ALL SELECT 'sales_people', 'name', id, name FROM public.sales_people
),
bad AS (
  SELECT t, c, val, id,
         row_number() OVER (PARTITION BY t, c ORDER BY id) AS rn,
         count(*)     OVER (PARTITION BY t, c)             AS cnt
  FROM v WHERE val ~ '[\u0660-\u0669\u06F0-\u06F9]'
)
SELECT t AS table_name, c AS column_name, max(cnt)::int AS rows_affected,
       string_agg(CASE WHEN rn <= 5 THEN '"' || val || '"' END, ' | ' ORDER BY rn) AS example_values
FROM bad GROUP BY t, c ORDER BY t, c;

-- @check mixed_arabic_latin
-- عربي وإنجليزي في نفس القيمة.
WITH v AS (
  SELECT 'customers' AS t, 'name' AS c, id, name AS val FROM public.customers
  UNION ALL SELECT 'products', 'name', id, name FROM public.products
  UNION ALL SELECT 'invoice_items', 'product_name', id, product_name FROM public.invoice_items
  UNION ALL SELECT 'expenses', 'reason', id, reason FROM public.expenses
  UNION ALL SELECT 'treasury_additions', 'reason', id, reason FROM public.treasury_additions
  UNION ALL SELECT 'sales_people', 'name', id, name FROM public.sales_people
),
bad AS (
  SELECT t, c, val, id,
         row_number() OVER (PARTITION BY t, c ORDER BY id) AS rn,
         count(*)     OVER (PARTITION BY t, c)             AS cnt
  FROM v WHERE val ~ '[\u0600-\u06FF]' AND val ~ '[A-Za-z]'
)
SELECT t AS table_name, c AS column_name, max(cnt)::int AS rows_affected,
       string_agg(CASE WHEN rn <= 5 THEN '"' || val || '"' END, ' | ' ORDER BY rn) AS example_values
FROM bad GROUP BY t, c ORDER BY t, c;

-- @check latin_only_values
-- قيم إنجليزية بالكامل في عمود أغلبه عربي (مش N/A أو NULL).
WITH v AS (
  SELECT 'customers' AS t, 'name' AS c, id, name AS val FROM public.customers
  UNION ALL SELECT 'products', 'name', id, name FROM public.products
  UNION ALL SELECT 'invoice_items', 'product_name', id, product_name FROM public.invoice_items
  UNION ALL SELECT 'expenses', 'reason', id, reason FROM public.expenses
  UNION ALL SELECT 'treasury_additions', 'reason', id, reason FROM public.treasury_additions
  UNION ALL SELECT 'sales_people', 'name', id, name FROM public.sales_people
),
bad AS (
  SELECT t, c, val, id,
         row_number() OVER (PARTITION BY t, c ORDER BY id) AS rn,
         count(*)     OVER (PARTITION BY t, c)             AS cnt
  FROM v WHERE val ~ '[A-Za-z]' AND val !~ '[\u0600-\u06FF]' AND upper(trim(val)) NOT IN ('N/A','NULL')
)
SELECT t AS table_name, c AS column_name, max(cnt)::int AS rows_affected,
       string_agg(CASE WHEN rn <= 5 THEN '"' || val || '"' END, ' | ' ORDER BY rn) AS example_values
FROM bad GROUP BY t, c ORDER BY t, c;

-- @check orthography_variant_groups
-- اختلاف الهمزات (أ/إ/ا)، ى/ي، ة/ه، المسافات: نفس النص بعد التوحيد له أكتر من شكل خام.
-- rows_affected = عدد الصفوف اللي ليها شكل تاني للنص نفسه (مش مجرد تكرار متطابق).
-- ملحوظة: ال Normalization هنا: أإآ->ا ، ى->ي ، ة->ه ، شيل التشكيل والتطويل ، وحّد المسافات ، lower.
WITH v AS (
  SELECT 'customers' AS t, 'name' AS c, id, name AS val FROM public.customers
  UNION ALL SELECT 'products', 'name', id, name FROM public.products
  UNION ALL SELECT 'invoice_items', 'product_name', id, product_name FROM public.invoice_items
  UNION ALL SELECT 'expenses', 'reason', id, reason FROM public.expenses
  UNION ALL SELECT 'treasury_additions', 'reason', id, reason FROM public.treasury_additions
  UNION ALL SELECT 'sales_people', 'name', id, name FROM public.sales_people
),
n AS (
  SELECT t, c, id, val, trim(regexp_replace(regexp_replace(translate(lower(val), 'أإآىة', 'ااايه'), '[\u064B-\u065F\u0640]', '', 'g'), '\s+', ' ', 'g')) AS nv FROM v WHERE trim(val) <> ''
),
groups AS (
  SELECT t, c, nv, count(*) AS rows_in_group, count(DISTINCT val) AS raw_forms,
         string_agg(DISTINCT '"' || val || '"', ' / ') AS forms
  FROM n GROUP BY t, c, nv
  HAVING count(DISTINCT val) > 1
),
ranked AS (
  SELECT *, row_number() OVER (PARTITION BY t, c ORDER BY rows_in_group DESC, nv) AS rn FROM groups
)
SELECT t AS table_name, c AS column_name, sum(rows_in_group)::int AS rows_affected,
       count(*)::text || ' مجموعة. أمثلة: ' ||
       string_agg(CASE WHEN rn <= 3 THEN left(forms, 90) END, ' || ' ORDER BY rn) AS example_values
FROM ranked GROUP BY t, c ORDER BY t, c;

-- @check common_word_spelling_split
-- نفس الكلمة بتتكتب بطريقتين في أسماء المنتجات (شنطه/شنطة، اكليرك/اكليريك، سره/سرة، شوكليت/شيكولات).
-- rows_affected = عدد صفوف الشكل الأقل استخدامًا (أقل عدد هنضطر نغيّره لو وحّدنا الكلمة).
-- ملحوظة: اكليرك/اكليريك و شوكليت/شيكولات اختلاف إملائي مش مجرد همزة، محتاج قرار منك (سؤال مفتوح).
SELECT 'products' AS table_name, 'name' AS column_name,
       least(count(*) FILTER (WHERE name LIKE '%شنطه%'), count(*) FILTER (WHERE name LIKE '%شنطة%'))::int AS rows_affected,
       'شنطه: ' || count(*) FILTER (WHERE name LIKE '%شنطه%') || ' صف / شنطة: ' || count(*) FILTER (WHERE name LIKE '%شنطة%') || ' صف' AS example_values
FROM public.products
UNION ALL
SELECT 'products' AS table_name, 'name' AS column_name,
       least(count(*) FILTER (WHERE name LIKE '%اكليرك%'), count(*) FILTER (WHERE name LIKE '%اكليريك%'))::int AS rows_affected,
       'اكليرك: ' || count(*) FILTER (WHERE name LIKE '%اكليرك%') || ' صف / اكليريك: ' || count(*) FILTER (WHERE name LIKE '%اكليريك%') || ' صف' AS example_values
FROM public.products
UNION ALL
SELECT 'products' AS table_name, 'name' AS column_name,
       least(count(*) FILTER (WHERE name LIKE '%سره%'), count(*) FILTER (WHERE name LIKE '%سرة%'))::int AS rows_affected,
       'سره: ' || count(*) FILTER (WHERE name LIKE '%سره%') || ' صف / سرة: ' || count(*) FILTER (WHERE name LIKE '%سرة%') || ' صف' AS example_values
FROM public.products
UNION ALL
SELECT 'products' AS table_name, 'name' AS column_name,
       least(count(*) FILTER (WHERE name LIKE '%شوكليت%'), count(*) FILTER (WHERE name LIKE '%شيكولات%'))::int AS rows_affected,
       'شوكليت: ' || count(*) FILTER (WHERE name LIKE '%شوكليت%') || ' صف / شيكولات: ' || count(*) FILTER (WHERE name LIKE '%شيكولات%') || ' صف' AS example_values
FROM public.products
UNION ALL
SELECT 'invoice_items' AS table_name, 'product_name' AS column_name,
       least(count(*) FILTER (WHERE product_name LIKE '%شنطه%'), count(*) FILTER (WHERE product_name LIKE '%شنطة%'))::int AS rows_affected,
       'شنطه: ' || count(*) FILTER (WHERE product_name LIKE '%شنطه%') || ' صف / شنطة: ' || count(*) FILTER (WHERE product_name LIKE '%شنطة%') || ' صف' AS example_values
FROM public.invoice_items
UNION ALL
SELECT 'invoice_items' AS table_name, 'product_name' AS column_name,
       least(count(*) FILTER (WHERE product_name LIKE '%اكليرك%'), count(*) FILTER (WHERE product_name LIKE '%اكليريك%'))::int AS rows_affected,
       'اكليرك: ' || count(*) FILTER (WHERE product_name LIKE '%اكليرك%') || ' صف / اكليريك: ' || count(*) FILTER (WHERE product_name LIKE '%اكليريك%') || ' صف' AS example_values
FROM public.invoice_items
UNION ALL
SELECT 'invoice_items' AS table_name, 'product_name' AS column_name,
       least(count(*) FILTER (WHERE product_name LIKE '%سره%'), count(*) FILTER (WHERE product_name LIKE '%سرة%'))::int AS rows_affected,
       'سره: ' || count(*) FILTER (WHERE product_name LIKE '%سره%') || ' صف / سرة: ' || count(*) FILTER (WHERE product_name LIKE '%سرة%') || ' صف' AS example_values
FROM public.invoice_items
UNION ALL
SELECT 'invoice_items' AS table_name, 'product_name' AS column_name,
       least(count(*) FILTER (WHERE product_name LIKE '%شوكليت%'), count(*) FILTER (WHERE product_name LIKE '%شيكولات%'))::int AS rows_affected,
       'شوكليت: ' || count(*) FILTER (WHERE product_name LIKE '%شوكليت%') || ' صف / شيكولات: ' || count(*) FILTER (WHERE product_name LIKE '%شيكولات%') || ' صف' AS example_values
FROM public.invoice_items;

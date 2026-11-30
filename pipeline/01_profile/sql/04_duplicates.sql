-- ============================================================
-- 04_duplicates.sql
-- بيفحص إيه: التكرارات (عملاء بالاسم/التليفون، منتجات بالاسم، فواتير بالرقم، دفعات، بنود، مندوبين).
-- ليه: التكرار بيعمل عدّ غلط (عدد العملاء، أكتر منتج مبيعًا) ولازم نعرفه قبل الدمج.
-- كل فحص بيرجّع: table_name, column_name, rows_affected, example_values
-- rows_affected = عدد الصفوف الداخلة في مجموعات مكررة (مش عدد المجموعات).
-- ============================================================

-- @check duplicate_customers_exact_name
-- عملاء بنفس الاسم بالظبط (بعد استبعاد الفاضي و N/A).
WITH g AS (
  SELECT name, count(*) AS c, array_agg(id ORDER BY id) AS ids FROM public.customers
  WHERE trim(name) <> '' AND upper(trim(name)) NOT IN ('N/A','NULL')
  GROUP BY name HAVING count(*) > 1
),
r AS (SELECT *, row_number() OVER (ORDER BY c DESC, name) AS rn FROM g)
SELECT 'customers' AS table_name, 'name' AS column_name, coalesce(sum(c), 0)::int AS rows_affected,
       count(*)::text || ' مجموعة. أكبر مجموعات: ' ||
       string_agg(CASE WHEN rn <= 3 THEN '"' || name || '" x' || c END, ' | ' ORDER BY rn) AS example_values
FROM r;

-- @check duplicate_customers_normalized_name
-- عملاء بنفس الاسم بعد توحيد الهمزات والمسافات (ا/أ/إ، ى/ي، ة/ه، مسافات، حروف كبيرة/صغيرة).
-- redundant = كام صف زيادة لو دمجنا كل مجموعة في صف واحد.
WITH n AS (
  SELECT id, regexp_replace(translate(lower(trim(name)), 'أإآىة', 'ااايه'), '\s+', ' ', 'g') AS nv, name
  FROM public.customers
  WHERE trim(name) <> '' AND upper(trim(name)) NOT IN ('N/A','NULL')
),
g AS (SELECT nv, count(*) AS c, count(DISTINCT name) AS raw_forms FROM n GROUP BY nv HAVING count(*) > 1)
SELECT 'customers' AS table_name, 'name' AS column_name, coalesce(sum(c), 0)::int AS rows_affected,
       count(*)::text || ' مجموعة، ' || coalesce(sum(c) - count(*), 0)::text || ' صف زيادة (redundant). عدد الأسماء الفريدة بعد التوحيد: '
       || (SELECT count(DISTINCT nv) FROM n) AS example_values
FROM g;

-- @check duplicate_customers_phone_digits
-- عملاء بنفس أرقام التليفون (بعد شيل أي حروف أو رموز)، مع استبعاد 000 والفاضي.
-- ملحوظة: الأرقام دي تدريبية (TEST-010-0000x)؛ مجموعة 01000001 فيها 9 عملاء بأسماء مختلفة غالبًا.
WITH p AS (
  SELECT id, name, phone, regexp_replace(phone, '\D', '', 'g') AS digits
  FROM public.customers WHERE phone ~ '[0-9]'
),
g AS (
  SELECT digits, count(*) AS c, count(DISTINCT name) AS names, array_agg(id ORDER BY id) AS ids
  FROM p WHERE digits NOT IN ('', '0', '000') GROUP BY digits HAVING count(*) > 1
),
r AS (SELECT *, row_number() OVER (ORDER BY c DESC, digits) AS rn FROM g)
SELECT 'customers' AS table_name, 'phone' AS column_name, coalesce(sum(c), 0)::int AS rows_affected,
       count(*)::text || ' مجموعة. أمثلة: ' ||
       string_agg(CASE WHEN rn <= 3 THEN digits || ' x' || c || ' (أسماء مختلفة: ' || names || ')' END, ' | ' ORDER BY rn) AS example_values
FROM r;

-- @check duplicate_customers_cross_script
-- أسماء إنجليزي لعملاء ليهم نفس الاسم بالعربي (مثلاً OMAR HASSAN = عمر حسن). SQL مش بيترجم؛ بنعدّ الأسماء الإنجليزي بس.
WITH bad AS (
  SELECT id, '"' || trim(name) || '"' AS ex FROM public.customers
  WHERE name ~ '[A-Za-z]' AND name !~ '[\u0600-\u06FF]' AND upper(trim(name)) NOT IN ('N/A','NULL')
)
SELECT 'customers' AS table_name, 'name' AS column_name,
       (SELECT count(*) FROM bad)::int AS rows_affected,
       (SELECT string_agg(DISTINCT ex, ' | ') FROM bad) AS example_values;

-- @check duplicate_products_exact_name
-- منتجات بنفس الاسم بالظبط.
WITH g AS (
  SELECT name, count(*) AS c, array_agg(id ORDER BY id) AS ids,
         string_agg('id=' || id || ' sale=' || sale_price || ' cost=' || cost_price || ' archived=' || archived, ' ; ' ORDER BY id) AS d
  FROM public.products GROUP BY name HAVING count(*) > 1
)
SELECT 'products' AS table_name, 'name' AS column_name, coalesce(sum(c), 0)::int AS rows_affected,
       coalesce(string_agg('"' || name || '" -> ' || d, ' | '), 'لا يوجد') AS example_values
FROM g;

-- @check duplicate_products_normalized_name
-- منتجات بنفس الاسم بعد توحيد الهمزات و ة/ه والمسافات (بتشمل اللي فوق).
WITH n AS (
  SELECT id, name, regexp_replace(translate(lower(trim(name)), 'أإآىة', 'ااايه'), '\s+', ' ', 'g') AS nv FROM public.products
),
g AS (
  SELECT nv, count(*) AS c, string_agg('id=' || id || ':"' || name || '"', ' / ' ORDER BY id) AS d
  FROM n GROUP BY nv HAVING count(*) > 1
)
SELECT 'products' AS table_name, 'name' AS column_name, coalesce(sum(c), 0)::int AS rows_affected,
       coalesce(string_agg(d, ' | '), 'لا يوجد') AS example_values
FROM g;

-- @check duplicate_invoice_numbers
-- رقم الفاتورة لازم يكون فريد.
WITH g AS (SELECT number, count(*) AS c FROM public.invoices GROUP BY number HAVING count(*) > 1)
SELECT 'invoices' AS table_name, 'number' AS column_name, coalesce(sum(c), 0)::int AS rows_affected,
       coalesce(string_agg(number || ' x' || c, ' | '), 'لا يوجد') AS example_values
FROM g;

-- @check duplicate_receipt_numbers
-- رقم إيصال الدفع لازم يكون فريد.
WITH g AS (SELECT receipt_number, count(*) AS c FROM public.payments GROUP BY receipt_number HAVING count(*) > 1)
SELECT 'payments' AS table_name, 'receipt_number' AS column_name, coalesce(sum(c), 0)::int AS rows_affected,
       coalesce(string_agg(receipt_number || ' x' || c, ' | '), 'لا يوجد') AS example_values
FROM g;

-- @check duplicate_product_sku
-- الـ SKU لازم يكون فريد.
WITH g AS (SELECT sku, count(*) AS c FROM public.products GROUP BY sku HAVING count(*) > 1)
SELECT 'products' AS table_name, 'sku' AS column_name, coalesce(sum(c), 0)::int AS rows_affected,
       coalesce(string_agg(sku || ' x' || c, ' | '), 'لا يوجد') AS example_values
FROM g;

-- @check duplicate_invoice_item_rows
-- بنود مكررة جوه نفس الفاتورة (نفس الاسم والكمية والسعر). ممكن تكون إضافة مرتين بالغلط، أو بند مقصود.
WITH g AS (
  SELECT invoice_id, product_name, quantity, unit_sale_price, count(*) AS c
  FROM public.invoice_items GROUP BY 1, 2, 3, 4 HAVING count(*) > 1
)
SELECT 'invoice_items' AS table_name, 'invoice_id+product_name+quantity+unit_sale_price' AS column_name,
       coalesce(sum(c), 0)::int AS rows_affected,
       coalesce(string_agg('inv=' || invoice_id || ' "' || left(product_name, 30) || '" qty=' || quantity || ' price=' || unit_sale_price || ' x' || c, ' | '), 'لا يوجد') AS example_values
FROM g;

-- @check repeated_payments_same_invoice_amount
-- فواتير فيها أكتر من دفعة بنفس المبلغ بالظبط. ممكن تكون أقساط حقيقية (الفرق بينهم أيام) مش تكرار.
WITH g AS (
  SELECT invoice_id, amount, count(*) AS c,
         round(extract(epoch FROM max(paid_at) - min(paid_at)) / 3600) AS gap_hours
  FROM public.payments GROUP BY 1, 2 HAVING count(*) > 1
)
SELECT 'payments' AS table_name, 'invoice_id+amount' AS column_name, coalesce(sum(c), 0)::int AS rows_affected,
       count(*)::text || ' فاتورة. أقل فاصل زمني بين الدفعتين (بالساعات): ' || coalesce(min(gap_hours)::text, '-') AS example_values
FROM g;

-- @check near_identical_invoices_same_customer
-- فواتير لنفس العميل بنفس الإجمالي وفي نفس الدقيقة (إعادة إنشاء فاتورة غالبًا).
WITH g AS (
  SELECT a.id AS a_id, b.id AS b_id, a.customer_id, a.total, a.status AS a_status, b.status AS b_status
  FROM public.invoices a JOIN public.invoices b
    ON a.customer_id = b.customer_id AND a.id < b.id AND a.total = b.total AND a.total > 0
   AND abs(extract(epoch FROM a.created_at - b.created_at)) < 60
)
SELECT 'invoices' AS table_name, 'customer_id+total+created_at' AS column_name, (count(*) * 2)::int AS rows_affected,
       coalesce(string_agg('inv ' || a_id || '(' || a_status || ') & ' || b_id || '(' || b_status || ') total=' || total, ' | '), 'لا يوجد') AS example_values
FROM g;

-- @check duplicate_sales_people
-- مندوبين بنفس الاسم (بعد توحيد الهمزات).
WITH n AS (
  SELECT id, name, branch_id, active, archived, regexp_replace(translate(lower(trim(name)), 'أإآىة', 'ااايه'), '\s+', ' ', 'g') AS nv
  FROM public.sales_people
),
g AS (
  SELECT nv, count(*) AS c,
         string_agg('id=' || id || ' "' || name || '" branch=' || branch_id || ' active=' || active || ' archived=' || archived, ' ; ' ORDER BY id) AS d
  FROM n GROUP BY nv HAVING count(*) > 1
)
SELECT 'sales_people' AS table_name, 'name' AS column_name, coalesce(sum(c), 0)::int AS rows_affected,
       coalesce(string_agg(d, ' | '), 'لا يوجد') AS example_values
FROM g;

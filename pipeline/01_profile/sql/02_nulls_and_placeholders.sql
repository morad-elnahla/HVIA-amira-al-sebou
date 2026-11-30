-- ============================================================
-- 02_nulls_and_placeholders.sql
-- بيفحص إيه: القيم الناقصة (NULL)، النص الفاضي، والقيم الوهمية (N/A, -, 0, unknown, TEST...).
-- ليه: القيم دي بتبوّظ التحليل (عميل من غير تليفون، منتج من غير تكلفة...) ولازم نعرف حجمها قبل التنضيف.
-- كل فحص بيرجّع الأعمدة: table_name, column_name, rows_affected, example_values
-- (ما عدا placeholder_scan: بيرجّع جدول كامل لكل عمود نصي في الجداول المهمة)
-- ============================================================

-- @check placeholder_scan
-- مسح شامل: لكل عمود نصي في الجداول ذات الأولوية، كام صف NULL / فاضي / قيمة وهمية.
SELECT 'invoices' AS table_name, 'number' AS column_name,
       count(*)::int AS total_rows,
       count(*) FILTER (WHERE "number" IS NULL)::int AS null_rows,
       count(*) FILTER (WHERE trim("number"::text) = '')::int AS blank_rows,
       count(*) FILTER (WHERE lower(trim("number"::text)) IN ('n/a','na','null','none','-','--','unknown','0','00','000','?','email?','invalid_email'))::int AS placeholder_rows
FROM public.invoices
UNION ALL
SELECT 'invoices' AS table_name, 'discount_reason' AS column_name,
       count(*)::int AS total_rows,
       count(*) FILTER (WHERE "discount_reason" IS NULL)::int AS null_rows,
       count(*) FILTER (WHERE trim("discount_reason"::text) = '')::int AS blank_rows,
       count(*) FILTER (WHERE lower(trim("discount_reason"::text)) IN ('n/a','na','null','none','-','--','unknown','0','00','000','?','email?','invalid_email'))::int AS placeholder_rows
FROM public.invoices
UNION ALL
SELECT 'invoices' AS table_name, 'shipping_address' AS column_name,
       count(*)::int AS total_rows,
       count(*) FILTER (WHERE "shipping_address" IS NULL)::int AS null_rows,
       count(*) FILTER (WHERE trim("shipping_address"::text) = '')::int AS blank_rows,
       count(*) FILTER (WHERE lower(trim("shipping_address"::text)) IN ('n/a','na','null','none','-','--','unknown','0','00','000','?','email?','invalid_email'))::int AS placeholder_rows
FROM public.invoices
UNION ALL
SELECT 'invoices' AS table_name, 'shipping_receiver_name' AS column_name,
       count(*)::int AS total_rows,
       count(*) FILTER (WHERE "shipping_receiver_name" IS NULL)::int AS null_rows,
       count(*) FILTER (WHERE trim("shipping_receiver_name"::text) = '')::int AS blank_rows,
       count(*) FILTER (WHERE lower(trim("shipping_receiver_name"::text)) IN ('n/a','na','null','none','-','--','unknown','0','00','000','?','email?','invalid_email'))::int AS placeholder_rows
FROM public.invoices
UNION ALL
SELECT 'invoices' AS table_name, 'shipping_receiver_phone' AS column_name,
       count(*)::int AS total_rows,
       count(*) FILTER (WHERE "shipping_receiver_phone" IS NULL)::int AS null_rows,
       count(*) FILTER (WHERE trim("shipping_receiver_phone"::text) = '')::int AS blank_rows,
       count(*) FILTER (WHERE lower(trim("shipping_receiver_phone"::text)) IN ('n/a','na','null','none','-','--','unknown','0','00','000','?','email?','invalid_email'))::int AS placeholder_rows
FROM public.invoices
UNION ALL
SELECT 'invoices' AS table_name, 'shipping_notes' AS column_name,
       count(*)::int AS total_rows,
       count(*) FILTER (WHERE "shipping_notes" IS NULL)::int AS null_rows,
       count(*) FILTER (WHERE trim("shipping_notes"::text) = '')::int AS blank_rows,
       count(*) FILTER (WHERE lower(trim("shipping_notes"::text)) IN ('n/a','na','null','none','-','--','unknown','0','00','000','?','email?','invalid_email'))::int AS placeholder_rows
FROM public.invoices
UNION ALL
SELECT 'invoices' AS table_name, 'payment_notes' AS column_name,
       count(*)::int AS total_rows,
       count(*) FILTER (WHERE "payment_notes" IS NULL)::int AS null_rows,
       count(*) FILTER (WHERE trim("payment_notes"::text) = '')::int AS blank_rows,
       count(*) FILTER (WHERE lower(trim("payment_notes"::text)) IN ('n/a','na','null','none','-','--','unknown','0','00','000','?','email?','invalid_email'))::int AS placeholder_rows
FROM public.invoices
UNION ALL
SELECT 'invoices' AS table_name, 'notes' AS column_name,
       count(*)::int AS total_rows,
       count(*) FILTER (WHERE "notes" IS NULL)::int AS null_rows,
       count(*) FILTER (WHERE trim("notes"::text) = '')::int AS blank_rows,
       count(*) FILTER (WHERE lower(trim("notes"::text)) IN ('n/a','na','null','none','-','--','unknown','0','00','000','?','email?','invalid_email'))::int AS placeholder_rows
FROM public.invoices
UNION ALL
SELECT 'invoices' AS table_name, 'cancel_reason' AS column_name,
       count(*)::int AS total_rows,
       count(*) FILTER (WHERE "cancel_reason" IS NULL)::int AS null_rows,
       count(*) FILTER (WHERE trim("cancel_reason"::text) = '')::int AS blank_rows,
       count(*) FILTER (WHERE lower(trim("cancel_reason"::text)) IN ('n/a','na','null','none','-','--','unknown','0','00','000','?','email?','invalid_email'))::int AS placeholder_rows
FROM public.invoices
UNION ALL
SELECT 'invoice_items' AS table_name, 'product_name' AS column_name,
       count(*)::int AS total_rows,
       count(*) FILTER (WHERE "product_name" IS NULL)::int AS null_rows,
       count(*) FILTER (WHERE trim("product_name"::text) = '')::int AS blank_rows,
       count(*) FILTER (WHERE lower(trim("product_name"::text)) IN ('n/a','na','null','none','-','--','unknown','0','00','000','?','email?','invalid_email'))::int AS placeholder_rows
FROM public.invoice_items
UNION ALL
SELECT 'invoice_items' AS table_name, 'price_override_reason' AS column_name,
       count(*)::int AS total_rows,
       count(*) FILTER (WHERE "price_override_reason" IS NULL)::int AS null_rows,
       count(*) FILTER (WHERE trim("price_override_reason"::text) = '')::int AS blank_rows,
       count(*) FILTER (WHERE lower(trim("price_override_reason"::text)) IN ('n/a','na','null','none','-','--','unknown','0','00','000','?','email?','invalid_email'))::int AS placeholder_rows
FROM public.invoice_items
UNION ALL
SELECT 'invoice_items' AS table_name, 'price_review_note' AS column_name,
       count(*)::int AS total_rows,
       count(*) FILTER (WHERE "price_review_note" IS NULL)::int AS null_rows,
       count(*) FILTER (WHERE trim("price_review_note"::text) = '')::int AS blank_rows,
       count(*) FILTER (WHERE lower(trim("price_review_note"::text)) IN ('n/a','na','null','none','-','--','unknown','0','00','000','?','email?','invalid_email'))::int AS placeholder_rows
FROM public.invoice_items
UNION ALL
SELECT 'payments' AS table_name, 'receipt_number' AS column_name,
       count(*)::int AS total_rows,
       count(*) FILTER (WHERE "receipt_number" IS NULL)::int AS null_rows,
       count(*) FILTER (WHERE trim("receipt_number"::text) = '')::int AS blank_rows,
       count(*) FILTER (WHERE lower(trim("receipt_number"::text)) IN ('n/a','na','null','none','-','--','unknown','0','00','000','?','email?','invalid_email'))::int AS placeholder_rows
FROM public.payments
UNION ALL
SELECT 'payments' AS table_name, 'method' AS column_name,
       count(*)::int AS total_rows,
       count(*) FILTER (WHERE "method" IS NULL)::int AS null_rows,
       count(*) FILTER (WHERE trim("method"::text) = '')::int AS blank_rows,
       count(*) FILTER (WHERE lower(trim("method"::text)) IN ('n/a','na','null','none','-','--','unknown','0','00','000','?','email?','invalid_email'))::int AS placeholder_rows
FROM public.payments
UNION ALL
SELECT 'payments' AS table_name, 'notes' AS column_name,
       count(*)::int AS total_rows,
       count(*) FILTER (WHERE "notes" IS NULL)::int AS null_rows,
       count(*) FILTER (WHERE trim("notes"::text) = '')::int AS blank_rows,
       count(*) FILTER (WHERE lower(trim("notes"::text)) IN ('n/a','na','null','none','-','--','unknown','0','00','000','?','email?','invalid_email'))::int AS placeholder_rows
FROM public.payments
UNION ALL
SELECT 'products' AS table_name, 'sku' AS column_name,
       count(*)::int AS total_rows,
       count(*) FILTER (WHERE "sku" IS NULL)::int AS null_rows,
       count(*) FILTER (WHERE trim("sku"::text) = '')::int AS blank_rows,
       count(*) FILTER (WHERE lower(trim("sku"::text)) IN ('n/a','na','null','none','-','--','unknown','0','00','000','?','email?','invalid_email'))::int AS placeholder_rows
FROM public.products
UNION ALL
SELECT 'products' AS table_name, 'name' AS column_name,
       count(*)::int AS total_rows,
       count(*) FILTER (WHERE "name" IS NULL)::int AS null_rows,
       count(*) FILTER (WHERE trim("name"::text) = '')::int AS blank_rows,
       count(*) FILTER (WHERE lower(trim("name"::text)) IN ('n/a','na','null','none','-','--','unknown','0','00','000','?','email?','invalid_email'))::int AS placeholder_rows
FROM public.products
UNION ALL
SELECT 'customers' AS table_name, 'name' AS column_name,
       count(*)::int AS total_rows,
       count(*) FILTER (WHERE "name" IS NULL)::int AS null_rows,
       count(*) FILTER (WHERE trim("name"::text) = '')::int AS blank_rows,
       count(*) FILTER (WHERE lower(trim("name"::text)) IN ('n/a','na','null','none','-','--','unknown','0','00','000','?','email?','invalid_email'))::int AS placeholder_rows
FROM public.customers
UNION ALL
SELECT 'customers' AS table_name, 'phone' AS column_name,
       count(*)::int AS total_rows,
       count(*) FILTER (WHERE "phone" IS NULL)::int AS null_rows,
       count(*) FILTER (WHERE trim("phone"::text) = '')::int AS blank_rows,
       count(*) FILTER (WHERE lower(trim("phone"::text)) IN ('n/a','na','null','none','-','--','unknown','0','00','000','?','email?','invalid_email'))::int AS placeholder_rows
FROM public.customers
UNION ALL
SELECT 'customers' AS table_name, 'email' AS column_name,
       count(*)::int AS total_rows,
       count(*) FILTER (WHERE "email" IS NULL)::int AS null_rows,
       count(*) FILTER (WHERE trim("email"::text) = '')::int AS blank_rows,
       count(*) FILTER (WHERE lower(trim("email"::text)) IN ('n/a','na','null','none','-','--','unknown','0','00','000','?','email?','invalid_email'))::int AS placeholder_rows
FROM public.customers
UNION ALL
SELECT 'customers' AS table_name, 'notes' AS column_name,
       count(*)::int AS total_rows,
       count(*) FILTER (WHERE "notes" IS NULL)::int AS null_rows,
       count(*) FILTER (WHERE trim("notes"::text) = '')::int AS blank_rows,
       count(*) FILTER (WHERE lower(trim("notes"::text)) IN ('n/a','na','null','none','-','--','unknown','0','00','000','?','email?','invalid_email'))::int AS placeholder_rows
FROM public.customers
UNION ALL
SELECT 'sales_people' AS table_name, 'name' AS column_name,
       count(*)::int AS total_rows,
       count(*) FILTER (WHERE "name" IS NULL)::int AS null_rows,
       count(*) FILTER (WHERE trim("name"::text) = '')::int AS blank_rows,
       count(*) FILTER (WHERE lower(trim("name"::text)) IN ('n/a','na','null','none','-','--','unknown','0','00','000','?','email?','invalid_email'))::int AS placeholder_rows
FROM public.sales_people
UNION ALL
SELECT 'sales_people' AS table_name, 'phone' AS column_name,
       count(*)::int AS total_rows,
       count(*) FILTER (WHERE "phone" IS NULL)::int AS null_rows,
       count(*) FILTER (WHERE trim("phone"::text) = '')::int AS blank_rows,
       count(*) FILTER (WHERE lower(trim("phone"::text)) IN ('n/a','na','null','none','-','--','unknown','0','00','000','?','email?','invalid_email'))::int AS placeholder_rows
FROM public.sales_people
UNION ALL
SELECT 'expenses' AS table_name, 'reason' AS column_name,
       count(*)::int AS total_rows,
       count(*) FILTER (WHERE "reason" IS NULL)::int AS null_rows,
       count(*) FILTER (WHERE trim("reason"::text) = '')::int AS blank_rows,
       count(*) FILTER (WHERE lower(trim("reason"::text)) IN ('n/a','na','null','none','-','--','unknown','0','00','000','?','email?','invalid_email'))::int AS placeholder_rows
FROM public.expenses
UNION ALL
SELECT 'expenses' AS table_name, 'notes' AS column_name,
       count(*)::int AS total_rows,
       count(*) FILTER (WHERE "notes" IS NULL)::int AS null_rows,
       count(*) FILTER (WHERE trim("notes"::text) = '')::int AS blank_rows,
       count(*) FILTER (WHERE lower(trim("notes"::text)) IN ('n/a','na','null','none','-','--','unknown','0','00','000','?','email?','invalid_email'))::int AS placeholder_rows
FROM public.expenses
UNION ALL
SELECT 'expenses' AS table_name, 'method' AS column_name,
       count(*)::int AS total_rows,
       count(*) FILTER (WHERE "method" IS NULL)::int AS null_rows,
       count(*) FILTER (WHERE trim("method"::text) = '')::int AS blank_rows,
       count(*) FILTER (WHERE lower(trim("method"::text)) IN ('n/a','na','null','none','-','--','unknown','0','00','000','?','email?','invalid_email'))::int AS placeholder_rows
FROM public.expenses
UNION ALL
SELECT 'treasury_additions' AS table_name, 'reason' AS column_name,
       count(*)::int AS total_rows,
       count(*) FILTER (WHERE "reason" IS NULL)::int AS null_rows,
       count(*) FILTER (WHERE trim("reason"::text) = '')::int AS blank_rows,
       count(*) FILTER (WHERE lower(trim("reason"::text)) IN ('n/a','na','null','none','-','--','unknown','0','00','000','?','email?','invalid_email'))::int AS placeholder_rows
FROM public.treasury_additions
UNION ALL
SELECT 'treasury_additions' AS table_name, 'notes' AS column_name,
       count(*)::int AS total_rows,
       count(*) FILTER (WHERE "notes" IS NULL)::int AS null_rows,
       count(*) FILTER (WHERE trim("notes"::text) = '')::int AS blank_rows,
       count(*) FILTER (WHERE lower(trim("notes"::text)) IN ('n/a','na','null','none','-','--','unknown','0','00','000','?','email?','invalid_email'))::int AS placeholder_rows
FROM public.treasury_additions
UNION ALL
SELECT 'treasury_additions' AS table_name, 'method' AS column_name,
       count(*)::int AS total_rows,
       count(*) FILTER (WHERE "method" IS NULL)::int AS null_rows,
       count(*) FILTER (WHERE trim("method"::text) = '')::int AS blank_rows,
       count(*) FILTER (WHERE lower(trim("method"::text)) IN ('n/a','na','null','none','-','--','unknown','0','00','000','?','email?','invalid_email'))::int AS placeholder_rows
FROM public.treasury_additions;

-- @check customers_blank_or_na_name
-- العميل اللي اسمه فاضي أو N/A: مش هنقدر نعرف مين هو.
WITH bad AS (
  SELECT id, 'id=' || id || ':"' || name || '"' AS ex FROM public.customers
  WHERE trim(name) = '' OR upper(trim(name)) IN ('N/A','NULL','-','UNKNOWN')
)
SELECT 'customers' AS table_name, 'name' AS column_name,
       (SELECT count(*) FROM bad)::int AS rows_affected,
       (SELECT string_agg(ex, ' | ') FROM (SELECT ex FROM bad ORDER BY id LIMIT 5) t) AS example_values;

-- @check customers_phone_placeholder
-- التليفون فاضي أو وهمي (N/A, 000, null, TEST, XXX, TEL:...). مفيش ولا رقم موبايل مصري صحيح في الجدول.
WITH bad AS (
  SELECT id, 'id=' || id || ':"' || phone || '"' AS ex FROM public.customers
  WHERE phone !~ '^(\+?20|0)?1[0125][0-9]{8}$'
)
SELECT 'customers' AS table_name, 'phone' AS column_name,
       (SELECT count(*) FROM bad)::int AS rows_affected,
       (SELECT string_agg(ex, ' | ') FROM (SELECT ex FROM bad ORDER BY id LIMIT 5) t) AS example_values;

-- @check customers_email_placeholder
-- الإيميل فاضي أو وهمي (N/A, NULL, invalid_email, email?, @example.invalid).
WITH bad AS (
  SELECT id, 'id=' || id || ':"' || email || '"' AS ex FROM public.customers
  WHERE trim(email) = '' OR lower(trim(email)) IN ('n/a','null','invalid_email','email?') OR email ~* '@example\.invalid$'
)
SELECT 'customers' AS table_name, 'email' AS column_name,
       (SELECT count(*) FROM bad)::int AS rows_affected,
       (SELECT string_agg(ex, ' | ') FROM (SELECT ex FROM bad ORDER BY id LIMIT 5) t) AS example_values;

-- @check customers_notes_placeholder
-- الملاحظات فاضية أو N/A أو مسافة واحدة بس (فيه صفوف notes = ' ' بطول 1 غير الفاضي الحقيقي).
WITH bad AS (
  SELECT id, 'id=' || id || ':"' || notes || '"(len=' || length(notes) || ')' AS ex FROM public.customers
  WHERE trim(notes) = '' OR upper(trim(notes)) = 'N/A'
)
SELECT 'customers' AS table_name, 'notes' AS column_name,
       (SELECT count(*) FROM bad)::int AS rows_affected,
       (SELECT string_agg(ex, ' | ') FROM (SELECT ex FROM bad ORDER BY id LIMIT 5) t) AS example_values;

-- @check customers_test_names
-- عملاء بأسماء اختبار ("عميل تجريبي") ممكن تكون فواتيرهم مش حقيقية.
WITH bad AS (
  SELECT id, 'id=' || id || ':"' || name || '"' AS ex FROM public.customers WHERE name ~* 'تجريبي|test'
)
SELECT 'customers' AS table_name, 'name' AS column_name,
       (SELECT count(*) FROM bad)::int AS rows_affected,
       (SELECT string_agg(ex, ' | ') FROM (SELECT ex FROM bad ORDER BY id LIMIT 5) t) AS example_values;

-- @check customer_addresses_placeholder
-- العنوان فاضي أو N/A.
WITH bad AS (
  SELECT id, 'id=' || id || ':"' || address || '"' AS ex FROM public.customer_addresses
  WHERE trim(address) = '' OR upper(trim(address)) = 'N/A'
)
SELECT 'customer_addresses' AS table_name, 'address' AS column_name,
       (SELECT count(*) FROM bad)::int AS rows_affected,
       (SELECT string_agg(ex, ' | ') FROM (SELECT ex FROM bad ORDER BY id LIMIT 5) t) AS example_values;

-- @check products_missing_category
-- كل المنتجات من غير تصنيف (category_id = NULL) والجدول categories فاضي.
SELECT 'products' AS table_name, 'category_id' AS column_name,
       count(*)::int AS rows_affected,
       'category_id IS NULL لكل الصفوف؛ categories rows = ' || (SELECT count(*) FROM public.categories) AS example_values
FROM public.products WHERE category_id IS NULL;

-- @check products_missing_image
-- كل المنتجات من غير صورة.
SELECT 'products' AS table_name, 'image_url' AS column_name,
       count(*)::int AS rows_affected,
       'image_url IS NULL لكل الصفوف' AS example_values
FROM public.products WHERE image_url IS NULL;

-- @check products_zero_price_and_cost
-- منتجات سعر البيع أو التكلفة = صفر (غالبًا لسه متسعّرتش).
WITH bad AS (
  SELECT id, 'id=' || id || ':"' || name || '" sale=' || sale_price || ' cost=' || cost_price AS ex
  FROM public.products WHERE sale_price = 0 OR cost_price = 0
)
SELECT 'products' AS table_name, 'sale_price/cost_price' AS column_name,
       (SELECT count(*) FROM bad)::int AS rows_affected,
       (SELECT string_agg(ex, ' | ') FROM (SELECT ex FROM bad ORDER BY id LIMIT 5) t) AS example_values;

-- @check invoice_items_without_product_link
-- بنود فاتورة من غير product_id (اسم حر مكتوب يدويًا) — مش هنقدر نربطها بالكتالوج.
WITH bad AS (
  SELECT id, 'item=' || id || ' inv=' || invoice_id || ':"' || left(product_name, 40) || '"' AS ex
  FROM public.invoice_items WHERE product_id IS NULL
)
SELECT 'invoice_items' AS table_name, 'product_id' AS column_name,
       (SELECT count(*) FROM bad)::int AS rows_affected,
       (SELECT string_agg(ex, ' | ') FROM (SELECT ex FROM bad ORDER BY id LIMIT 3) t) AS example_values;

-- @check invoice_items_zero_cost
-- بنود تكلفتها صفر: مش هنقدر نحسب الربح الحقيقي ليها.
WITH bad AS (
  SELECT id, 'item=' || id || ' inv=' || invoice_id || ' price=' || unit_sale_price || ' cost=' || unit_cost_price AS ex
  FROM public.invoice_items WHERE unit_cost_price = 0
)
SELECT 'invoice_items' AS table_name, 'unit_cost_price' AS column_name,
       (SELECT count(*) FROM bad)::int AS rows_affected,
       (SELECT string_agg(ex, ' | ') FROM (SELECT ex FROM bad ORDER BY id LIMIT 3) t) AS example_values;

-- @check invoice_items_zero_price
-- بنود سعر بيعها صفر (هدايا؟ ولا خطأ؟).
WITH bad AS (
  SELECT id, 'item=' || id || ' inv=' || invoice_id || ':"' || left(product_name, 30) || '"' AS ex
  FROM public.invoice_items WHERE unit_sale_price = 0
)
SELECT 'invoice_items' AS table_name, 'unit_sale_price' AS column_name,
       (SELECT count(*) FROM bad)::int AS rows_affected,
       (SELECT string_agg(ex, ' | ') FROM (SELECT ex FROM bad ORDER BY id LIMIT 5) t) AS example_values;

-- @check sales_people_missing_phone
-- المندوبين كلهم من غير تليفون.
SELECT 'sales_people' AS table_name, 'phone' AS column_name,
       count(*)::int AS rows_affected,
       string_agg('id=' || id || ':"' || name || '"', ' | ' ORDER BY id) AS example_values
FROM public.sales_people WHERE trim(phone) = '';

-- @check branches_placeholder_contact
-- الفروع: التليفون "00" والعنوان فاضي.
SELECT 'branches' AS table_name, 'phone/address' AS column_name,
       count(*)::int AS rows_affected,
       string_agg('id=' || id || ':phone="' || phone || '" address="' || address || '"', ' | ' ORDER BY id) AS example_values
FROM public.branches WHERE phone IN ('', '0', '00', '000') OR trim(address) = '';

-- @check payments_expenses_treasury_blank_notes
-- ملاحظات فاضية في الدفعات والمصاريف والخزنة (معظمها فاضي؛ مش مشكلة كبيرة، بس لازم نعرفه).
SELECT 'payments' AS table_name, 'notes' AS column_name, count(*)::int AS rows_affected,
       'من أصل ' || (SELECT count(*) FROM public.payments) || ' صف' AS example_values
FROM public.payments WHERE trim(notes) = ''
UNION ALL
SELECT 'expenses', 'notes', count(*)::int, 'من أصل ' || (SELECT count(*) FROM public.expenses) || ' صف'
FROM public.expenses WHERE trim(notes) = ''
UNION ALL
SELECT 'treasury_additions', 'notes', count(*)::int, 'من أصل ' || (SELECT count(*) FROM public.treasury_additions) || ' صف'
FROM public.treasury_additions WHERE trim(notes) = '';

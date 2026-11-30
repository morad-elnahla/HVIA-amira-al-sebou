-- ============================================================
-- 06_foreign_keys.sql
-- بيفحص إيه: العلاقات بين الجداول:
--   (أ) الأيتام: صف بيشاور على صف مش موجود (فاتورة بعميل/مندوب مش موجود، بند بمنتج مش موجود، دفعة بفاتورة مش موجودة).
--   (ب) علاقات "منطقية" مش معرّفة كـ Foreign Key (اسم البند vs اسم المنتج، فروع المندوب vs الفاتورة).
-- ليه: القاعدة فيها Foreign Keys معرّفة فعلاً، فمتوقع صفر أيتام. الفحص بيأكد ده بالأرقام.
-- كل فحص بيرجّع: table_name, column_name, rows_affected, example_values
-- ============================================================

-- @check declared_fk_orphans
-- عدد الأيتام لكل Foreign Key معرّف في الجداول ذات الأولوية. صف rows_affected = 0 معناه سليم.
SELECT 'invoices' AS table_name, 'customer_id' AS column_name,
       count(*)::int AS rows_affected,
       coalesce(string_agg('id=' || x.id || ' -> customers.id=' || x.customer_id, ' | ') FILTER (WHERE true), 'لا يوجد أيتام') AS example_values
FROM (SELECT id, customer_id FROM public.invoices WHERE customer_id IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM public.customers p WHERE p.id = invoices.customer_id) LIMIT 5000) x
UNION ALL
SELECT 'invoices' AS table_name, 'created_by_id' AS column_name,
       count(*)::int AS rows_affected,
       coalesce(string_agg('id=' || x.id || ' -> users.id=' || x.created_by_id, ' | ') FILTER (WHERE true), 'لا يوجد أيتام') AS example_values
FROM (SELECT id, created_by_id FROM public.invoices WHERE created_by_id IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM public.users p WHERE p.id = invoices.created_by_id) LIMIT 5000) x
UNION ALL
SELECT 'invoices' AS table_name, 'branch_id' AS column_name,
       count(*)::int AS rows_affected,
       coalesce(string_agg('id=' || x.id || ' -> branches.id=' || x.branch_id, ' | ') FILTER (WHERE true), 'لا يوجد أيتام') AS example_values
FROM (SELECT id, branch_id FROM public.invoices WHERE branch_id IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM public.branches p WHERE p.id = invoices.branch_id) LIMIT 5000) x
UNION ALL
SELECT 'invoices' AS table_name, 'sales_person_id' AS column_name,
       count(*)::int AS rows_affected,
       coalesce(string_agg('id=' || x.id || ' -> sales_people.id=' || x.sales_person_id, ' | ') FILTER (WHERE true), 'لا يوجد أيتام') AS example_values
FROM (SELECT id, sales_person_id FROM public.invoices WHERE sales_person_id IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM public.sales_people p WHERE p.id = invoices.sales_person_id) LIMIT 5000) x
UNION ALL
SELECT 'invoices' AS table_name, 'supplier_id' AS column_name,
       count(*)::int AS rows_affected,
       coalesce(string_agg('id=' || x.id || ' -> supplier_importers.id=' || x.supplier_id, ' | ') FILTER (WHERE true), 'لا يوجد أيتام') AS example_values
FROM (SELECT id, supplier_id FROM public.invoices WHERE supplier_id IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM public.supplier_importers p WHERE p.id = invoices.supplier_id) LIMIT 5000) x
UNION ALL
SELECT 'invoices' AS table_name, 'cancelled_by_id' AS column_name,
       count(*)::int AS rows_affected,
       coalesce(string_agg('id=' || x.id || ' -> users.id=' || x.cancelled_by_id, ' | ') FILTER (WHERE true), 'لا يوجد أيتام') AS example_values
FROM (SELECT id, cancelled_by_id FROM public.invoices WHERE cancelled_by_id IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM public.users p WHERE p.id = invoices.cancelled_by_id) LIMIT 5000) x
UNION ALL
SELECT 'invoice_items' AS table_name, 'invoice_id' AS column_name,
       count(*)::int AS rows_affected,
       coalesce(string_agg('id=' || x.id || ' -> invoices.id=' || x.invoice_id, ' | ') FILTER (WHERE true), 'لا يوجد أيتام') AS example_values
FROM (SELECT id, invoice_id FROM public.invoice_items WHERE invoice_id IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM public.invoices p WHERE p.id = invoice_items.invoice_id) LIMIT 5000) x
UNION ALL
SELECT 'invoice_items' AS table_name, 'product_id' AS column_name,
       count(*)::int AS rows_affected,
       coalesce(string_agg('id=' || x.id || ' -> products.id=' || x.product_id, ' | ') FILTER (WHERE true), 'لا يوجد أيتام') AS example_values
FROM (SELECT id, product_id FROM public.invoice_items WHERE product_id IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM public.products p WHERE p.id = invoice_items.product_id) LIMIT 5000) x
UNION ALL
SELECT 'invoice_items' AS table_name, 'inventory_location_id' AS column_name,
       count(*)::int AS rows_affected,
       coalesce(string_agg('id=' || x.id || ' -> inventory_locations.id=' || x.inventory_location_id, ' | ') FILTER (WHERE true), 'لا يوجد أيتام') AS example_values
FROM (SELECT id, inventory_location_id FROM public.invoice_items WHERE inventory_location_id IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM public.inventory_locations p WHERE p.id = invoice_items.inventory_location_id) LIMIT 5000) x
UNION ALL
SELECT 'payments' AS table_name, 'invoice_id' AS column_name,
       count(*)::int AS rows_affected,
       coalesce(string_agg('id=' || x.id || ' -> invoices.id=' || x.invoice_id, ' | ') FILTER (WHERE true), 'لا يوجد أيتام') AS example_values
FROM (SELECT id, invoice_id FROM public.payments WHERE invoice_id IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM public.invoices p WHERE p.id = payments.invoice_id) LIMIT 5000) x
UNION ALL
SELECT 'payments' AS table_name, 'recorded_by_id' AS column_name,
       count(*)::int AS rows_affected,
       coalesce(string_agg('id=' || x.id || ' -> users.id=' || x.recorded_by_id, ' | ') FILTER (WHERE true), 'لا يوجد أيتام') AS example_values
FROM (SELECT id, recorded_by_id FROM public.payments WHERE recorded_by_id IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM public.users p WHERE p.id = payments.recorded_by_id) LIMIT 5000) x
UNION ALL
SELECT 'products' AS table_name, 'category_id' AS column_name,
       count(*)::int AS rows_affected,
       coalesce(string_agg('id=' || x.id || ' -> categories.id=' || x.category_id, ' | ') FILTER (WHERE true), 'لا يوجد أيتام') AS example_values
FROM (SELECT id, category_id FROM public.products WHERE category_id IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM public.categories p WHERE p.id = products.category_id) LIMIT 5000) x
UNION ALL
SELECT 'expenses' AS table_name, 'created_by_id' AS column_name,
       count(*)::int AS rows_affected,
       coalesce(string_agg('id=' || x.id || ' -> users.id=' || x.created_by_id, ' | ') FILTER (WHERE true), 'لا يوجد أيتام') AS example_values
FROM (SELECT id, created_by_id FROM public.expenses WHERE created_by_id IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM public.users p WHERE p.id = expenses.created_by_id) LIMIT 5000) x
UNION ALL
SELECT 'expenses' AS table_name, 'branch_id' AS column_name,
       count(*)::int AS rows_affected,
       coalesce(string_agg('id=' || x.id || ' -> branches.id=' || x.branch_id, ' | ') FILTER (WHERE true), 'لا يوجد أيتام') AS example_values
FROM (SELECT id, branch_id FROM public.expenses WHERE branch_id IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM public.branches p WHERE p.id = expenses.branch_id) LIMIT 5000) x
UNION ALL
SELECT 'treasury_additions' AS table_name, 'created_by_id' AS column_name,
       count(*)::int AS rows_affected,
       coalesce(string_agg('id=' || x.id || ' -> users.id=' || x.created_by_id, ' | ') FILTER (WHERE true), 'لا يوجد أيتام') AS example_values
FROM (SELECT id, created_by_id FROM public.treasury_additions WHERE created_by_id IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM public.users p WHERE p.id = treasury_additions.created_by_id) LIMIT 5000) x
UNION ALL
SELECT 'treasury_additions' AS table_name, 'branch_id' AS column_name,
       count(*)::int AS rows_affected,
       coalesce(string_agg('id=' || x.id || ' -> branches.id=' || x.branch_id, ' | ') FILTER (WHERE true), 'لا يوجد أيتام') AS example_values
FROM (SELECT id, branch_id FROM public.treasury_additions WHERE branch_id IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM public.branches p WHERE p.id = treasury_additions.branch_id) LIMIT 5000) x
UNION ALL
SELECT 'customer_addresses' AS table_name, 'customer_id' AS column_name,
       count(*)::int AS rows_affected,
       coalesce(string_agg('id=' || x.id || ' -> customers.id=' || x.customer_id, ' | ') FILTER (WHERE true), 'لا يوجد أيتام') AS example_values
FROM (SELECT id, customer_id FROM public.customer_addresses WHERE customer_id IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM public.customers p WHERE p.id = customer_addresses.customer_id) LIMIT 5000) x
UNION ALL
SELECT 'invoice_versions' AS table_name, 'invoice_id' AS column_name,
       count(*)::int AS rows_affected,
       coalesce(string_agg('id=' || x.id || ' -> invoices.id=' || x.invoice_id, ' | ') FILTER (WHERE true), 'لا يوجد أيتام') AS example_values
FROM (SELECT id, invoice_id FROM public.invoice_versions WHERE invoice_id IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM public.invoices p WHERE p.id = invoice_versions.invoice_id) LIMIT 5000) x
UNION ALL
SELECT 'invoice_versions' AS table_name, 'changed_by_id' AS column_name,
       count(*)::int AS rows_affected,
       coalesce(string_agg('id=' || x.id || ' -> users.id=' || x.changed_by_id, ' | ') FILTER (WHERE true), 'لا يوجد أيتام') AS example_values
FROM (SELECT id, changed_by_id FROM public.invoice_versions WHERE changed_by_id IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM public.users p WHERE p.id = invoice_versions.changed_by_id) LIMIT 5000) x
UNION ALL
SELECT 'sales_people' AS table_name, 'branch_id' AS column_name,
       count(*)::int AS rows_affected,
       coalesce(string_agg('id=' || x.id || ' -> branches.id=' || x.branch_id, ' | ') FILTER (WHERE true), 'لا يوجد أيتام') AS example_values
FROM (SELECT id, branch_id FROM public.sales_people WHERE branch_id IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM public.branches p WHERE p.id = sales_people.branch_id) LIMIT 5000) x;

-- @check invoice_item_name_vs_catalog_name
-- بند فاتورة مربوط بمنتج، لكن اسم البند مختلف عن اسم المنتج في الكتالوج.
WITH bad AS (
  SELECT ii.id, 'item=' || ii.id || ' inv=' || ii.invoice_id || ' item_name="' || ii.product_name || '" catalog_name="' || p.name
         || '" sold=' || ii.unit_sale_price || ' catalog=' || p.sale_price AS ex
  FROM public.invoice_items ii JOIN public.products p ON p.id = ii.product_id
  WHERE ii.product_name <> p.name
)
SELECT 'invoice_items' AS table_name, 'product_name vs products.name' AS column_name,
       (SELECT count(*) FROM bad)::int AS rows_affected,
       (SELECT string_agg(ex, ' | ') FROM (SELECT ex FROM bad ORDER BY id LIMIT 5) t) AS example_values;

-- @check invoice_item_price_vs_catalog_price
-- بنود مربوطة بمنتج لكن سعر البيع فيها غير سعر الكتالوج الحالي. (متوقع: الكتالوج التدريبي اتعدّل، والفاتورة هي الأصل.)
WITH bad AS (
  SELECT ii.id, 'item=' || ii.id || ' sold=' || ii.unit_sale_price || ' catalog=' || p.sale_price AS ex
  FROM public.invoice_items ii JOIN public.products p ON p.id = ii.product_id
  WHERE ii.unit_sale_price <> p.sale_price
)
SELECT 'invoice_items' AS table_name, 'unit_sale_price vs products.sale_price' AS column_name,
       (SELECT count(*) FROM bad)::int AS rows_affected,
       (SELECT string_agg(ex, ' | ') FROM (SELECT ex FROM bad ORDER BY id LIMIT 3) t) || ' | من أصل ' ||
       (SELECT count(*) FROM public.invoice_items WHERE product_id IS NOT NULL) || ' بند مربوط' AS example_values;

-- @check manual_flag_vs_product_link
-- manual_product = true ومع ذلك فيه product_id (بند اتكتب يدوي وبعدين اتربط بمنتج) — والعكس: manual = false من غير product_id.
SELECT 'invoice_items' AS table_name, 'manual_product vs product_id' AS column_name,
       count(*)::int AS rows_affected,
       'manual=true مع product_id: ' || count(*) FILTER (WHERE manual_product AND product_id IS NOT NULL)
       || ' | manual=false من غير product_id: ' || count(*) FILTER (WHERE NOT manual_product AND product_id IS NULL)
       || ' | manual=true من غير product_id: ' || count(*) FILTER (WHERE manual_product AND product_id IS NULL) AS example_values
FROM public.invoice_items WHERE (manual_product AND product_id IS NOT NULL) OR (NOT manual_product AND product_id IS NULL);

-- @check invoice_id_gaps
-- أرقام (id) ناقصة في تسلسل الفواتير من 1 لحد أكبر id (فواتير اتمسحت؟).
WITH gaps AS (
  SELECT g AS missing_id FROM generate_series(1, (SELECT max(id) FROM public.invoices)) g
  WHERE NOT EXISTS (SELECT 1 FROM public.invoices i WHERE i.id = g)
)
SELECT 'invoices' AS table_name, 'id' AS column_name, count(*)::int AS rows_affected,
       'ids ناقصة: ' || coalesce(string_agg(missing_id::text, ',' ORDER BY missing_id), 'لا يوجد') AS example_values
FROM gaps;

-- @check salesperson_branch_vs_invoice_branch
-- فاتورة فرعها غير فرع المندوب اللي عملها.
WITH bad AS (
  SELECT i.id, 'inv=' || i.id || ' inv_branch=' || i.branch_id || ' salesperson=' || s.id || ' sp_branch=' || coalesce(s.branch_id::text, 'NULL') AS ex
  FROM public.invoices i JOIN public.sales_people s ON s.id = i.sales_person_id
  WHERE s.branch_id IS DISTINCT FROM i.branch_id
)
SELECT 'invoices' AS table_name, 'branch_id vs sales_people.branch_id' AS column_name,
       (SELECT count(*) FROM bad)::int AS rows_affected,
       coalesce((SELECT string_agg(ex, ' | ') FROM (SELECT ex FROM bad ORDER BY id LIMIT 5) t), 'لا يوجد') AS example_values;

-- @check links_to_archived_or_inactive_records
-- فواتير/بنود شغالة على مندوب أو منتج أو عميل مؤرشف/غير نشط.
SELECT 'invoices' AS table_name, 'sales_person_id' AS column_name, count(*)::int AS rows_affected,
       coalesce('مندوبين: ' || string_agg(DISTINCT s.id::text || '(active=' || s.active || ',archived=' || s.archived || ')', ','), 'لا يوجد') AS example_values
FROM public.invoices i JOIN public.sales_people s ON s.id = i.sales_person_id WHERE s.archived OR NOT s.active
UNION ALL
SELECT 'invoice_items', 'product_id', count(*)::int,
       coalesce('منتجات: ' || string_agg(DISTINCT p.id::text, ','), 'لا يوجد')
FROM public.invoice_items ii JOIN public.products p ON p.id = ii.product_id WHERE p.archived OR NOT p.active
UNION ALL
SELECT 'invoices', 'customer_id', count(*)::int,
       coalesce('عملاء: ' || string_agg(DISTINCT c.id::text, ','), 'لا يوجد')
FROM public.invoices i JOIN public.customers c ON c.id = i.customer_id WHERE c.archived;

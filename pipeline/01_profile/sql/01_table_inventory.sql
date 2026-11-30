-- ============================================================
-- 01_table_inventory.sql
-- بيفحص إيه: عدد الصفوف الفعلي لكل جدول في public، وأي الجداول فاضية.
-- ليه: عشان نتأكد إن الاستيراد كامل، ونعرف الجداول اللي مفيهاش داتا أصلاً.
-- ملحوظة: بنستخدم count(*) الحقيقي مش الإحصائيات التقديرية (n_live_tup).
-- ============================================================

-- @check table_row_counts
SELECT
    table_name,
    (xpath('/row/c/text()',
           query_to_xml(format('SELECT count(*) AS c FROM %I.%I', table_schema, table_name), false, true, '')
          ))[1]::text::int AS row_count
FROM information_schema.tables
WHERE table_schema = 'public' AND table_type = 'BASE TABLE'
ORDER BY table_name;

-- @check table_columns_count
-- عدد الأعمدة لكل جدول (للـ schema_map)
SELECT table_name, count(*)::int AS column_count
FROM information_schema.columns
WHERE table_schema = 'public'
GROUP BY table_name
ORDER BY table_name;

-- @check declared_foreign_keys
-- كل الـ Foreign Keys المعرّفة فعلاً في قاعدة البيانات (للـ schema_map)
SELECT
    conrelid::regclass::text  AS child_table,
    a.attname                 AS child_column,
    confrelid::regclass::text AS parent_table,
    af.attname                AS parent_column
FROM pg_constraint c
JOIN pg_attribute a  ON a.attrelid  = c.conrelid  AND a.attnum  = c.conkey[1]
JOIN pg_attribute af ON af.attrelid = c.confrelid AND af.attnum = c.confkey[1]
WHERE c.contype = 'f' AND c.connamespace = 'public'::regnamespace
ORDER BY child_table, child_column;

-- @check primary_keys
-- الـ Primary Key لكل جدول (للـ schema_map)
SELECT conrelid::regclass::text AS table_name, a.attname AS pk_column
FROM pg_constraint c
JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = c.conkey[1]
WHERE c.contype = 'p' AND c.connamespace = 'public'::regnamespace
ORDER BY 1;

-- @check control_totals
-- أرقام مرجعية (Control Totals) من الداتا الأصلية قبل أي تنضيف. المرحلة 2 لازم تقارن بيها بعد الإصلاح
-- عشان نتأكد إن التنضيف ما غيّرش الحقائق المالية التاريخية.
SELECT 'invoices_count' AS metric, count(*)::numeric AS value FROM public.invoices
UNION ALL SELECT 'invoices_total_all_statuses', sum(total) FROM public.invoices
UNION ALL SELECT 'invoices_total_not_cancelled', sum(total) FROM public.invoices WHERE status <> 'CANCELLED'
UNION ALL SELECT 'invoices_paid_amount_sum', sum(paid_amount) FROM public.invoices
UNION ALL SELECT 'invoices_remaining_amount_sum', sum(remaining_amount) FROM public.invoices
UNION ALL SELECT 'invoices_discount_amount_sum', sum(discount_amount) FROM public.invoices
UNION ALL SELECT 'invoice_items_count', count(*) FROM public.invoice_items
UNION ALL SELECT 'invoice_items_line_total_sum', sum(line_total) FROM public.invoice_items
UNION ALL SELECT 'payments_count', count(*) FROM public.payments
UNION ALL SELECT 'payments_amount_sum', sum(amount) FROM public.payments
UNION ALL SELECT 'expenses_count', count(*) FROM public.expenses
UNION ALL SELECT 'expenses_amount_sum', sum(amount) FROM public.expenses
UNION ALL SELECT 'treasury_additions_count', count(*) FROM public.treasury_additions
UNION ALL SELECT 'treasury_additions_amount_sum_all', sum(amount) FROM public.treasury_additions
UNION ALL SELECT 'treasury_additions_amount_sum_below_999999', sum(amount) FROM public.treasury_additions WHERE amount < 999999
UNION ALL SELECT 'customers_count', count(*) FROM public.customers
UNION ALL SELECT 'products_count', count(*) FROM public.products
UNION ALL SELECT 'sales_people_count', count(*) FROM public.sales_people
ORDER BY 1;

-- @check empty_tables_data_locations
-- الجداول الفاضية، والمكان اللي الداتا بتاعتها متسجلة فيه فعلاً (لو موجودة في مكان تاني)، مع الدليل (رقم من استعلام).
-- العمود data_lives_in فيه "استنتاج" مبني على الدليل؛ الدليل هو الرقم في evidence.
SELECT * FROM (
  SELECT 'refunds' AS empty_table,
         'expenses (سبب فيه مرتجع/استرجاع) + فواتير ملغاة عليها مدفوعات' AS data_lives_in,
         'expenses مرتجع=' || (SELECT count(*) FROM public.expenses WHERE reason ~ 'مرتجع|استرجاع|ارجاع|إرجاع')
         || ' بمجموع ' || coalesce((SELECT sum(amount) FROM public.expenses WHERE reason ~ 'مرتجع|استرجاع|ارجاع|إرجاع'), 0)
         || ' | فواتير ملغاة مدفوعة=' || (SELECT count(*) FROM public.invoices WHERE status = 'CANCELLED' AND paid_amount > 0) AS evidence
  UNION ALL
  SELECT 'inventory_stocks / inventory_movements / inventory_counts / inventory_transfers',
         'مفيش مكان تاني: المخزون مش متتبّع في النظام',
         'products.inventory_managed=true: ' || (SELECT count(*) FROM public.products WHERE inventory_managed)
         || ' من ' || (SELECT count(*) FROM public.products) || ' | inventory_locations=' || (SELECT count(*) FROM public.inventory_locations)
         || ' | invoice_items.inventory_location_id مليان في: ' || (SELECT count(*) FROM public.invoice_items WHERE inventory_location_id IS NOT NULL) || ' بند'
  UNION ALL
  SELECT 'categories',
         'أسماء المنتجات نفسها (التصنيف مكتوب جوه الاسم، مفيش عمود تصنيف)',
         'products.category_id NULL=' || (SELECT count(*) FROM public.products WHERE category_id IS NULL) || ' من ' || (SELECT count(*) FROM public.products)
  UNION ALL
  SELECT 'supplier_purchases / supplier_purchase_items / supplier_payments / importer_credits / importer_credit_payments',
         'expenses (مصاريف شراء وشحن بأسباب نصية حرة) + partner_transactions + supplier_importers',
         'expenses=' || (SELECT count(*) FROM public.expenses) || ' بمجموع ' || (SELECT sum(amount) FROM public.expenses)
         || ' | partner_transactions=' || (SELECT count(*) FROM public.partner_transactions)
         || ' | supplier_importers=' || (SELECT count(*) FROM public.supplier_importers)
         || ' | فواتير is_supplier_importer=true: ' || (SELECT count(*) FROM public.invoices WHERE is_supplier_importer)
  UNION ALL
  SELECT 'payment_proofs',
         'payments.notes + طريقة الدفع (instapay/wallet) بدون صور إثبات',
         'payments instapay=' || (SELECT count(*) FROM public.payments WHERE method = 'instapay')
         || ' wallet=' || (SELECT count(*) FROM public.payments WHERE method = 'wallet')
  UNION ALL
  SELECT 'approval_requests',
         'invoice_items.price_review_* + manual_product_suggestions.status',
         'بنود pending=' || (SELECT count(*) FROM public.invoice_items WHERE price_review_status = 'pending')
         || ' reviewed=' || (SELECT count(*) FROM public.invoice_items WHERE price_review_status = 'reviewed')
         || ' | manual_product_suggestions=' || (SELECT count(*) FROM public.manual_product_suggestions)
  UNION ALL
  SELECT 'sales_targets / scheduled_reports / report_runs / system_settings',
         'مفيش مكان تاني (مش مستخدمة). business_rules فيه إعدادات النظام',
         'business_rules=' || (SELECT count(*) FROM public.business_rules)
) x;

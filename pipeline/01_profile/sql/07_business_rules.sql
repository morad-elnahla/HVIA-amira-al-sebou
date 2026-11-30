-- ============================================================
-- 07_business_rules.sql
-- بيفحص إيه: قواعد العمل:
--   إجمالي الفاتورة = مجموع بنودها - الخصم + الشحن، المدفوع <= الإجمالي، المدفوع = مجموع الدفعات،
--   التكلفة <= سعر البيع، تواريخ مستقبلية أو غير منطقية، حالات (Status) متناقضة، مرتجعات وخزنة.
-- ليه: دي القواعد اللي لو اتكسرت الأرقام المالية مبقتش تتصدّق.
-- كل فحص بيرجّع: table_name, column_name, rows_affected, example_values
-- rows_affected = 0 معناه القاعدة سليمة (بتتسجل كـ "Clean" في التقرير).
-- ============================================================

-- @check invoice_total_formula
-- subtotal - discount_amount + shipping_price لازم = total.
WITH bad AS (
  SELECT id, 'inv=' || id || ' subtotal=' || subtotal || ' discount=' || discount_amount || ' shipping=' || shipping_price || ' total=' || total AS ex
  FROM public.invoices WHERE round(subtotal - discount_amount + shipping_price, 2) <> total
)
SELECT 'invoices' AS table_name, 'total' AS column_name, (SELECT count(*) FROM bad)::int AS rows_affected,
       coalesce((SELECT string_agg(ex, ' | ') FROM (SELECT ex FROM bad ORDER BY id LIMIT 5) t), 'لا يوجد') AS example_values;

-- @check invoice_subtotal_vs_items_sum
-- subtotal لازم = مجموع line_total لبنود الفاتورة.
WITH s AS (SELECT invoice_id, sum(line_total) AS items_sum FROM public.invoice_items GROUP BY invoice_id),
bad AS (
  SELECT i.id, 'inv=' || i.id || ' subtotal=' || i.subtotal || ' items_sum=' || coalesce(s.items_sum::text, 'NULL') AS ex
  FROM public.invoices i LEFT JOIN s ON s.invoice_id = i.id
  WHERE s.items_sum IS DISTINCT FROM i.subtotal
)
SELECT 'invoices' AS table_name, 'subtotal' AS column_name, (SELECT count(*) FROM bad)::int AS rows_affected,
       coalesce((SELECT string_agg(ex, ' | ') FROM (SELECT ex FROM bad ORDER BY id LIMIT 5) t), 'لا يوجد') AS example_values;

-- @check invoice_line_total_formula
-- line_total لازم = quantity × unit_sale_price.
WITH bad AS (
  SELECT id, 'item=' || id || ' qty=' || quantity || ' price=' || unit_sale_price || ' line_total=' || line_total AS ex
  FROM public.invoice_items WHERE round(quantity * unit_sale_price, 2) <> line_total
)
SELECT 'invoice_items' AS table_name, 'line_total' AS column_name, (SELECT count(*) FROM bad)::int AS rows_affected,
       coalesce((SELECT string_agg(ex, ' | ') FROM (SELECT ex FROM bad ORDER BY id LIMIT 5) t), 'لا يوجد') AS example_values;

-- @check invoice_paid_vs_payments_sum
-- paid_amount في الفاتورة لازم = مجموع دفعاتها في جدول payments (الفاتورة من غير دفعات = 0).
WITH p AS (SELECT invoice_id, sum(amount) AS psum FROM public.payments GROUP BY invoice_id),
bad AS (
  SELECT i.id, 'inv=' || i.id || ' paid_amount=' || i.paid_amount || ' payments_sum=' || coalesce(p.psum, 0) AS ex
  FROM public.invoices i LEFT JOIN p ON p.invoice_id = i.id
  WHERE coalesce(p.psum, 0) <> i.paid_amount
)
SELECT 'invoices' AS table_name, 'paid_amount' AS column_name, (SELECT count(*) FROM bad)::int AS rows_affected,
       coalesce((SELECT string_agg(ex, ' | ') FROM (SELECT ex FROM bad ORDER BY id LIMIT 5) t), 'لا يوجد') AS example_values;

-- @check invoice_paid_greater_than_total
-- المدفوع أكبر من الإجمالي.
WITH bad AS (
  SELECT id, 'inv=' || id || ' paid=' || paid_amount || ' total=' || total AS ex FROM public.invoices WHERE paid_amount > total
)
SELECT 'invoices' AS table_name, 'paid_amount' AS column_name, (SELECT count(*) FROM bad)::int AS rows_affected,
       coalesce((SELECT string_agg(ex, ' | ') FROM (SELECT ex FROM bad ORDER BY id LIMIT 5) t), 'لا يوجد') AS example_values;

-- @check invoice_remaining_formula
-- remaining_amount لازم = total - paid_amount.
WITH bad AS (
  SELECT id, 'inv=' || id || ' total=' || total || ' paid=' || paid_amount || ' remaining=' || remaining_amount AS ex
  FROM public.invoices WHERE round(total - paid_amount, 2) <> remaining_amount
)
SELECT 'invoices' AS table_name, 'remaining_amount' AS column_name, (SELECT count(*) FROM bad)::int AS rows_affected,
       coalesce((SELECT string_agg(ex, ' | ') FROM (SELECT ex FROM bad ORDER BY id LIMIT 5) t), 'لا يوجد') AS example_values;

-- @check payment_status_vs_amounts
-- payment_status لازم يطابق المبالغ: PAID => مفيش متبقي، UNPAID => مدفوع 0، PARTIAL => مدفوع جزء. (الفاتورة اللي إجماليها 0 مستثناة.)
WITH bad AS (
  SELECT id, 'inv=' || id || ' status=' || payment_status || ' total=' || total || ' paid=' || paid_amount AS ex
  FROM public.invoices
  WHERE total > 0 AND (
        (payment_status = 'PAID'    AND paid_amount < total)
     OR (payment_status = 'UNPAID'  AND paid_amount > 0)
     OR (payment_status = 'PARTIAL' AND (paid_amount <= 0 OR paid_amount >= total)))
)
SELECT 'invoices' AS table_name, 'payment_status' AS column_name, (SELECT count(*) FROM bad)::int AS rows_affected,
       coalesce((SELECT string_agg(ex, ' | ') FROM (SELECT ex FROM bad ORDER BY id LIMIT 5) t), 'لا يوجد') AS example_values;

-- @check cancelled_invoices_with_payments
-- فواتير ملغاة لكن عليها فلوس مدفوعة، وجدول refunds فاضي: مفيش سجل رسمي إن الفلوس اترجعت.
WITH bad AS (
  SELECT id, 'inv=' || id || ' ' || number || ' status=' || status || ' total=' || total || ' paid=' || paid_amount AS ex
  FROM public.invoices WHERE status = 'CANCELLED' AND paid_amount > 0
)
SELECT 'invoices' AS table_name, 'status/paid_amount' AS column_name, (SELECT count(*) FROM bad)::int AS rows_affected,
       coalesce((SELECT string_agg(ex, ' | ') FROM (SELECT ex FROM bad ORDER BY id LIMIT 5) t), 'لا يوجد')
       || ' | إجمالي المدفوع على الملغي: ' || coalesce((SELECT sum(paid_amount) FROM public.invoices WHERE status = 'CANCELLED'), 0)
       || ' | عدد صفوف refunds: ' || (SELECT count(*) FROM public.refunds) AS example_values;

-- @check invoice_status_vs_payment_status
-- الحالة (status) فاضلة NEW حتى لو الفاتورة اتدفعت بالكامل: عمود الحالة مش بيتحدّث، والحالة الحقيقية في payment_status.
SELECT 'invoices' AS table_name, 'status vs payment_status' AS column_name,
       count(*) FILTER (WHERE status = 'NEW' AND payment_status = 'PAID')::int AS rows_affected,
       (SELECT string_agg(status || '/' || payment_status || '=' || c, ' | ' ORDER BY c DESC)
        FROM (SELECT status::text AS status, payment_status::text AS payment_status, count(*) AS c FROM public.invoices GROUP BY 1, 2) g) AS example_values
FROM public.invoices;

-- @check constant_or_unused_invoice_columns
-- أعمدة في الفواتير قيمتها ثابتة أو فاضية في كل الصفوف (مفيش معلومة فيها): party_type, shipping_status, discount_type...
SELECT 'invoices' AS table_name, c AS column_name, (SELECT count(*) FROM public.invoices)::int AS rows_affected, 'قيمة وحيدة: ' || v AS example_values
FROM (
  SELECT 'party_type' AS c, coalesce(min(party_type), 'NULL') AS v, count(DISTINCT party_type) AS d, count(party_type) AS nn FROM public.invoices
  UNION ALL SELECT 'shipping_status', coalesce(min(shipping_status::text), 'NULL'), count(DISTINCT shipping_status), count(shipping_status) FROM public.invoices
  UNION ALL SELECT 'discount_type', min(discount_type), count(DISTINCT discount_type), count(discount_type) FROM public.invoices
  UNION ALL SELECT 'shipping_required', min(shipping_required::text), count(DISTINCT shipping_required), count(shipping_required) FROM public.invoices
  UNION ALL SELECT 'is_supplier_importer', min(is_supplier_importer::text), count(DISTINCT is_supplier_importer), count(is_supplier_importer) FROM public.invoices
) x WHERE d <= 1;

-- @check items_cost_greater_than_price
-- بنود فاتورة تكلفتها أكبر من سعر البيع (خسارة؟ ولا تكلفة غلط؟). التكلفة صفر مش داخلة هنا.
WITH bad AS (
  SELECT id, 'item=' || id || ' inv=' || invoice_id || ' "' || left(product_name, 20) || '" price=' || unit_sale_price || ' cost=' || unit_cost_price AS ex
  FROM public.invoice_items WHERE unit_cost_price > unit_sale_price AND unit_sale_price > 0
)
SELECT 'invoice_items' AS table_name, 'unit_cost_price' AS column_name, (SELECT count(*) FROM bad)::int AS rows_affected,
       coalesce((SELECT string_agg(ex, ' | ') FROM (SELECT ex FROM bad ORDER BY id LIMIT 4) t), 'لا يوجد') AS example_values;

-- @check products_cost_greater_than_price
-- منتجات تكلفتها أكبر من سعر بيعها (بعد استبعاد الصفر والسالب والقيم الحارسة اللي في 05).
WITH bad AS (
  SELECT id, 'product=' || id || ' "' || left(name, 25) || '" sale=' || sale_price || ' cost=' || cost_price AS ex
  FROM public.products WHERE cost_price > sale_price AND sale_price > 0 AND sale_price < 999999
)
SELECT 'products' AS table_name, 'cost_price' AS column_name, (SELECT count(*) FROM bad)::int AS rows_affected,
       coalesce((SELECT string_agg(ex, ' | ') FROM (SELECT ex FROM bad ORDER BY id LIMIT 4) t), 'لا يوجد') AS example_values;

-- @check future_or_illogical_dates
-- تواريخ مستقبلية، أو قبل بداية النشاط (2026-10-01)، أو updated_at قبل created_at، أو دفعة قبل فاتورتها، أو due_date قبل الإنشاء.
SELECT 'invoices' AS table_name, 'created_at' AS column_name, count(*)::int AS rows_affected,
       'مستقبلي أو قبل 2026-10-01 | min=' || min(created_at)::date || ' max=' || max(created_at)::date AS example_values
FROM public.invoices WHERE created_at > now() OR created_at < '2026-10-01'
UNION ALL
SELECT 'payments', 'paid_at', count(*)::int, 'مستقبلي أو قبل 2026-10-01 | min=' || min(paid_at)::date || ' max=' || max(paid_at)::date
FROM public.payments WHERE paid_at > now() OR paid_at < '2026-10-01'
UNION ALL
SELECT 'expenses', 'created_at', count(*)::int, 'مستقبلي أو قبل 2026-10-01 | min=' || min(created_at)::date || ' max=' || max(created_at)::date
FROM public.expenses WHERE created_at > now() OR created_at < '2026-10-01'
UNION ALL
SELECT 'treasury_additions', 'created_at', count(*)::int, 'مستقبلي أو قبل 2026-10-01 | min=' || min(created_at)::date || ' max=' || max(created_at)::date
FROM public.treasury_additions WHERE created_at > now() OR created_at < '2026-10-01'
UNION ALL
SELECT 'payments', 'paid_at vs invoices.created_at', count(*)::int, 'دفعة قبل إنشاء فاتورتها'
FROM public.payments p JOIN public.invoices i ON i.id = p.invoice_id WHERE p.paid_at < i.created_at
UNION ALL
SELECT 'invoices', 'due_date', count(*)::int, 'due_date قبل تاريخ الإنشاء'
FROM public.invoices WHERE due_date IS NOT NULL AND due_date < created_at::date
UNION ALL
SELECT 'invoices', 'updated_at', count(*)::int, 'updated_at قبل created_at'
FROM public.invoices WHERE updated_at < created_at
UNION ALL
SELECT 'products', 'updated_at', count(*)::int, 'updated_at قبل created_at'
FROM public.products WHERE updated_at < created_at
UNION ALL
SELECT 'customers', 'updated_at', count(*)::int,
       'updated_at قبل created_at | مثال: ' || coalesce((SELECT string_agg('id=' || id || ' created=' || created_at || ' updated=' || updated_at, ' ; ')
                                                   FROM (SELECT * FROM public.customers WHERE updated_at < created_at ORDER BY id LIMIT 2) z), '-')
FROM public.customers WHERE updated_at < created_at;

-- @check refunds_recorded_as_expenses
-- مرتجعات متسجلة كمصروفات (الجدول refunds فاضي)، فهتتحسب كمصروف مش كمرتجع مبيعات.
WITH bad AS (
  SELECT id, 'expense=' || id || ' ' || amount || ' "' || reason || '"' AS ex
  FROM public.expenses WHERE reason ~ 'مرتجع|استرجاع|ارجاع|إرجاع'
)
SELECT 'expenses' AS table_name, 'reason' AS column_name, (SELECT count(*) FROM bad)::int AS rows_affected,
       (SELECT string_agg(ex, ' | ') FROM (SELECT ex FROM bad ORDER BY id LIMIT 4) t)
       || ' | المجموع: ' || coalesce((SELECT sum(amount) FROM public.expenses WHERE reason ~ 'مرتجع|استرجاع|ارجاع|إرجاع'), 0) AS example_values;

-- @check treasury_additions_look_like_collections
-- تزويدات الخزنة اللي سببها "باقي أوردر/تحصيل فاتورة/سداد": ممكن تكون تحصيل فواتير متسجل مرتين (مرة في payments ومرة هنا).
-- المجموع بيشمل القيم الحارسة (1,000,000) اللي في 05.
WITH bad AS (
  SELECT id, 'treasury=' || id || ' ' || amount || ' "' || reason || '"' AS ex
  FROM public.treasury_additions WHERE reason ~ 'باقي|تحصيل|تحصل|سداد'
)
SELECT 'treasury_additions' AS table_name, 'reason' AS column_name, (SELECT count(*) FROM bad)::int AS rows_affected,
       (SELECT string_agg(ex, ' | ') FROM (SELECT ex FROM bad ORDER BY id LIMIT 3) t)
       || ' | المجموع: ' || coalesce((SELECT sum(amount) FROM public.treasury_additions WHERE reason ~ 'باقي|تحصيل|تحصل|سداد'), 0)
       || ' | المجموع من غير القيم >= 999999: ' || coalesce((SELECT sum(amount) FROM public.treasury_additions WHERE reason ~ 'باقي|تحصيل|تحصل|سداد' AND amount < 999999), 0) AS example_values;

-- @check invoices_linked_to_test_or_blank_customers
-- فواتير مربوطة بعميل اسمه فاضي أو "عميل تجريبي".
WITH bad AS (
  SELECT i.id, 'inv=' || i.id || ' customer=' || c.id || ' "' || trim(c.name) || '" total=' || i.total AS ex
  FROM public.invoices i JOIN public.customers c ON c.id = i.customer_id
  WHERE trim(c.name) = '' OR c.name ~ 'تجريبي'
)
SELECT 'invoices' AS table_name, 'customer_id' AS column_name, (SELECT count(*) FROM bad)::int AS rows_affected,
       (SELECT string_agg(ex, ' | ') FROM (SELECT ex FROM bad ORDER BY id LIMIT 4) t)
       || ' | إجمالي: ' || coalesce((SELECT sum(i.total) FROM public.invoices i JOIN public.customers c ON c.id = i.customer_id WHERE trim(c.name) = '' OR c.name ~ 'تجريبي'), 0) AS example_values;

-- @check pending_price_reviews
-- بنود سعرها "pending" في مراجعة الأسعار ولسه محدش راجعها.
SELECT 'invoice_items' AS table_name, 'price_review_status' AS column_name, count(*)::int AS rows_affected,
       'pending=' || count(*) || ' من أصل ' || (SELECT count(*) FROM public.invoice_items) || ' | وفي manual_product_suggestions: pending='
       || (SELECT count(*) FROM public.manual_product_suggestions WHERE status = 'pending') AS example_values
FROM public.invoice_items WHERE price_review_status = 'pending';

-- @check treasury_opening_balance_zero
-- "رصيد أول المدة" في الخزنة = صفر (مفيش رصيد افتتاحي حقيقي؟).
WITH bad AS (
  SELECT id, 'treasury=' || id || ' amount=' || amount || ' "' || reason || '"' AS ex
  FROM public.treasury_additions WHERE reason ~ 'رصيد' AND amount = 0
)
SELECT 'treasury_additions' AS table_name, 'amount' AS column_name, (SELECT count(*) FROM bad)::int AS rows_affected,
       coalesce((SELECT string_agg(ex, ' | ') FROM bad), 'لا يوجد') AS example_values;

-- @check cancelled_invoice_payments_repeated_on_replacement
-- دفعة على فاتورة ملغاة، ولنفس العميل فاتورة تانية (غير ملغاة) بنفس الإجمالي عليها دفعة بنفس المبلغ بعدها بأيام قليلة.
-- معناها: الفاتورة اتلغت واتعملت من جديد والدفعة اتسجّلت تاني، فالفلوس بتتعدّ مرتين في مجموع payments.
WITH bad AS (
  SELECT c.id AS cancelled_pay, c.invoice_id AS cancelled_inv, o.id AS other_pay, o.invoice_id AS other_inv, c.amount
  FROM public.payments c
  JOIN public.invoices ci ON ci.id = c.invoice_id AND ci.status = 'CANCELLED'
  JOIN public.invoices oi ON oi.customer_id = ci.customer_id AND oi.id <> ci.id AND oi.status <> 'CANCELLED' AND oi.total = ci.total
  JOIN public.payments o  ON o.invoice_id = oi.id AND o.amount = c.amount
                         AND o.paid_at >= c.paid_at AND o.paid_at < c.paid_at + interval '3 days'
)
SELECT 'payments' AS table_name, 'invoice_id/amount' AS column_name, (SELECT count(*) FROM bad)::int AS rows_affected,
       coalesce((SELECT string_agg('pay ' || cancelled_pay || ' (inv ' || cancelled_inv || ') = pay ' || other_pay || ' (inv ' || other_inv || ') amount=' || amount, ' | ' ORDER BY cancelled_pay) FROM bad), 'لا يوجد')
       || ' | مجموع المبالغ المحتمل تكرارها: ' || coalesce((SELECT sum(amount) FROM bad), 0) AS example_values;

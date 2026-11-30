-- ============================================================
-- 05_outliers.sql
-- بيفحص إيه: القيم الشاذة في الأسعار والتكاليف والكميات والمبالغ:
--   سالب، صفر، قيم "حارسة" (sentinel) زي 999999.99 و 1000000، وقيم بعيدة بطريقة IQR (Q3 + 1.5 × IQR).
-- ليه: القيم دي بتبوّظ المتوسطات والإجماليات، ولازم نفرّق بين الخطأ الحقيقي (999999.99) والقيمة الكبيرة المقبولة (طلبية 400 قطعة).
-- كل فحص بيرجّع: table_name, column_name, rows_affected, example_values
-- ============================================================

-- @check negative_values
-- قيم سالبة في أي عمود مبلغ/سعر/كمية (مفروض مفيش سالب إلا لو مرتجع).
WITH v AS (
  SELECT 'products' AS t, 'sale_price' AS c, id, sale_price::numeric AS val FROM public.products
  UNION ALL SELECT 'products' AS t, 'cost_price' AS c, id, cost_price::numeric AS val FROM public.products
  UNION ALL SELECT 'invoice_items' AS t, 'quantity' AS c, id, quantity::numeric AS val FROM public.invoice_items
  UNION ALL SELECT 'invoice_items' AS t, 'unit_sale_price' AS c, id, unit_sale_price::numeric AS val FROM public.invoice_items
  UNION ALL SELECT 'invoice_items' AS t, 'unit_cost_price' AS c, id, unit_cost_price::numeric AS val FROM public.invoice_items
  UNION ALL SELECT 'invoice_items' AS t, 'line_total' AS c, id, line_total::numeric AS val FROM public.invoice_items
  UNION ALL SELECT 'invoices' AS t, 'subtotal' AS c, id, subtotal::numeric AS val FROM public.invoices
  UNION ALL SELECT 'invoices' AS t, 'total' AS c, id, total::numeric AS val FROM public.invoices
  UNION ALL SELECT 'invoices' AS t, 'paid_amount' AS c, id, paid_amount::numeric AS val FROM public.invoices
  UNION ALL SELECT 'payments' AS t, 'amount' AS c, id, amount::numeric AS val FROM public.payments
  UNION ALL SELECT 'expenses' AS t, 'amount' AS c, id, amount::numeric AS val FROM public.expenses
  UNION ALL SELECT 'treasury_additions' AS t, 'amount' AS c, id, amount::numeric AS val FROM public.treasury_additions
),
bad AS (
  SELECT t, c, id, val,
         row_number() OVER (PARTITION BY t, c ORDER BY id) AS rn,
         count(*)     OVER (PARTITION BY t, c)             AS cnt
  FROM v WHERE val < 0
)
SELECT t AS table_name, c AS column_name, max(cnt)::int AS rows_affected,
       string_agg(CASE WHEN rn <= 5 THEN 'id=' || id || ':' || val END, ' | ' ORDER BY rn) AS example_values
FROM bad GROUP BY t, c ORDER BY t, c;

-- @check zero_values
-- قيم صفر في إجمالي الفاتورة، كمية البند، الدفعات، المصاريف، الخزنة (أسعار/تكاليف البنود والمنتجات اتفحصت في 02).
WITH v AS (
  SELECT 'products' AS t, 'sale_price' AS c, id, sale_price::numeric AS val FROM public.products
  UNION ALL SELECT 'products' AS t, 'cost_price' AS c, id, cost_price::numeric AS val FROM public.products
  UNION ALL SELECT 'invoice_items' AS t, 'quantity' AS c, id, quantity::numeric AS val FROM public.invoice_items
  UNION ALL SELECT 'invoice_items' AS t, 'unit_sale_price' AS c, id, unit_sale_price::numeric AS val FROM public.invoice_items
  UNION ALL SELECT 'invoice_items' AS t, 'unit_cost_price' AS c, id, unit_cost_price::numeric AS val FROM public.invoice_items
  UNION ALL SELECT 'invoice_items' AS t, 'line_total' AS c, id, line_total::numeric AS val FROM public.invoice_items
  UNION ALL SELECT 'invoices' AS t, 'subtotal' AS c, id, subtotal::numeric AS val FROM public.invoices
  UNION ALL SELECT 'invoices' AS t, 'total' AS c, id, total::numeric AS val FROM public.invoices
  UNION ALL SELECT 'invoices' AS t, 'paid_amount' AS c, id, paid_amount::numeric AS val FROM public.invoices
  UNION ALL SELECT 'payments' AS t, 'amount' AS c, id, amount::numeric AS val FROM public.payments
  UNION ALL SELECT 'expenses' AS t, 'amount' AS c, id, amount::numeric AS val FROM public.expenses
  UNION ALL SELECT 'treasury_additions' AS t, 'amount' AS c, id, amount::numeric AS val FROM public.treasury_additions
),
bad AS (
  SELECT t, c, id, val,
         row_number() OVER (PARTITION BY t, c ORDER BY id) AS rn,
         count(*)     OVER (PARTITION BY t, c)             AS cnt
  FROM v WHERE val = 0 AND ((t = 'invoices' AND c = 'total') OR (t = 'invoice_items' AND c = 'quantity') OR t IN ('payments','expenses','treasury_additions'))
)
SELECT t AS table_name, c AS column_name, max(cnt)::int AS rows_affected,
       string_agg(CASE WHEN rn <= 5 THEN 'id=' || id || ':' || val END, ' | ' ORDER BY rn) AS example_values
FROM bad GROUP BY t, c ORDER BY t, c;

-- @check sentinel_values
-- قيم حارسة واضح إنها مش حقيقية: 999999.99 أو 1,000,000 أو أكبر (مرشّحة تكون placeholders مزروعة).
WITH v AS (
  SELECT 'products' AS t, 'sale_price' AS c, id, sale_price::numeric AS val FROM public.products
  UNION ALL SELECT 'products' AS t, 'cost_price' AS c, id, cost_price::numeric AS val FROM public.products
  UNION ALL SELECT 'invoice_items' AS t, 'quantity' AS c, id, quantity::numeric AS val FROM public.invoice_items
  UNION ALL SELECT 'invoice_items' AS t, 'unit_sale_price' AS c, id, unit_sale_price::numeric AS val FROM public.invoice_items
  UNION ALL SELECT 'invoice_items' AS t, 'unit_cost_price' AS c, id, unit_cost_price::numeric AS val FROM public.invoice_items
  UNION ALL SELECT 'invoice_items' AS t, 'line_total' AS c, id, line_total::numeric AS val FROM public.invoice_items
  UNION ALL SELECT 'invoices' AS t, 'subtotal' AS c, id, subtotal::numeric AS val FROM public.invoices
  UNION ALL SELECT 'invoices' AS t, 'total' AS c, id, total::numeric AS val FROM public.invoices
  UNION ALL SELECT 'invoices' AS t, 'paid_amount' AS c, id, paid_amount::numeric AS val FROM public.invoices
  UNION ALL SELECT 'payments' AS t, 'amount' AS c, id, amount::numeric AS val FROM public.payments
  UNION ALL SELECT 'expenses' AS t, 'amount' AS c, id, amount::numeric AS val FROM public.expenses
  UNION ALL SELECT 'treasury_additions' AS t, 'amount' AS c, id, amount::numeric AS val FROM public.treasury_additions
),
bad AS (
  SELECT t, c, id, val,
         row_number() OVER (PARTITION BY t, c ORDER BY id) AS rn,
         count(*)     OVER (PARTITION BY t, c)             AS cnt
  FROM v WHERE val >= 999999
)
SELECT t AS table_name, c AS column_name, max(cnt)::int AS rows_affected,
       string_agg(CASE WHEN rn <= 5 THEN 'id=' || id || ':' || val END, ' | ' ORDER BY rn) AS example_values
FROM bad GROUP BY t, c ORDER BY t, c;

-- @check iqr_outliers
-- قيم بعيدة بطريقة IQR: أكبر من Q3 + 1.5×IQR (أو أقل من Q1 - 1.5×IQR). الحساب بعد استبعاد الصفر والسالب والقيم الحارسة.
-- مهم: ده "مرشّح للمراجعة" مش "خطأ". طلبيات الجملة (كميات 100-400) هتظهر هنا وهي سليمة.
WITH v AS (
  SELECT 'products' AS t, 'sale_price' AS c, id, sale_price::numeric AS val FROM public.products WHERE sale_price > 0 AND sale_price < 999999
  UNION ALL
  SELECT 'products' AS t, 'cost_price' AS c, id, cost_price::numeric AS val FROM public.products WHERE cost_price > 0 AND cost_price < 999999
  UNION ALL
  SELECT 'invoice_items' AS t, 'quantity' AS c, id, quantity::numeric AS val FROM public.invoice_items WHERE quantity > 0 AND quantity < 999999
  UNION ALL
  SELECT 'invoice_items' AS t, 'unit_sale_price' AS c, id, unit_sale_price::numeric AS val FROM public.invoice_items WHERE unit_sale_price > 0 AND unit_sale_price < 999999
  UNION ALL
  SELECT 'invoice_items' AS t, 'unit_cost_price' AS c, id, unit_cost_price::numeric AS val FROM public.invoice_items WHERE unit_cost_price > 0 AND unit_cost_price < 999999
  UNION ALL
  SELECT 'invoice_items' AS t, 'line_total' AS c, id, line_total::numeric AS val FROM public.invoice_items WHERE line_total > 0 AND line_total < 999999
  UNION ALL
  SELECT 'invoices' AS t, 'total' AS c, id, total::numeric AS val FROM public.invoices WHERE total > 0 AND total < 999999
  UNION ALL
  SELECT 'payments' AS t, 'amount' AS c, id, amount::numeric AS val FROM public.payments WHERE amount > 0 AND amount < 999999
  UNION ALL
  SELECT 'expenses' AS t, 'amount' AS c, id, amount::numeric AS val FROM public.expenses WHERE amount > 0 AND amount < 999999
  UNION ALL
  SELECT 'treasury_additions' AS t, 'amount' AS c, id, amount::numeric AS val FROM public.treasury_additions WHERE amount > 0 AND amount < 999999
),
q AS (
  SELECT t, c,
         percentile_cont(0.25) WITHIN GROUP (ORDER BY val) AS q1,
         percentile_cont(0.75) WITHIN GROUP (ORDER BY val) AS q3
  FROM v GROUP BY t, c
),
bad AS (
  SELECT v.t, v.c, v.id, v.val, q.q1, q.q3,
         row_number() OVER (PARTITION BY v.t, v.c ORDER BY v.val DESC) AS rn,
         count(*)     OVER (PARTITION BY v.t, v.c)                      AS cnt
  FROM v JOIN q ON q.t = v.t AND q.c = v.c
  WHERE v.val > q.q3 + 1.5 * (q.q3 - q.q1) OR v.val < q.q1 - 1.5 * (q.q3 - q.q1)
)
SELECT t AS table_name, c AS column_name, max(cnt)::int AS rows_affected,
       'Q1=' || round(max(q1)::numeric, 2) || ' Q3=' || round(max(q3)::numeric, 2) || ' fence=' || round((max(q3) + 1.5 * (max(q3) - max(q1)))::numeric, 2)
       || ' | أعلى القيم: ' || string_agg(CASE WHEN rn <= 4 THEN 'id=' || id || ':' || val END, ', ' ORDER BY rn) AS example_values
FROM bad GROUP BY t, c ORDER BY t, c;

-- @check fractional_quantities
-- كميات فيها كسور. بعضها مقبول (حمص بالكيلو 3.5)، وبعضها غريب (1.001).
WITH bad AS (
  SELECT id, 'item=' || id || ' inv=' || invoice_id || ' qty=' || quantity || ' price=' || unit_sale_price || ' line_total=' || line_total AS ex
  FROM public.invoice_items WHERE quantity <> trunc(quantity)
)
SELECT 'invoice_items' AS table_name, 'quantity' AS column_name,
       (SELECT count(*) FROM bad)::int AS rows_affected,
       (SELECT string_agg(ex, ' | ') FROM (SELECT ex FROM bad ORDER BY id LIMIT 5) t) AS example_values;

-- @check product_catalog_price_vs_sold_price
-- منتجات في الكتالوج سعرها بعيد جدًا عن سعر بيعها الفعلي في الفواتير (أكتر من 10 أضعاف أو أقل من عُشر).
-- ليه: الكتالوج التدريبي اتعدّل، فالسعر الفعلي في الفاتورة هو الحقيقة التاريخية.
WITH bad AS (
  SELECT p.id, 'product=' || p.id || ' "' || left(p.name, 30) || '" catalog=' || p.sale_price || ' sold=' || ii.unit_sale_price || ' (item ' || ii.id || ')' AS ex
  FROM public.invoice_items ii JOIN public.products p ON p.id = ii.product_id
  WHERE p.sale_price > 0 AND p.sale_price < 999999
    AND ii.unit_sale_price > 0
    AND (ii.unit_sale_price > p.sale_price * 10 OR ii.unit_sale_price < p.sale_price / 10)
)
SELECT 'products' AS table_name, 'sale_price' AS column_name,
       (SELECT count(*) FROM bad)::int AS rows_affected,
       (SELECT string_agg(ex, ' | ') FROM (SELECT ex FROM bad ORDER BY id LIMIT 5) t) AS example_values;

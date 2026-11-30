-- ============================================================
-- 04_fix_products.sql
-- بيصلّح إيه: أسعار وتكاليف المنتجات الوهمية (-10 و999999.99)، وأسعار الكتالوج البعيدة جدًا عن أسعار البيع الفعلية.
-- ليه: القيم الوهمية بتضخّم أو بتقلّل المتوسطات والإجماليات. وسعر الفاتورة هو الحقيقة التاريخية مش الكتالوج (قرار 4).
-- وإزاي: القيم الوهمية -> NULL في clean.products + price_is_placeholder + نسخة الأصل (sale_price_original / cost_price_original). وprice_diverges_from_sales للمنتجات اللي كتالوجها بعيد. الفواتير ما اتلمسّتش.
-- الخطوات الأربعة: (1) عدّ الصفوف قبل  (2) طبّق  (3) سجّل في audit.repair_log  (4) تحقق بعد
-- ============================================================
BEGIN;

CREATE TEMP TABLE _fix (
    issue_id text, table_name text, column_name text, action text,
    rows_affected integer, sample_ids integer[], reason text,
    before_example text, after_example text
) ON COMMIT DROP;

-- ===== الخطوة 1: عدّ الصفوف المتأثرة (قبل التصليح) =====
-- ISS-054: products.sale_price  [NULLIFY]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-054', 'products', 'sale_price', 'NULLIFY',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.products t WHERE t.sale_price = -10 ORDER BY id LIMIT 2) smp),
       'سعر البيع -10 قيمة وهمية: اتحوّل NULL في clean.products. الأصل في sale_price_original'
FROM clean.products t WHERE t.sale_price = -10;

-- ISS-053: products.cost_price  [NULLIFY]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-053', 'products', 'cost_price', 'NULLIFY',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.products t WHERE t.cost_price = -10 ORDER BY id LIMIT 2) smp),
       'التكلفة -10 قيمة وهمية: اتحوّلت NULL. الأصل في cost_price_original'
FROM clean.products t WHERE t.cost_price = -10;

-- ISS-059: products.sale_price  [NULLIFY]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-059', 'products', 'sale_price', 'NULLIFY',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.products t WHERE t.sale_price = 999999.99 ORDER BY id LIMIT 2) smp),
       'سعر البيع 999999.99 قيمة وهمية: اتحوّل NULL. الأصل في sale_price_original'
FROM clean.products t WHERE t.sale_price = 999999.99;

-- ISS-058: products.cost_price  [NULLIFY]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-058', 'products', 'cost_price', 'NULLIFY',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.products t WHERE t.cost_price = 999999.99 ORDER BY id LIMIT 2) smp),
       'التكلفة 999999.99 قيمة وهمية: اتحوّلت NULL. الأصل في cost_price_original'
FROM clean.products t WHERE t.cost_price = 999999.99;

-- ISS-072: products.price_diverges_from_sales  [FLAG]
INSERT INTO _fix (issue_id, table_name, column_name, action, rows_affected, sample_ids, reason)
SELECT 'ISS-072', 'products', 'price_diverges_from_sales', 'FLAG',
       count(*), (SELECT array_agg(id) FROM (SELECT id FROM clean.products t WHERE t.sale_price > 0 AND t.sale_price < 999999 AND EXISTS (SELECT 1 FROM clean.invoice_items ii WHERE ii.product_id = t.id AND ii.unit_sale_price > 0 AND (ii.unit_sale_price > t.sale_price * 10 OR ii.unit_sale_price < t.sale_price / 10)) ORDER BY id LIMIT 2) smp),
       'سعر الكتالوج بعيد أكتر من 10 أضعاف عن سعر البيع الفعلي في الفواتير: اتعلّم. سعر الفاتورة هو الحقيقة والفواتير ما اتعدّلتش (قرار 4)'
FROM clean.products t WHERE t.sale_price > 0 AND t.sale_price < 999999 AND EXISTS (SELECT 1 FROM clean.invoice_items ii WHERE ii.product_id = t.id AND ii.unit_sale_price > 0 AND (ii.unit_sale_price > t.sale_price * 10 OR ii.unit_sale_price < t.sale_price / 10));

-- ===== الخطوة 2: طبّق الإصلاح =====
-- الأعمدة الجديدة: نسخة الأسعار الأصلية + علامتين
ALTER TABLE clean.products
    ADD COLUMN sale_price_original numeric,
    ADD COLUMN cost_price_original numeric,
    ADD COLUMN price_is_placeholder boolean,
    ADD COLUMN price_diverges_from_sales boolean;

-- clean.products.sale_price / cost_price بقوا NOT NULL في الأصل؛ هنسمح بـ NULL هنا بس (في clean)
ALTER TABLE clean.products ALTER COLUMN sale_price DROP NOT NULL, ALTER COLUMN cost_price DROP NOT NULL;

UPDATE clean.products SET sale_price_original = sale_price, cost_price_original = cost_price;

-- أولاً: العلامة (لازم قبل ما نحوّل لـ NULL)
UPDATE clean.products
SET price_is_placeholder = (sale_price IN (-10, 999999.99) OR cost_price IN (-10, 999999.99));

-- علامة تباعد السعر عن الفواتير (من الأسعار الأصلية)
UPDATE clean.products t
SET price_diverges_from_sales = (t.sale_price > 0 AND t.sale_price < 999999 AND EXISTS (SELECT 1 FROM clean.invoice_items ii WHERE ii.product_id = t.id AND ii.unit_sale_price > 0 AND (ii.unit_sale_price > t.sale_price * 10 OR ii.unit_sale_price < t.sale_price / 10)));

-- NULLIFY: القيم الوهمية -10 و 999999.99 -> NULL
UPDATE clean.products
SET sale_price = CASE WHEN sale_price IN (-10, 999999.99) THEN NULL ELSE sale_price END,
    cost_price = CASE WHEN cost_price IN (-10, 999999.99) THEN NULL ELSE cost_price END;

-- ===== الخطوة 3: سجّل في audit.repair_log (مثال قبل/بعد من أول صفين متأثرين) =====
UPDATE _fix f SET
    before_example = (SELECT string_agg('sale=' || t.sale_price_original, ' | ' ORDER BY t.id) FROM clean.products t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('sale=' || coalesce(t.sale_price::text, 'NULL'), ' | ' ORDER BY t.id) FROM clean.products t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-054' AND f.column_name = 'sale_price';
UPDATE _fix f SET
    before_example = (SELECT string_agg('cost=' || t.cost_price_original, ' | ' ORDER BY t.id) FROM clean.products t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('cost=' || coalesce(t.cost_price::text, 'NULL'), ' | ' ORDER BY t.id) FROM clean.products t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-053' AND f.column_name = 'cost_price';
UPDATE _fix f SET
    before_example = (SELECT string_agg('sale=' || t.sale_price_original, ' | ' ORDER BY t.id) FROM clean.products t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('sale=' || coalesce(t.sale_price::text, 'NULL'), ' | ' ORDER BY t.id) FROM clean.products t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-059' AND f.column_name = 'sale_price';
UPDATE _fix f SET
    before_example = (SELECT string_agg('cost=' || t.cost_price_original, ' | ' ORDER BY t.id) FROM clean.products t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('cost=' || coalesce(t.cost_price::text, 'NULL'), ' | ' ORDER BY t.id) FROM clean.products t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-058' AND f.column_name = 'cost_price';
UPDATE _fix f SET
    before_example = (SELECT string_agg('catalog=' || t.sale_price_original, ' | ' ORDER BY t.id) FROM clean.products t WHERE t.id = ANY (f.sample_ids)),
    after_example  = (SELECT string_agg('price_diverges_from_sales=' || t.price_diverges_from_sales::text, ' | ' ORDER BY t.id) FROM clean.products t WHERE t.id = ANY (f.sample_ids))
WHERE f.issue_id = 'ISS-072' AND f.column_name = 'price_diverges_from_sales';

INSERT INTO audit.repair_log (issue_id, table_name, column_name, action, rows_affected, before_example, after_example, reason, script_name)
SELECT issue_id, table_name, column_name, action, rows_affected, before_example, after_example, reason, '04_fix_products.sql'
FROM _fix ORDER BY issue_id, column_name;

-- ===== الخطوة 4: تحقق إن التصليح نجح (لو فشل بيوقّف الملف ويرجّع كل حاجة) =====
DO $$
BEGIN
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.products WHERE sale_price IN (-10, 999999.99) OR cost_price IN (-10, 999999.99))) THEN
        RAISE EXCEPTION 'فشل التحقق: مفيش -10 ولا 999999.99 في clean.products';
    END IF;
    IF NOT ((SELECT count(*) FROM clean.products WHERE price_is_placeholder) = (SELECT count(*) FROM public.products WHERE sale_price IN (-10, 999999.99) OR cost_price IN (-10, 999999.99))) THEN
        RAISE EXCEPTION 'فشل التحقق: price_is_placeholder = كل صف كان فيه قيمة وهمية';
    END IF;
    IF NOT ((SELECT count(*) FROM clean.products c JOIN public.products p USING (id) WHERE c.sale_price_original IS DISTINCT FROM p.sale_price OR c.cost_price_original IS DISTINCT FROM p.cost_price) = 0) THEN
        RAISE EXCEPTION 'فشل التحقق: الأسعار الأصلية محفوظة بالظبط';
    END IF;
    IF NOT (NOT EXISTS (SELECT 1 FROM clean.invoice_items ii JOIN clean.products p ON p.id = ii.product_id WHERE p.sale_price_original > 0 AND p.sale_price_original < 999999 AND ii.unit_sale_price > 0 AND (ii.unit_sale_price > p.sale_price_original * 10 OR ii.unit_sale_price < p.sale_price_original / 10) AND NOT p.price_diverges_from_sales)) THEN
        RAISE EXCEPTION 'فشل التحقق: كل بند فاتورة فرقه كبير عن الكتالوج بقى منتجه معلّم';
    END IF;
    IF NOT ((SELECT count(*) FROM clean.products c JOIN public.products p USING (id) WHERE c.sale_price IS DISTINCT FROM p.sale_price AND p.sale_price NOT IN (-10, 999999.99)) = 0) THEN
        RAISE EXCEPTION 'فشل التحقق: الأسعار الباقية متغيّرتش (غير الـ NULLs)';
    END IF;
    IF NOT ((SELECT count(*) FROM clean.products) = (SELECT count(*) FROM public.products)) THEN
        RAISE EXCEPTION 'فشل التحقق: عدد الصفوف زي الأصل';
    END IF;
END $$;

COMMIT;

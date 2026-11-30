-- =====================================================================
-- mart_s5.forecast_feasibility | هل ينفع نتوقع السلسلة دي؟ (قرار موثّق بأرقام)
-- بيحسب إيه؟  لكل سلسلة مرشّحة (مبيعات، أوردرات، فئات، أعلى 5 منتجات): ينفع ولا لأ وليه،
--            والرقم اللي بُني عليه القرار (من clean مباشرة).
-- ليه؟       اللي ما ينفعش نتوقعه منفتعلوش. والقرار لازم يبقى مكتوب بالأرقام ومتتبع.
-- ملاحظة:    المنتج هنا = product_id (زي المرحلة 3: 457 منتج اتباعوا، منهم 373 مرة واحدة).
-- =====================================================================
CREATE TABLE mart_s5.forecast_feasibility AS
WITH lines AS (   -- بنود المنتجات المربوطة في الفواتير غير الملغاة
    SELECT ii.product_id, (i.created_at AT TIME ZONE 'Africa/Cairo')::date AS d, ii.line_total
    FROM clean.invoice_items ii JOIN clean.invoices_active i ON i.id = ii.invoice_id
    WHERE ii.product_id IS NOT NULL
),
per_product AS (
    SELECT product_id, count(*) AS lines_count, count(DISTINCT d) AS days_sold, sum(line_total) AS revenue
    FROM lines GROUP BY 1
),
top5 AS (SELECT * FROM per_product ORDER BY revenue DESC LIMIT 5),
tot AS (SELECT count(*) AS days_total, count(*) FILTER (WHERE NOT is_zero_day) AS days_sales FROM mart_s5.series_daily)
SELECT 'daily_sales'::text AS series_name, true AS is_feasible,
       (SELECT days_sales FROM tot)::numeric AS evidence_value,
       'أيام فيها مبيعات من ' || (SELECT days_total FROM tot) AS evidence_label_ar,
       'ينفع: صف لكل يوم، والأيام اللي مفيهاش مبيعات بتتحط صفر.' AS decision_ar
UNION ALL
SELECT 'daily_orders', true, (SELECT days_sales FROM tot)::numeric,
       'أيام فيها أوردرات من ' || (SELECT days_total FROM tot),
       'ينفع: نفس أيام المبيعات.'
UNION ALL
SELECT 'top_categories', false, (SELECT count(*) FROM clean.products WHERE category_id IS NOT NULL)::numeric,
       'منتجات ليها تصنيف من ' || (SELECT count(*) FROM clean.products),
       'مينفعش: مفيش تصنيفات في الداتا (category_id فاضي وجدول categories فاضي، ISS-007). متعملش فئات من تخمين الأسماء.'
UNION ALL
SELECT 'top_5_products', false, (SELECT max(days_sold) FROM top5)::numeric,
       'أكبر عدد أيام اتباع فيها أحد أعلى 5 منتجات بالإيراد، من ' || (SELECT days_total FROM tot) || ' يوم',
       'مينفعش: ' || (SELECT count(*) FROM per_product WHERE lines_count = 1) || ' منتج من ' || (SELECT count(*) FROM per_product)
       || ' اتباع مرة واحدة بس، وأعلى 5 منتجات بالإيراد اتباعوا في ' || (SELECT string_agg(days_sold::text, ' و' ORDER BY revenue DESC) FROM top5)
       || ' يوم بس. السلسلة اليومية لمنتج بتبقى أصفار تقريبًا (طلب متقطع)، وموديلاتنا البسيطة مش مناسبة.';

-- =====================================================================
-- mart_s4.segment_top_products | أعلى 5 منتجات لكل شريحة (بديل "تفضيلات الفئات")
-- بيحسب إيه؟  لكل (نطاق × شريحة): أعلى 5 بنود (product_name_normalized) بالإيراد.
-- ليه؟        التصنيفات (category) غير موجودة في الداتا (ISS-007)، فنعرض المنتجات مش الفئات.
-- ملاحظات:    line_revenue = مجموع line_total للبنود (قبل الخصم على الفاتورة).
--             الإملاء متعدد (ISS-035..042) فالتجميع بـ normalized، والاسم المعروض clean.
-- =====================================================================
CREATE TABLE mart_s4.segment_top_products AS
WITH scopes(customer_scope) AS (VALUES ('all'), ('excl_test')),
lines AS (
    SELECT s.customer_scope, r.segment, r.segment_ar, r.customer_id,
           it.product_name_normalized, it.product_name_clean, it.quantity, it.line_total
    FROM scopes s
    JOIN mart_s4.customer_rfm r ON (s.customer_scope = 'all' OR NOT r.is_test_or_blank)
    JOIN clean.invoices_active i ON i.customer_id = r.customer_id
    JOIN clean.invoice_items it ON it.invoice_id = i.id
),
agg AS (
    SELECT customer_scope, segment, segment_ar, product_name_normalized,
           min(product_name_clean)        AS product_name,
           sum(quantity)                  AS quantity_sold,
           sum(line_total)                AS line_revenue,
           count(DISTINCT customer_id)    AS customers
    FROM lines
    GROUP BY customer_scope, segment, segment_ar, product_name_normalized
),
ranked AS (
    SELECT *, row_number() OVER (PARTITION BY customer_scope, segment
                                 ORDER BY line_revenue DESC, product_name_normalized) AS rank_in_segment
    FROM agg
)
SELECT customer_scope, segment, segment_ar, rank_in_segment, product_name,
       quantity_sold, line_revenue, customers
FROM ranked
WHERE rank_in_segment <= 5
ORDER BY customer_scope, segment, rank_in_segment;

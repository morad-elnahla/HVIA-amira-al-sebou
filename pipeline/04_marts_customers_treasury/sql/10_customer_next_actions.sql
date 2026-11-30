-- =====================================================================
-- mart_s4.customer_next_actions | صف لكل عميل محلّل: الإجراء المقترح (بقاعدة) + آخر منتج اشتراه
-- بيحسب إيه؟  action_type من الشريحة، وآخر بند اشتراه (يفضّل منتج من الكتالوج) لقسم "Buy Again".
-- ليه؟        قسمي "Buy Again" و"Special for Loyal Customers" بس.
--             "Recommended for You" مش مدعوم (مفيش تصنيفات ولا داتا كفاية للتوصية)، و"Offers Response" مفيش داتا.
-- قاعدة:      الإجراء قاعدة وصفية حسب الشريحة، مش توصية مبنية على استجابة عروض.
--   champions/loyal_repeat -> loyal_priority   | at_risk -> win_back   | new_one_time -> buy_again
-- =====================================================================
CREATE TABLE mart_s4.customer_next_actions AS
WITH last_line AS (                 -- آخر بند اشتراه العميل (الأحدث، وبعدين الأعلى قيمة)
    SELECT DISTINCT ON (i.customer_id)
           i.customer_id,
           it.product_name_clean                                  AS last_product_name,
           it.product_id IS NOT NULL                              AS last_product_in_catalog,
           it.quantity                                            AS last_product_qty,
           (i.created_at AT TIME ZONE 'Africa/Cairo')::date       AS last_product_date,
           i.id                                                   AS last_invoice_id
    FROM clean.invoices_active i
    JOIN clean.invoice_items it ON it.invoice_id = i.id
    ORDER BY i.customer_id, i.created_at DESC, (it.product_id IS NOT NULL) DESC, it.line_total DESC, it.id
)
SELECT r.customer_id, r.customer_name, r.is_test_or_blank, r.segment, r.segment_ar,
       r.recency_days, r.frequency, r.monetary, r.at_risk_type,
       CASE WHEN r.segment IN ('champions', 'loyal_repeat') THEN 'loyal_priority'
            WHEN r.segment = 'at_risk'                      THEN 'win_back'
            ELSE 'buy_again' END                              AS action_type,
       CASE WHEN r.segment IN ('champions', 'loyal_repeat') THEN 'عميل نشط: أولوية للتواصل الشخصي والاحتفاظ بيه'
            WHEN r.segment = 'at_risk'                      THEN 'مرّ أكتر من 21 يوم من آخر شراء: متابعة (قاعدة وصفية)'
            ELSE 'اشترى حديثًا: تذكير بالشراء مرة تانية' END     AS action_reason_ar,
       l.last_product_name, l.last_product_in_catalog, l.last_product_qty, l.last_product_date, l.last_invoice_id
FROM mart_s4.customer_rfm r
LEFT JOIN last_line l ON l.customer_id = r.customer_id
ORDER BY r.customer_id;

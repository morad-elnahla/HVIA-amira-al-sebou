-- =====================================================================
-- mart_s4.rfm_thresholds | الحدود المستخدمة في الدرجات والشرائح (شفافية للمستخدم)
-- بيحسب إيه؟  حدود R و F و M وقاعدة At Risk، والقيمة الفعلية لحد الإنفاق (P33/P67).
-- ليه؟        الواجهة تعرض "إزاي اتحسبت الشرائح" من غير ما نكتب أرقام ثابتة في الكود.
-- =====================================================================
CREATE TABLE mart_s4.rfm_thresholds AS
WITH cuts AS (
    SELECT (percentile_cont(1.0/3) WITHIN GROUP (ORDER BY monetary))::numeric AS m_p33,
           (percentile_cont(2.0/3) WITHIN GROUP (ORDER BY monetary))::numeric AS m_p67,
           max(last_purchase_date)  AS ref_date,
           min(first_purchase_date) AS first_date
    FROM mart_s4.customer_rfm
)
SELECT * FROM (
    SELECT 1 AS sort_order, 'recency' AS metric, 'R=3' AS rule_name, 0::numeric AS min_value, 7::numeric AS max_value,
           'آخر شراء خلال 7 أيام من آخر تاريخ في الداتا' AS description_ar FROM cuts
    UNION ALL SELECT 2, 'recency', 'R=2', 8, 21, 'آخر شراء من 8 إلى 21 يوم' FROM cuts
    UNION ALL SELECT 3, 'recency', 'R=1', 22, NULL, 'آخر شراء من أكتر من 21 يوم (نصف مدة الداتا تقريبًا)' FROM cuts
    UNION ALL SELECT 4, 'frequency', 'F=1', 1, 1, 'فاتورة واحدة غير ملغاة' FROM cuts
    UNION ALL SELECT 5, 'frequency', 'F=2', 2, 2, 'فاتورتين' FROM cuts
    UNION ALL SELECT 6, 'frequency', 'F=3', 3, NULL, '3 فواتير أو أكتر' FROM cuts
    UNION ALL SELECT 7, 'monetary', 'M=1', NULL, round(m_p33, 2), 'إنفاق <= الثلث الأدنى (P33) بين العملاء المحلّلين' FROM cuts
    UNION ALL SELECT 8, 'monetary', 'M=2', round(m_p33, 2), round(m_p67, 2), 'إنفاق بين P33 و P67' FROM cuts
    UNION ALL SELECT 9, 'monetary', 'M=3', round(m_p67, 2), NULL, 'إنفاق > الثلث الأعلى (P67)' FROM cuts
    UNION ALL SELECT 10, 'segment', 'at_risk', 22, NULL,
           'At Risk = آخر شراء من أكتر من 21 يوم قبل ' || ref_date::text || '. قاعدة وصفية على فترة 44 يوم، مش churn حقيقي' FROM cuts
    UNION ALL SELECT 11, 'data_window', 'first_date', NULL, NULL, 'أول فاتورة غير ملغاة: ' || first_date::text FROM cuts
    UNION ALL SELECT 12, 'data_window', 'ref_date', NULL, NULL, 'آخر فاتورة غير ملغاة (تاريخ المرجع): ' || ref_date::text FROM cuts
) t ORDER BY sort_order;

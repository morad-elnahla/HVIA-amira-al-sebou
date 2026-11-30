-- =====================================================================
-- mart_s4.customer_rfm | صف لكل عميل عنده فاتورة غير ملغاة (الهوية = customer_id)
-- بيحسب إيه؟  Recency (أيام من آخر شراء لحد آخر تاريخ في الداتا)، Frequency (عدد الفواتير)،
--             Monetary (مجموع total)، درجات R/F/M من 1 لـ 3، والشريحة (segment).
-- ليه؟        عشان الواجهة تعرض الشرائح والفلاتر من غير أي حساب.
-- قواعد:
--   * الفواتير غير الملغاة بس (clean.invoices_active). العملاء ما اتدمجوش بالاسم.
--   * العميل التجريبي/الاسم الفاضي (19) مش بيتستبعد: is_test_or_blank = true والواجهة تفلتر.
--   * ref_date = آخر تاريخ فاتورة في الداتا (2026-11-21)، مش تاريخ النهارده.
--   * R_score: 3 = آخر 7 أيام، 2 = من 8 لـ 21 يوم، 1 = أكتر من 21 يوم (حدود ثابتة، الداتا 44 يوم بس).
--   * F_score: 1 = فاتورة واحدة، 2 = فاتورتين، 3 = 3 فواتير أو أكتر.
--   * M_score: ثلث (terciles) من الإنفاق بين العملاء المحلّلين: <= P33 -> 1، <= P67 -> 2، غير كده 3.
--   * الشرائح (الأولوية بالترتيب):
--       champions    : نشط (Recency <= 21) و M_score = 3
--       loyal_repeat : نشط و Frequency >= 2 (ومش champions)
--       new_one_time : نشط وفاتورة واحدة (ومش champions)
--       at_risk      : Recency > 21 يوم (أي Frequency/Monetary) = "ممكن يمشي"
--     ملحوظة: at_risk قاعدة وصفية لفترة قصيرة، مش churn حقيقي.
--   * is_frequency_outlier = true لو Frequency >= 10 (عميل واحد عنده 28 فاتورة في 11 يوم).
-- =====================================================================
CREATE TABLE mart_s4.customer_rfm AS
WITH ref AS (                       -- آخر تاريخ فاتورة في الداتا
    SELECT max((created_at AT TIME ZONE 'Africa/Cairo')::date) AS ref_date
    FROM clean.invoices_active
),
agg AS (                            -- تجميع الفواتير غير الملغاة لكل عميل
    SELECT customer_id,
           count(*)                                              AS frequency,
           sum(total)                                            AS monetary,
           min((created_at AT TIME ZONE 'Africa/Cairo')::date)   AS first_purchase_date,
           max((created_at AT TIME ZONE 'Africa/Cairo')::date)   AS last_purchase_date,
           count(DISTINCT (created_at AT TIME ZONE 'Africa/Cairo')::date) AS purchase_days,
           sum(remaining_amount)                                 AS outstanding_amount
    FROM clean.invoices_active
    GROUP BY customer_id
),
cuts AS (                           -- حدود الإنفاق (ثلث/ثلثين) بين العملاء المحلّلين
    SELECT percentile_cont(1.0/3) WITHIN GROUP (ORDER BY monetary) AS m_p33,
           percentile_cont(2.0/3) WITHIN GROUP (ORDER BY monetary) AS m_p67
    FROM agg
),
pay AS (                            -- أكتر وسيلة دفع (بالمبلغ) لكل عميل من payments_effective
    SELECT DISTINCT ON (customer_id) customer_id, method AS main_payment_method
    FROM (SELECT i.customer_id, p.method, sum(p.amount) AS amt
          FROM clean.payments_effective p
          JOIN clean.invoices_active i ON i.id = p.invoice_id
          GROUP BY i.customer_id, p.method) x
    ORDER BY customer_id, amt DESC, method
),
scored AS (
    SELECT c.id                                              AS customer_id,
           COALESCE(c.name_clean, 'بدون اسم')                AS customer_name,
           c.name_normalized,
           c.phone_is_valid,
           (COALESCE(c.name_normalized, '') = '' OR c.name_normalized = 'عميل تجريبي') AS is_test_or_blank,
           CASE WHEN COALESCE(c.name_normalized, '') = '' THEN 'blank'
                WHEN c.name_normalized = 'عميل تجريبي'   THEN 'test'
                ELSE 'normal' END                            AS customer_type,
           a.first_purchase_date,
           a.last_purchase_date,
           (r.ref_date - a.last_purchase_date)               AS recency_days,
           a.frequency,
           a.purchase_days,
           a.monetary,
           round(a.monetary / a.frequency, 2)                AS avg_order_value,
           a.outstanding_amount,
           pay.main_payment_method,
           (a.frequency >= 2)                                AS is_repeat_buyer,
           (a.purchase_days >= 2)                            AS returned_on_other_day,
           (a.frequency >= 10)                               AS is_frequency_outlier,
           CASE WHEN r.ref_date - a.last_purchase_date <= 7  THEN 3
                WHEN r.ref_date - a.last_purchase_date <= 21 THEN 2 ELSE 1 END AS r_score,
           CASE WHEN a.frequency >= 3 THEN 3 WHEN a.frequency = 2 THEN 2 ELSE 1 END AS f_score,
           CASE WHEN a.monetary <= k.m_p33 THEN 1
                WHEN a.monetary <= k.m_p67 THEN 2 ELSE 3 END AS m_score
    FROM agg a
    CROSS JOIN ref r
    CROSS JOIN cuts k
    JOIN clean.customers c ON c.id = a.customer_id
    LEFT JOIN pay ON pay.customer_id = a.customer_id
)
SELECT s.*,
       (r_score::text || f_score::text || m_score::text)     AS rfm_code,
       (r_score + f_score + m_score)                         AS rfm_total,
       CASE WHEN recency_days <= 21 AND m_score = 3 THEN 'champions'
            WHEN recency_days <= 21 AND frequency >= 2 THEN 'loyal_repeat'
            WHEN recency_days <= 21 THEN 'new_one_time'
            ELSE 'at_risk' END                               AS segment,
       CASE WHEN recency_days <= 21 AND m_score = 3 THEN 'عملاء مميزون (High Value / Champions)'
            WHEN recency_days <= 21 AND frequency >= 2 THEN 'عملاء متكررون (Loyal / Repeat Buyers)'
            WHEN recency_days <= 21 THEN 'عملاء جدد - شراء مرة واحدة حديثة'
            ELSE 'معرّضون للفقد (At Risk / May Churn)' END   AS segment_ar,
       CASE WHEN recency_days <= 21 THEN NULL
            WHEN m_score = 3 THEN 'high_value'
            WHEN frequency >= 2 THEN 'repeat'
            ELSE 'one_time' END                              AS at_risk_type
FROM scored s
ORDER BY customer_id;
ALTER TABLE mart_s4.customer_rfm ADD PRIMARY KEY (customer_id);

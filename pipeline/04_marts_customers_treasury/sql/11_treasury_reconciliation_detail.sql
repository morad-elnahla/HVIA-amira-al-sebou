-- =====================================================================
-- mart_s4.treasury_reconciliation_detail | الـ 66 صف "باقي أوردر/تحصيل" ونتيجة مطابقتهم مع payments
-- بيحسب إيه؟  لكل صف في treasury_additions عليه flag_possible_double_count: بندوّر على دفعة
--             في clean.payments_effective، ونصنّفه Matched / Probable / Unmatched.
-- ليه؟        نعرف مين الصفوف اللي محتمل اتسجلت مرتين (في الخزنة وفي الدفعات).
-- منطق المطابقة (بسيط وثابت):
--   شروط أساسية: المبلغ في الخزنة > 0 وغير outlier، والدفعة في نفس يوم الخزنة أو قبله/بعده بيوم (توقيت القاهرة).
--   Matched  : فرق المبلغ <= 0.01 ج.م (مبلغ مطابق تمامًا).
--   Probable : فرق المبلغ <= أكبر من (1 ج.م) و (0.5% من مبلغ الخزنة)، ومش Matched. دليل ضعيف (انظر placebo).
--   Unmatched: غير كده، ومعاه unmatched_reason:
--       non_positive_amount (صفر/سالب) | outlier_amount (1,000,000) | no_payment_within_tolerance
--       | candidate_payment_used_by_another_row (الدفعة اتاخدت لصف أنسب).
--   كل دفعة بتتطابق مع صف واحد بس (one-to-one). الأولوية: Matched ثم أقل فرق مبلغ ثم أقرب يوم.
--   الاسم/الفاتورة مش مستخدمين في المطابقة: أسباب الخزنة فيها أسماء أول (نوح، تيا...) مش موجودة في customers
--   والدفعات مالهاش اسم؛ فالمطابقة بالمبلغ والتاريخ بس.
--   النتيجة "اشتباه محتاج مراجعة بشرية" مش حكم نهائي (needs_human_review = true دايمًا).
-- =====================================================================
CREATE TABLE mart_s4.treasury_reconciliation_detail AS
WITH t AS (
    SELECT id AS treasury_id,
           (created_at AT TIME ZONE 'Africa/Cairo')::date AS treasury_date,
           amount, method, reason_clean, flag_outlier, flag_suspicious
    FROM clean.treasury_additions
    WHERE flag_possible_double_count
),
p AS (
    SELECT p.id AS payment_id, p.invoice_id, i.number AS invoice_number, i.customer_id,
           p.amount, p.method, (p.paid_at AT TIME ZONE 'Africa/Cairo')::date AS payment_date
    FROM clean.payments_effective p
    JOIN clean.invoices i ON i.id = p.invoice_id
),
cand AS (                            -- كل الأزواج (صف خزنة، دفعة) اللي تحقق الشروط
    SELECT t.treasury_id, p.payment_id, p.invoice_id, p.invoice_number, p.customer_id,
           p.amount AS payment_amount, p.method AS payment_method, p.payment_date,
           abs(p.amount - t.amount)         AS amount_diff,
           (p.payment_date - t.treasury_date) AS days_diff,
           CASE WHEN abs(p.amount - t.amount) <= 0.01 THEN 'Matched' ELSE 'Probable' END AS tier
    FROM t
    JOIN p ON p.payment_date BETWEEN t.treasury_date - 1 AND t.treasury_date + 1
          AND abs(p.amount - t.amount) <= greatest(1, 0.005 * t.amount)
    WHERE t.amount > 0 AND NOT t.flag_outlier
),
best_per_row AS (                    -- أفضل دفعة لكل صف خزنة
    SELECT DISTINCT ON (treasury_id) *
    FROM cand
    ORDER BY treasury_id, (tier = 'Matched') DESC, amount_diff, abs(days_diff), payment_id
),
best AS (                            -- دفعة واحدة لصف واحد بس (one-to-one)
    SELECT * FROM (
        SELECT b.*, row_number() OVER (PARTITION BY payment_id
                                       ORDER BY (tier = 'Matched') DESC, amount_diff, treasury_id) AS rn
        FROM best_per_row b) x
    WHERE rn = 1
)
SELECT t.treasury_id,
       t.treasury_date,
       t.amount                                   AS treasury_amount,
       t.method                                   AS treasury_method,
       t.reason_clean                             AS treasury_reason,
       t.flag_outlier,
       t.flag_suspicious,
       (t.reason_clean ~ 'اونلاين|اون لاين')      AS reason_mentions_online,
       COALESCE(b.tier, 'Unmatched')              AS match_status,
       CASE COALESCE(b.tier, 'Unmatched')
            WHEN 'Matched'  THEN 'متطابق'
            WHEN 'Probable' THEN 'محتمل (دليل ضعيف)'
            ELSE 'غير متطابق' END                 AS match_status_ar,
       CASE WHEN b.tier = 'Matched'  THEN 'exact_amount_within_1_day'
            WHEN b.tier = 'Probable' THEN 'amount_within_0.5pct_within_1_day'
            ELSE NULL END                         AS match_rule,
       CASE WHEN b.tier IS NOT NULL THEN NULL
            WHEN t.amount <= 0                    THEN 'non_positive_amount'
            WHEN t.flag_outlier                   THEN 'outlier_amount'
            WHEN bp.treasury_id IS NOT NULL       THEN 'candidate_payment_used_by_another_row'
            ELSE 'no_payment_within_tolerance' END AS unmatched_reason,
       b.payment_id                               AS candidate_payment_id,
       b.invoice_id                               AS candidate_invoice_id,
       b.invoice_number                           AS candidate_invoice_number,
       b.customer_id                              AS candidate_customer_id,
       b.payment_amount                           AS candidate_payment_amount,
       b.payment_method                           AS candidate_payment_method,
       b.payment_date                             AS candidate_payment_date,
       round(b.payment_amount - t.amount, 2)      AS amount_diff,
       b.days_diff,
       (b.payment_method = t.method)              AS method_matches,
       CASE WHEN b.tier = 'Matched'  THEN 'exact'
            WHEN b.tier = 'Probable' THEN 'weak_near_amount'
            ELSE 'none' END                       AS evidence_strength,
       true                                       AS needs_human_review
FROM t
LEFT JOIN best b          ON b.treasury_id  = t.treasury_id
LEFT JOIN best_per_row bp ON bp.treasury_id = t.treasury_id
ORDER BY t.treasury_date, t.treasury_id;
ALTER TABLE mart_s4.treasury_reconciliation_detail ADD PRIMARY KEY (treasury_id);

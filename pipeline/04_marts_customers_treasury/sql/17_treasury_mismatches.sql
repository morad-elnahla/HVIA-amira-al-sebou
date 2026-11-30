-- =====================================================================
-- mart_s4.treasury_mismatches | قايمة "اشتباهات محتاجة مراجعة بشرية" (مش أحكام نهائية)
-- بيحسب إيه؟  كل حاجة غريبة في الخزنة في جدول واحد مرتب بالأولوية:
--   unmatched_receipt          : إيصال في الخزنة مالقيناش له دفعة (من الـ 66)
--   probable_amount_difference : مطابقة ضعيفة بفرق في المبلغ
--   outlier_amount             : مبلغ 1,000,000 (3 صفوف)
--   non_positive_amount        : مبلغ صفر أو سالب (11 صف في الخزنة كلها)
--   possible_refund            : مصروف سببه مرتجع (مرتجع محتمل غير مطابق لجدول refunds الفاضي)
--   duplicate_payment_cancelled: دفعة مكررة على فاتورة ملغاة (3 دفعات، مستبعدة بالفعل من التحصيل)
-- ليه؟        جدول "Mismatches to Investigate" في الواجهة. is_final_verdict = false دايمًا.
-- الأولوية:   High: outlier أو مبلغ >= 5,000 | Medium: مبلغ >= 1,000 أو Probable | Low: الباقي.
-- =====================================================================
CREATE TABLE mart_s4.treasury_mismatches AS
WITH src AS (
    -- 1) إيصالات في الخزنة ملقيناش لها دفعة (من غير outlier والصفر/السالب لأنهم تحت)
    SELECT 'unmatched_receipt' AS mismatch_type, 'إيصال مش لاقيين له دفعة' AS mismatch_type_ar,
           'treasury_additions' AS source_table, d.treasury_id AS source_id, d.treasury_date AS event_date,
           d.treasury_amount AS amount, d.treasury_reason AS description,
           NULL::int AS candidate_payment_id, NULL::numeric AS candidate_amount, NULL::numeric AS difference
    FROM mart_s4.treasury_reconciliation_detail d
    WHERE d.match_status = 'Unmatched' AND d.unmatched_reason IN ('no_payment_within_tolerance', 'candidate_payment_used_by_another_row')
    UNION ALL
    -- 2) مطابقة ضعيفة بفرق مبلغ
    SELECT 'probable_amount_difference', 'مطابقة ضعيفة بفرق في المبلغ',
           'treasury_additions', d.treasury_id, d.treasury_date, d.treasury_amount, d.treasury_reason,
           d.candidate_payment_id, d.candidate_payment_amount, d.amount_diff
    FROM mart_s4.treasury_reconciliation_detail d WHERE d.match_status = 'Probable'
    UNION ALL
    -- 3) مبالغ outlier
    SELECT 'outlier_amount', 'مبلغ ضخم غير منطقي (1,000,000)',
           'treasury_additions', t.id, (t.created_at AT TIME ZONE 'Africa/Cairo')::date, t.amount, t.reason_clean,
           NULL, NULL, NULL
    FROM clean.treasury_additions t WHERE t.flag_outlier
    UNION ALL
    -- 4) مبالغ صفر/سالب
    SELECT 'non_positive_amount', 'مبلغ صفر أو سالب',
           'treasury_additions', t.id, (t.created_at AT TIME ZONE 'Africa/Cairo')::date, t.amount, t.reason_clean,
           NULL, NULL, NULL
    FROM clean.treasury_additions t WHERE t.flag_suspicious
    UNION ALL
    -- 5) مرتجعات محتملة (مصروفات)
    SELECT 'possible_refund', 'مرتجع محتمل مسجّل كمصروف',
           'expenses', r.expense_id, r.expense_date, r.amount, r.reason, NULL, NULL, NULL
    FROM mart_s4.treasury_possible_refunds r
    UNION ALL
    -- 6) دفعات مكررة على فواتير ملغاة (مستبعدة من payments_effective)
    SELECT 'duplicate_payment_cancelled', 'دفعة مكررة على فاتورة ملغاة (مستبعدة)',
           'payments', p.id, (p.paid_at AT TIME ZONE 'Africa/Cairo')::date, p.amount,
           'فاتورة ملغاة ' || p.invoice_id || ' وبديلتها ' || p.replacement_invoice_id,
           p.replacement_payment_id, NULL, NULL
    FROM clean.payments p WHERE p.is_duplicate_of_cancelled
),
scored AS (
    SELECT src.*,
           CASE WHEN mismatch_type = 'outlier_amount' OR amount >= 5000 THEN 'High'
                WHEN amount >= 1000 OR mismatch_type = 'probable_amount_difference' THEN 'Medium'
                ELSE 'Low' END AS severity
    FROM src
)
SELECT row_number() OVER (ORDER BY CASE severity WHEN 'High' THEN 1 WHEN 'Medium' THEN 2 ELSE 3 END,
                                   abs(amount) DESC, source_table, source_id)::int AS priority_rank,
       mismatch_type, mismatch_type_ar, severity,
       source_table, source_id, event_date, amount, description,
       candidate_payment_id, candidate_amount, difference,
       false AS is_final_verdict,
       CASE mismatch_type
            WHEN 'unmatched_receipt'             THEN 'راجع دفتر الخزنة: هل الإيصال ده تحصيل حقيقي ومتسجّل على فاتورة بمبلغ مختلف؟'
            WHEN 'probable_amount_difference'    THEN 'قارن الإيصال بالدفعة المرشّحة؛ التطابق ضعيف وممكن يكون صدفة'
            WHEN 'outlier_amount'                THEN 'غالبًا خطأ إدخال (1,000,000): اسأل صاحب المحل عن المبلغ الحقيقي'
            WHEN 'non_positive_amount'           THEN 'مبلغ صفر/سالب: راجع هل هو تصحيح أو خطأ إدخال'
            WHEN 'possible_refund'               THEN 'اتأكد هل هو مرتجع فعلًا وأعد تصنيفه لو لزم (قرار مفتوح)'
            ELSE 'للعلم: مستبعدة بالفعل من التحصيل الفعلي' END AS suggested_review_ar
FROM scored
ORDER BY priority_rank;

-- =====================================================================
-- mart_s4.treasury_reconciliation_summary | ملخص نتايج المطابقة (صف لكل حالة)
-- بيحسب إيه؟  لكل حالة (Matched/Probable/Unmatched): عدد الصفوف والمبلغ ونسبهم،
--             والمبلغ بعد استبعاد outlier والسالب/الصفر (عشان الـ 3,000,000 متشوّهش النسب).
-- ليه؟        كارت/دونت Reconciliation Status. كل الحالات "اشتباهات مراجعة" مش حكم نهائي.
-- =====================================================================
CREATE TABLE mart_s4.treasury_reconciliation_summary AS
WITH st(match_status, match_status_ar, status_order) AS (VALUES
    ('Matched',   'متطابق',            1),
    ('Probable',  'محتمل (دليل ضعيف)', 2),
    ('Unmatched', 'غير متطابق',        3)),
agg AS (
    SELECT st.match_status, st.match_status_ar, st.status_order,
           count(d.treasury_id)                                                     AS rows_count,
           COALESCE(sum(d.treasury_amount), 0)                                      AS amount_as_recorded,
           count(*) FILTER (WHERE NOT d.flag_outlier AND NOT d.flag_suspicious)     AS rows_excl_flags,
           COALESCE(sum(d.treasury_amount) FILTER (WHERE NOT d.flag_outlier AND NOT d.flag_suspicious), 0) AS amount_excl_flags
    FROM st LEFT JOIN mart_s4.treasury_reconciliation_detail d ON d.match_status = st.match_status
    GROUP BY st.match_status, st.match_status_ar, st.status_order
)
SELECT match_status, match_status_ar, status_order,
       rows_count,
       round(100.0 * rows_count / NULLIF(sum(rows_count) OVER (), 0), 1)           AS rows_pct,
       amount_as_recorded,
       rows_excl_flags,
       amount_excl_flags,
       round(100.0 * amount_excl_flags / NULLIF(sum(amount_excl_flags) OVER (), 0), 1) AS amount_excl_flags_pct
FROM agg
ORDER BY status_order;

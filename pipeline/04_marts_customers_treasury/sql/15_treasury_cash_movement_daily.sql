-- =====================================================================
-- mart_s4.treasury_cash_movement_daily | حركة النقدية اليومية (صف لكل يوم في الفترة)
-- بيحسب إيه؟  لكل يوم: تحصيلات الفواتير (بوسيلة الدفع)، إضافات الخزنة (A/B/C)، المصروفات،
--             المرتجعات المحتملة، الصافي اليومي والتراكمي لكل صيغة.
-- ليه؟        رسم Cash Movement عبر الفترة. نفس تعريف الصيغ A/B/C في treasury_position_scenarios.
-- التاريخ:    توقيت القاهرة. الأيام بدون حركة بتظهر بصفر.
-- =====================================================================
CREATE TABLE mart_s4.treasury_cash_movement_daily AS
WITH bounds AS (
    SELECT min(d) AS d0, max(d) AS d1 FROM (
        SELECT (paid_at AT TIME ZONE 'Africa/Cairo')::date AS d FROM clean.payments_effective
        UNION ALL SELECT (created_at AT TIME ZONE 'Africa/Cairo')::date FROM clean.treasury_additions
        UNION ALL SELECT (created_at AT TIME ZONE 'Africa/Cairo')::date FROM clean.expenses) x
),
days AS (SELECT generate_series(d0, d1, interval '1 day')::date AS movement_date FROM bounds),
rec AS (
    SELECT (paid_at AT TIME ZONE 'Africa/Cairo')::date AS d, sum(amount) AS receipts_total, count(*) AS receipts_count,
           sum(amount) FILTER (WHERE method = 'cash')     AS receipts_cash,
           sum(amount) FILTER (WHERE method = 'instapay') AS receipts_instapay,
           sum(amount) FILTER (WHERE method = 'wallet')   AS receipts_wallet
    FROM clean.payments_effective GROUP BY 1
),
addi AS (
    SELECT (created_at AT TIME ZONE 'Africa/Cairo')::date AS d,
           sum(amount) AS additions_a,
           sum(amount) FILTER (WHERE NOT flag_outlier AND NOT flag_suspicious) AS additions_b,
           sum(amount) FILTER (WHERE NOT flag_outlier AND NOT flag_suspicious AND NOT flag_possible_double_count) AS additions_c
    FROM clean.treasury_additions GROUP BY 1
),
ex AS (
    SELECT (created_at AT TIME ZONE 'Africa/Cairo')::date AS d, sum(amount) AS expenses_total, count(*) AS expenses_count,
           sum(amount) FILTER (WHERE reason_clean ~ 'مرتجع|استرجاع|رجيع|ارجاع|مرتجه') AS possible_refund_expenses
    FROM clean.expenses GROUP BY 1
),
daily AS (
    SELECT days.movement_date,
           COALESCE(rec.receipts_total, 0)   AS receipts_total,
           COALESCE(rec.receipts_count, 0)   AS receipts_count,
           COALESCE(rec.receipts_cash, 0)    AS receipts_cash,
           COALESCE(rec.receipts_instapay, 0) AS receipts_instapay,
           COALESCE(rec.receipts_wallet, 0)  AS receipts_wallet,
           COALESCE(addi.additions_a, 0)     AS additions_a,
           COALESCE(addi.additions_b, 0)     AS additions_b,
           COALESCE(addi.additions_c, 0)     AS additions_c,
           COALESCE(ex.expenses_total, 0)    AS expenses_total,
           COALESCE(ex.expenses_count, 0)    AS expenses_count,
           COALESCE(ex.possible_refund_expenses, 0) AS possible_refund_expenses
    FROM days
    LEFT JOIN rec  ON rec.d  = days.movement_date
    LEFT JOIN addi ON addi.d = days.movement_date
    LEFT JOIN ex   ON ex.d   = days.movement_date
)
SELECT daily.*,
       (receipts_total + additions_a - expenses_total) AS net_a,
       (receipts_total + additions_b - expenses_total) AS net_b,
       (receipts_total + additions_c - expenses_total) AS net_c,
       sum(receipts_total + additions_a - expenses_total) OVER (ORDER BY movement_date) AS cumulative_a,
       sum(receipts_total + additions_b - expenses_total) OVER (ORDER BY movement_date) AS cumulative_b,
       sum(receipts_total + additions_c - expenses_total) OVER (ORDER BY movement_date) AS cumulative_c
FROM daily
ORDER BY movement_date;

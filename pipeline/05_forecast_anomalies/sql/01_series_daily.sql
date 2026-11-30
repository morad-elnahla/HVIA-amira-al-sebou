-- =====================================================================
-- mart_s5.series_daily | السلسلة اليومية الأساسية (صف لكل يوم من أول يوم لآخر يوم)
-- بيحسب إيه؟  لكل يوم بين 2026-10-09 و 2026-11-21 (44 يوم): صافي المبيعات (total بعد الخصم)
--            وعدد الأوردرات، من الفواتير غير الملغاة (clean.invoices_active) بتوقيت القاهرة.
-- ليه؟       ده المصدر الوحيد لموديلات التوقع. الأيام اللي مفيهاش فواتير بتتحط صفر (مش NULL)
--            عشان المتوسطات متتفخّمش: لو اليوم اتشال من السلسلة المتوسط هيطلع أعلى من الحقيقي.
--            عمود other_records_that_day بيقول لو في أي حركة تانية (دفعات/مصروفات/خزنة) في اليوم:
--            لو صفر في الكل يبقى اليوم غالبًا مقفول أو مش متسجل، ومش بس "مفيش مبيعات".
-- قاعدة:      مجموع sales_net لازم = 1,045,974.22 (مطابق App 1).
-- =====================================================================
CREATE TABLE mart_s5.series_daily AS
WITH days AS (
    SELECT d::date AS series_date
    FROM generate_series(
            (SELECT min((created_at AT TIME ZONE 'Africa/Cairo')::date) FROM clean.invoices),
            (SELECT max((created_at AT TIME ZONE 'Africa/Cairo')::date) FROM clean.invoices),
            interval '1 day') AS d
),
sales AS (
    SELECT (created_at AT TIME ZONE 'Africa/Cairo')::date AS series_date,
           sum(total) AS sales_net, count(*) AS orders
    FROM clean.invoices_active GROUP BY 1
),
other AS (   -- أي حركة تانية في اليوم (دفعات فعّالة + مصروفات + إضافات خزنة + فواتير ملغاة)
    SELECT series_date, sum(n) AS n FROM (
        SELECT (paid_at AT TIME ZONE 'Africa/Cairo')::date AS series_date, count(*) n FROM clean.payments_effective GROUP BY 1
        UNION ALL SELECT (created_at AT TIME ZONE 'Africa/Cairo')::date, count(*) FROM clean.expenses GROUP BY 1
        UNION ALL SELECT (created_at AT TIME ZONE 'Africa/Cairo')::date, count(*) FROM clean.treasury_additions GROUP BY 1
        UNION ALL SELECT (created_at AT TIME ZONE 'Africa/Cairo')::date, count(*) FROM clean.invoices WHERE status = 'CANCELLED' GROUP BY 1
    ) u GROUP BY 1
)
SELECT row_number() OVER (ORDER BY d.series_date)::int                       AS day_index,
       d.series_date,
       extract(isodow FROM d.series_date)::int                               AS weekday_iso,   -- 1=الاثنين ... 7=الأحد
       (ARRAY['الاثنين','الثلاثاء','الأربعاء','الخميس','الجمعة','السبت','الأحد'])[extract(isodow FROM d.series_date)::int] AS weekday_name_ar,
       coalesce(s.sales_net, 0)::numeric(14,2)                               AS sales_net,
       coalesce(s.orders, 0)::int                                            AS orders,
       (s.orders IS NULL)                                                    AS is_zero_day,
       coalesce(o.n, 0)::int                                                 AS other_records_that_day
FROM days d
LEFT JOIN sales s USING (series_date)
LEFT JOIN other o USING (series_date)
ORDER BY d.series_date;

ALTER TABLE mart_s5.series_daily ADD PRIMARY KEY (series_date);

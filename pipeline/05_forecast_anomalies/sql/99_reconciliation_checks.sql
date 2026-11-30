-- =====================================================================
-- mart_s5.app5_reconciliation_checks | فحوصات المطابقة (كل رقم بيتقارن بمصدره) + إثبات عدم لمس الداتا
-- بيحسب إيه؟  كل فحص: المتوقع، الفعلي، النتيجة PASS/FAIL. (يتشغّل في الآخر بعد كل الجداول)
-- ليه؟       كارت "Data Validated" في الصفحة بيقرا من هنا: كل الفحوصات PASS = داتا متحقق منها.
-- المجموعات: series (السلاسل) | forecast (التوقع) | alerts (الأرقام مقابل المراحل اللي فاتت) |
--            trace (كل تنبيه ليه مصدر في clean) | no_touch (public/clean/audit ما اتغيّروش)
-- =====================================================================
-- لقطة "بعد" لـ public و clean و audit (نفس طريقة 00_setup)
DO $$
DECLARE r record; n bigint; h text;
BEGIN
    FOR r IN SELECT table_schema AS s, table_name AS t
             FROM information_schema.tables
             WHERE table_schema IN ('public','clean','audit') AND table_type = 'BASE TABLE' ORDER BY 1, 2
    LOOP
        EXECUTE format('SELECT count(*), coalesce(md5(string_agg(x::text, '','' ORDER BY x::text)), md5('''')) FROM %I.%I x', r.s, r.t) INTO n, h;
        INSERT INTO mart_s5._no_touch VALUES ('after', r.s, r.t, n, h);
    END LOOP;
END $$;

CREATE TABLE mart_s5.app5_reconciliation_checks (
    check_id    int GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    check_group text NOT NULL,
    check_name  text NOT NULL,
    expected    numeric,
    actual      numeric,
    status      text NOT NULL,
    note_ar     text
);

INSERT INTO mart_s5.app5_reconciliation_checks (check_group, check_name, expected, actual, status, note_ar)
SELECT g, n, e, a, CASE WHEN e IS NOT DISTINCT FROM a THEN 'PASS' ELSE 'FAIL' END, note
FROM (VALUES
 -- ---- السلاسل ----
 ('series','actual_sales_sum_equals_app1', 1045974.22::numeric,
    (SELECT sum(value) FROM mart_s5.forecast_daily_sales WHERE point_type='actual'), 'مجموع الفعلي = صافي مبيعات App 1'),
 ('series','actual_sales_sum_equals_clean', (SELECT sum(total) FROM clean.invoices_active),
    (SELECT sum(value) FROM mart_s5.forecast_daily_sales WHERE point_type='actual'), 'نفس الرقم من clean.invoices_active مباشرة'),
 ('series','actual_orders_sum', 396::numeric, (SELECT sum(value) FROM mart_s5.forecast_daily_orders WHERE point_type='actual'), '396 أوردر غير ملغى (App 1)'),
 ('series','history_days', 44::numeric, (SELECT count(*) FROM mart_s5.forecast_daily_sales WHERE point_type='actual')::numeric, '2026-10-09 إلى 2026-11-21'),
 ('series','zero_filled_days', 7::numeric, (SELECT count(*) FROM mart_s5.forecast_daily_sales WHERE is_zero_filled)::numeric, 'أيام اتحطت صفر (مش NULL)'),
 ('series','zero_days_have_no_other_records', 0::numeric, (SELECT coalesce(sum(other_records_that_day),0) FROM mart_s5.series_daily WHERE is_zero_day)::numeric, 'الأيام الصفرية مفيهاش أي حركة في أي جدول'),
 ('series','no_null_in_series', 0::numeric, (SELECT count(*) FROM mart_s5.forecast_daily_sales WHERE value IS NULL)::numeric + (SELECT count(*) FROM mart_s5.forecast_daily_orders WHERE value IS NULL), 'مفيش NULL في القيم'),
 -- ---- التوقع ----
 ('forecast','sales_forecast_rows', 14::numeric, (SELECT count(*) FROM mart_s5.forecast_daily_sales WHERE point_type='forecast')::numeric, 'أفق 14 يوم'),
 ('forecast','orders_forecast_rows', 14::numeric, (SELECT count(*) FROM mart_s5.forecast_daily_orders WHERE point_type='forecast')::numeric, 'أفق 14 يوم'),
 ('forecast','band_order_violations', 0::numeric,
    (SELECT count(*) FROM (SELECT * FROM mart_s5.forecast_daily_sales UNION ALL SELECT * FROM mart_s5.forecast_daily_orders) t
      WHERE point_type='forecast' AND NOT (lower_95 >= 0 AND lower_95 <= value AND value <= upper_95))::numeric,
    'الحد الأدنى >= 0 وبين الأدنى والأعلى للتوقع'),
 ('forecast','models_with_mape_and_mae', 8::numeric, (SELECT count(*) FROM mart_s5.forecast_model_comparison WHERE mae IS NOT NULL AND mape_pct IS NOT NULL)::numeric, '4 موديلات × سلسلتين، كلهم بـ MAPE و MAE'),
 ('forecast','one_selected_model_per_series', 2::numeric, (SELECT count(*) FROM mart_s5.forecast_model_comparison WHERE is_selected)::numeric, 'موديل مختار لكل سلسلة'),
 ('forecast','backtest_rows', 112::numeric, (SELECT count(*) FROM mart_s5.forecast_backtest_daily)::numeric, '2 سلسلة × 4 موديلات × 14 يوم'),
 ('forecast','mae_recomputed_from_backtest_rows',
    0::numeric,
    (SELECT round(max(abs(b.m - c.mae)), 2) FROM (SELECT series_name, model_name, avg(abs_error) m FROM mart_s5.forecast_backtest_daily GROUP BY 1,2) b
      JOIN mart_s5.forecast_model_comparison c USING (series_name, model_name)), 'أكبر فرق بين MAE في الجدول و MAE بعد إعادة حسابه من صفوف الـ Backtest'),
 ('forecast','coverage_recomputed_from_backtest_rows',
    0::numeric,
    (SELECT max(abs(s.backtest_covered_days - b.c)) FROM mart_s5.forecast_summary s
      JOIN (SELECT series_name, count(*) FILTER (WHERE is_within_95) c FROM mart_s5.forecast_backtest_daily WHERE is_selected GROUP BY 1) b USING (series_name))::numeric,
    'عدد الأيام جوه النطاق في الملخص = اللي بيتعدّ من صفوف الـ Backtest'),
 -- ---- التنبيهات مقابل أرقام المراحل اللي فاتت ----
 ('alerts','customer_284_invoices', 28::numeric, (SELECT count(*) FROM clean.invoices_active WHERE customer_id = 284)::numeric, 'المرحلة 4: 28 فاتورة'),
 ('alerts','customer_284_distinct_days', 10::numeric, (SELECT count(DISTINCT (created_at AT TIME ZONE 'Africa/Cairo')::date) FROM clean.invoices_active WHERE customer_id = 284)::numeric, 'المرحلة 4: 10 أيام'),
 ('alerts','largest_order', 40000::numeric, (SELECT max(total) FROM clean.invoices_active), 'المرحلة 3: أكبر أوردر 40,000'),
 ('alerts','orders_5000_plus_count', 55::numeric, (SELECT count(*) FROM mart_s5.anomaly_alerts WHERE alert_type='large_order')::numeric, 'المرحلة 3: 55 أوردر'),
 ('alerts','orders_5000_plus_value', 507938::numeric, (SELECT sum(value) FROM mart_s5.anomaly_alerts WHERE alert_type='large_order'), 'المرحلة 3: 507,938'),
 ('alerts','price_outliers', 34::numeric, (SELECT count(*) FROM mart_s5.anomaly_alerts WHERE alert_type='price_outlier')::numeric, 'المرحلة 3: 34 بند (24 أعلى + 10 أقل)'),
 ('alerts','price_outlier_toy_750_vs_10', 75::numeric, (SELECT score FROM mart_s5.anomaly_alerts WHERE alert_type='price_outlier' AND value = 750 AND expected_value = 10), 'لعب بلاستيك 750 والمرجع 10 = 75 ضعف'),
 ('alerts','treasury_million_rows', 3::numeric, (SELECT count(*) FROM mart_s5.anomaly_alerts WHERE alert_type='treasury_outlier_amount')::numeric, '3 × 1,000,000'),
 ('alerts','treasury_minus_250_rows', 4::numeric, (SELECT count(*) FROM mart_s5.anomaly_alerts WHERE alert_type='treasury_negative_amount' AND value = -250)::numeric, '4 × -250'),
 ('alerts','treasury_zero_rows', 7::numeric, (SELECT count(*) FROM mart_s5.anomaly_alerts WHERE alert_type='treasury_zero_amount')::numeric, '7 أصفار'),
 ('alerts','cost_above_price_lines', 14::numeric, (SELECT count(*) FROM mart_s5.anomaly_alerts WHERE alert_type='cost_above_price')::numeric, 'المرحلة 2/3: 14 بند'),
 ('alerts','cancelled_no_replacement_count', 10::numeric, (SELECT count(*) FROM mart_s5.anomaly_alerts WHERE alert_type='cancelled_no_replacement')::numeric, 'المرحلة 3: 10 فواتير'),
 ('alerts','cancelled_no_replacement_value', 37485::numeric, (SELECT sum(value) FROM mart_s5.anomaly_alerts WHERE alert_type='cancelled_no_replacement'), 'المرحلة 3: 37,485'),
 -- ---- كل تنبيه ليه مصدر ----
 ('trace','alerts_without_source_ref', 0::numeric, (SELECT count(*) FROM mart_s5.anomaly_alerts WHERE source_table IS NULL OR source_ref IS NULL)::numeric, 'كل تنبيه ليه جدول ومرجع'),
 ('trace','invoice_alerts_orphans', 0::numeric,
    (SELECT count(*) FROM mart_s5.anomaly_alerts a LEFT JOIN clean.invoices i ON i.id = a.source_row_id
      WHERE a.alert_type IN ('large_order','cancelled_no_replacement') AND (i.id IS NULL OR i.number <> a.source_ref))::numeric, 'رقم الفاتورة والـ id موجودين ومتطابقين في clean.invoices'),
 ('trace','item_alerts_orphans', 0::numeric,
    (SELECT count(*) FROM mart_s5.anomaly_alerts a LEFT JOIN clean.invoice_items ii ON ii.id = a.source_row_id LEFT JOIN clean.invoices i ON i.id = ii.invoice_id
      WHERE a.alert_type IN ('price_outlier','cost_above_price') AND (ii.id IS NULL OR a.source_ref <> i.number || ' / بند ' || ii.id))::numeric, 'البند موجود وتابع للفاتورة المذكورة في clean.invoice_items'),
 ('trace','treasury_alerts_orphans', 0::numeric,
    (SELECT count(*) FROM mart_s5.anomaly_alerts a LEFT JOIN clean.treasury_additions t ON t.id = a.source_row_id
      WHERE a.alert_type LIKE 'treasury_%' AND (t.id IS NULL OR a.value <> t.amount))::numeric, 'صف الخزنة موجود وبنفس المبلغ'),
 ('trace','customer_alert_orphans', 0::numeric,
    (SELECT count(*) FROM mart_s5.anomaly_alerts a LEFT JOIN clean.customers c ON c.id = a.source_row_id
      WHERE a.alert_type = 'customer_burst' AND c.id IS NULL)::numeric, 'العميل موجود في clean.customers'),
 ('trace','statistical_alert_orphans', 0::numeric,
    (SELECT count(*) FROM mart_s5.anomaly_alerts a LEFT JOIN mart_s5.series_daily s ON s.series_date = a.alert_date
      WHERE a.alert_layer = 'statistical'
        AND (s.series_date IS NULL
             OR (a.alert_type = 'no_activity_day' AND NOT (s.is_zero_day AND s.other_records_that_day = 0))
             OR (a.alert_type <> 'no_activity_day' AND (s.orders = 0 OR s.orders <> (SELECT count(*) FROM clean.invoices_active i WHERE (i.created_at AT TIME ZONE 'Africa/Cairo')::date = a.alert_date)))))::numeric,
    'اليوم موجود، وأيام الشذوذ عليها فواتير فعلًا، والأيام الفاضية مفيهاش حاجة'),
 -- ---- لا تعديل في public / clean / audit ----
 ('no_touch','tables_snapshotted', (SELECT count(*) FROM mart_s5._no_touch WHERE phase='before')::numeric, (SELECT count(*) FROM mart_s5._no_touch WHERE phase='after')::numeric, 'نفس عدد الجداول قبل وبعد'),
 ('no_touch','row_count_changes', 0::numeric,
    (SELECT count(*) FROM mart_s5._no_touch b JOIN mart_s5._no_touch a USING (schema_name, table_name)
      WHERE b.phase='before' AND a.phase='after' AND b.row_count <> a.row_count)::numeric, 'عدد الصفوف في كل جدول زي ما هو'),
 ('no_touch','md5_changes', 0::numeric,
    (SELECT count(*) FROM mart_s5._no_touch b JOIN mart_s5._no_touch a USING (schema_name, table_name)
      WHERE b.phase='before' AND a.phase='after' AND b.md5_hash <> a.md5_hash)::numeric, 'بصمة md5 للمحتوى زي ما هي')
) AS t(g, n, e, a, note);

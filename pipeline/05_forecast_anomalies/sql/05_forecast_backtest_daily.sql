-- =====================================================================
-- mart_s5.forecast_backtest_daily | توقعات كل موديل على أيام الاختبار (آخر 14 يوم)
-- بيحسب إيه؟  لكل يوم اختبار ولكل موديل: الفعلي، المتوقع، الخطأ المطلق، ونسبة الخطأ.
--            وللموديل المختار: هل الفعلي وقع جوه نطاق 95% ولا لأ.
-- ليه؟       ده الدليل على كل MAPE/MAE في forecast_model_comparison، وكمان رسم
--            "التوقع مقابل الفعلي" على فترة الاختبار، ومصدر نسبة التغطية.
-- مين بيملّيه؟ forecasting.py
-- =====================================================================
CREATE TABLE mart_s5.forecast_backtest_daily (
    series_name     text          NOT NULL,
    series_date     date          NOT NULL,
    model_name      text          NOT NULL,
    actual_value    numeric(14,2) NOT NULL,
    predicted_value numeric(14,2) NOT NULL,
    abs_error       numeric(14,2) NOT NULL,
    ape_pct         numeric(10,2),               -- NULL لو الفعلي صفر (مفيش نسبة)
    lower_95        numeric(14,2),               -- للموديل المختار فقط
    upper_95        numeric(14,2),
    is_within_95    boolean,                     -- للموديل المختار فقط
    is_selected     boolean       NOT NULL,
    PRIMARY KEY (series_name, series_date, model_name)
);

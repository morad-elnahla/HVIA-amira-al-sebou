-- =====================================================================
-- mart_s5.forecast_weekday_effects | أثر كل يوم من أيام الأسبوع (7 صفوف لكل سلسلة)
-- بيحسب إيه؟  لكل يوم أسبوع: عدد المرات اللي ظهر فيها، عدد الأيام الصفرية، المتوسط، وأثره.
-- ليه؟       مصدر رسم الأعمدة "Seasonality" في الواجهة. كل يوم ظهر 6 مرات بس (6 أسابيع).
-- مين بيملّيه؟ forecasting.py
-- =====================================================================
CREATE TABLE mart_s5.forecast_weekday_effects (
    series_name     text          NOT NULL,
    weekday_iso     int           NOT NULL,
    weekday_name_ar text          NOT NULL,
    sort_order      int           NOT NULL,       -- 1=السبت ... 7=الجمعة (ترتيب الأسبوع في مصر)
    n_days          int           NOT NULL,
    n_zero_days     int           NOT NULL,
    avg_value       numeric(14,2) NOT NULL,
    effect_value    numeric(14,2),
    PRIMARY KEY (series_name, weekday_iso)
);

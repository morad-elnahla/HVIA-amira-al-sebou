-- =====================================================================
-- mart_s5.forecast_components | مكونات السلسلة: Trend + Seasonality (أسبوعية) + Residual
-- بيحسب إيه؟  لكل يوم في التاريخ: الفعلي = الاتجاه (متوسط متحرك مركزي 7 أيام)
--            + أثر يوم الأسبوع + الباقي (Residual). أول وآخر 3 أيام من غير اتجاه (NULL).
-- ليه؟       عشان نشوف الشكل العام (نازل/طالع) وهل لأيام الأسبوع تأثير. بس 6 أسابيع =
--            موسمية أسبوعية "إرشادية" مش مؤكدة، ومفيش موسمية سنوية خالص.
-- مين بيملّيه؟ forecasting.py
-- =====================================================================
CREATE TABLE mart_s5.forecast_components (
    series_name    text          NOT NULL,
    series_date    date          NOT NULL,
    weekday_iso    int           NOT NULL,
    actual_value   numeric(14,2) NOT NULL,
    trend_value    numeric(14,2),            -- NULL على أطراف السلسلة
    weekday_effect numeric(14,2),            -- أثر يوم الأسبوع (موجب = أعلى من الاتجاه عادةً)
    residual_value numeric(14,2),            -- الباقي = actual - trend - weekday_effect
    PRIMARY KEY (series_name, series_date)
);

-- =====================================================================
-- mart_s5.forecast_daily_orders | عدد الأوردرات اليومية: الفعلي + التوقع + نطاق 95%
-- بيحسب إيه؟  نفس شكل forecast_daily_sales لكن القيمة = عدد الأوردرات (فواتير غير ملغاة).
-- ليه؟       سلسلة تانية للمقارنة والتوقع (الأوردرات أهدى من المبيعات لأن مفيهاش أوردر بـ 40,000).
-- مين بيملّيه؟ forecasting.py
-- =====================================================================
CREATE TABLE mart_s5.forecast_daily_orders (
    series_date    date          NOT NULL,
    point_type     text          NOT NULL CHECK (point_type IN ('actual','forecast')),
    value          numeric(12,2) NOT NULL,   -- عدد الأوردرات (التوقع كسري، الواجهة تقرّبه)
    lower_95       numeric(12,2),
    upper_95       numeric(12,2),
    model_name     text,
    is_future      boolean       NOT NULL,
    is_zero_filled boolean       NOT NULL,
    PRIMARY KEY (series_date, point_type)
);

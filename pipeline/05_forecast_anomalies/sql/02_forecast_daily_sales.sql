-- =====================================================================
-- mart_s5.forecast_daily_sales | رسم المبيعات اليومية: الفعلي + التوقع + نطاق 95%
-- بيحسب إيه؟  صف لكل يوم: point_type = actual (التاريخ، 44 يوم) أو forecast (14 يوم جاية).
--            في صفوف forecast بيبقى فيه lower_95 و upper_95 (حد أدنى وأعلى).
-- ليه؟       ده مصدر الرسم الرئيسي في الصفحة. الواجهة بتفصل التاريخ عن التوقع بعمود
--            point_type / is_future من غير ما تحسب حاجة.
-- مين بيملّيه؟ forecasting.py (الحساب في بايثون، والجدول بيتبني هنا).
-- =====================================================================
CREATE TABLE mart_s5.forecast_daily_sales (
    series_date    date          NOT NULL,
    point_type     text          NOT NULL CHECK (point_type IN ('actual','forecast')),
    value          numeric(14,2) NOT NULL,   -- الفعلي أو المتوقع (ج.م)
    lower_95       numeric(14,2),            -- حد أدنى 95% (forecast فقط)
    upper_95       numeric(14,2),            -- حد أعلى 95% (forecast فقط)
    model_name     text,                     -- الموديل اللي طلّع التوقع (forecast فقط)
    is_future      boolean       NOT NULL,   -- true = توقع (بعد آخر يوم في الداتا)
    is_zero_filled boolean       NOT NULL,   -- true = يوم مفيهوش فواتير واتحط صفر
    PRIMARY KEY (series_date, point_type)
);

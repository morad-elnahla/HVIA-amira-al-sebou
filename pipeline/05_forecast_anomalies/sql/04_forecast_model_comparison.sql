-- =====================================================================
-- mart_s5.forecast_model_comparison | مقارنة الموديلات بالأرقام (Backtest)
-- بيحسب إيه؟  لكل سلسلة ولكل موديل: MAPE و MAE و WAPE على آخر أسبوعين (اتدرّب على أول 30 يوم).
--            + MAE في اختبار "نافذة متحركة" كفحص تاني، وترتيب الموديلات، والموديل المختار.
-- ليه؟       نختار الموديل بالأرقام مش بالإحساس، ونوري للجنة إن الدقة ضعيفة لو هي فعلًا ضعيفة.
-- مين بيملّيه؟ forecasting.py
-- =====================================================================
CREATE TABLE mart_s5.forecast_model_comparison (
    series_name              text    NOT NULL,   -- daily_sales / daily_orders
    model_name               text    NOT NULL,   -- naive / moving_average_7 / exp_smoothing / weekday_average
    model_label_ar           text    NOT NULL,
    model_description_ar     text    NOT NULL,   -- شرح بسطرين
    train_days               int     NOT NULL,
    test_days                int     NOT NULL,
    test_start               date    NOT NULL,
    test_end                 date    NOT NULL,
    mape_pct                 numeric(10,2),      -- متوسط نسبة الخطأ، على الأيام اللي فيها مبيعات فقط
    mape_days                int,                -- عدد الأيام اللي دخلت في MAPE (الأيام الصفرية بتتشال)
    mae                      numeric(14,2) NOT NULL,   -- متوسط الخطأ المطلق (كل الأيام بما فيها الصفرية)
    wape_pct                 numeric(10,2),      -- مجموع الخطأ ÷ مجموع الفعلي
    rolling_mae              numeric(14,2),      -- MAE في فحص النافذة المتحركة (كل نقاط البدء)
    improvement_vs_naive_pct numeric(10,2),      -- تحسّن MAE عن Naive (سالب = أسوأ منه)
    rank_by_mae              int     NOT NULL,
    is_selected              boolean NOT NULL,
    PRIMARY KEY (series_name, model_name)
);

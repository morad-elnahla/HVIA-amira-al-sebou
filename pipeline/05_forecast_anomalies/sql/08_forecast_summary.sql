-- =====================================================================
-- mart_s5.forecast_summary | ملخص كل سلسلة (صف واحد لكل سلسلة): مصدر كروت الصفحة
-- بيحسب إيه؟  الموديل المختار ودقته (MAPE/MAE/WAPE)، نطاق الـ 95% وطريقته ونسبة تغطيته الفعلية،
--            إجمالي التوقع، اختبار الموسمية الأسبوعية، وكلمات التحذير الجاهزة.
-- ليه؟       الواجهة بتعرض الكروت من هنا من غير أي حساب، والتحذيرات مكتوبة جاهزة.
-- مين بيملّيه؟ forecasting.py
-- =====================================================================
CREATE TABLE mart_s5.forecast_summary (
    series_name               text PRIMARY KEY,
    series_label_ar           text    NOT NULL,
    unit_ar                   text    NOT NULL,
    history_start             date    NOT NULL,
    history_end               date    NOT NULL,
    history_days              int     NOT NULL,
    zero_days                 int     NOT NULL,
    total_actual              numeric(14,2) NOT NULL,
    train_days                int     NOT NULL,
    test_days                 int     NOT NULL,
    selected_model            text    NOT NULL,
    selected_model_label_ar   text    NOT NULL,
    selected_mape_pct         numeric(10,2),
    selected_mape_days        int,
    selected_mae              numeric(14,2) NOT NULL,
    selected_wape_pct         numeric(10,2),
    naive_mae                 numeric(14,2) NOT NULL,
    improvement_vs_naive_pct  numeric(10,2),
    accuracy_label_ar         text    NOT NULL,   -- ضعيفة / متوسطة / مقبولة (القاعدة في model_validation.md)
    interval_level_pct        int     NOT NULL,   -- 95
    interval_method_ar        text    NOT NULL,
    interval_errors_used      int     NOT NULL,   -- عدد أخطاء الـ Backtest اللي اتحسب منها النطاق
    interval_lower_offset     numeric(14,2) NOT NULL,   -- الحد الأدنى = التوقع + الرقم ده (سالب)
    interval_upper_offset     numeric(14,2) NOT NULL,
    backtest_covered_days     int     NOT NULL,   -- كام يوم اختبار وقع الفعلي جوه النطاق
    backtest_coverage_pct     numeric(10,2) NOT NULL,   -- نسبة التغطية الفعلية (المستهدف 95)
    forecast_start            date    NOT NULL,
    forecast_end              date    NOT NULL,
    forecast_horizon_days     int     NOT NULL,
    forecast_total            numeric(14,2) NOT NULL,   -- مجموع توقع الأيام الجاية
    last_period_actual_total  numeric(14,2) NOT NULL,   -- مجموع آخر نفس عدد الأيام فعلي (للمقارنة)
    forecast_vs_last_pct      numeric(10,2),
    seasonality_strength_pct  numeric(10,2),      -- نسبة تباين الباقي (بعد الاتجاه) اللي بيفسّرها يوم الأسبوع
    seasonality_p_value       numeric(10,4),      -- اختبار التبديل (permutation): قد إيه ممكن يكون صدفة (كل الأيام)
    seasonality_p_active_only numeric(10,4),      -- نفس الاختبار من غير الأيام الصفرية
    seasonality_verdict_ar    text    NOT NULL,
    horizon_reason_ar         text    NOT NULL
);

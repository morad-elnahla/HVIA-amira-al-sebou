-- يبني schema mart_s5 والجداول الفاضية + series_daily + feasibility + تنبيهات قواعد العمل.
-- بعده: forecasting.py ثم anomalies.py ثم build_final.sql
\set ON_ERROR_STOP on
\i 00_setup_mart_s5.sql
\i 01_series_daily.sql
\i 02_forecast_daily_sales.sql
\i 03_forecast_daily_orders.sql
\i 04_forecast_model_comparison.sql
\i 05_forecast_backtest_daily.sql
\i 06_forecast_components.sql
\i 07_forecast_weekday_effects.sql
\i 08_forecast_summary.sql
\i 09_forecast_feasibility.sql
\i 10_anomaly_alerts.sql

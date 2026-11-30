-- يبني كل جداول mart_s4 بالترتيب. التشغيل من فولدر sql:
--   psql -d amira -v ON_ERROR_STOP=1 -f build_all.sql
\i 00_setup_mart_schema.sql
\i 01_customer_rfm.sql
\i 02_rfm_thresholds.sql
\i 03_customer_segments_summary.sql
\i 04_repeat_purchase_summary.sql
\i 05_repeat_frequency_distribution.sql
\i 06_retention_cohorts.sql
\i 07_rfm_heatmap.sql
\i 08_segment_payment_methods.sql
\i 09_segment_top_products.sql
\i 10_customer_next_actions.sql
\i 11_treasury_reconciliation_detail.sql
\i 12_treasury_reconciliation_summary.sql
\i 13_treasury_match_placebo.sql
\i 14_treasury_position_scenarios.sql
\i 15_treasury_cash_movement_daily.sql
\i 16_treasury_possible_refunds.sql
\i 17_treasury_mismatches.sql
\i 18_treasury_report_summary.sql
\i 99_reconciliation_checks.sql

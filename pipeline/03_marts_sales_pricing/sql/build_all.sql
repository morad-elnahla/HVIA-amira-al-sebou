-- يبني كل جداول mart بالترتيب. التشغيل من فولدر sql:
--   psql -d amira -v ON_ERROR_STOP=1 -f build_all.sql
\i 00_setup_mart_schema.sql
\i 01_a1_invoices.sql
\i 02_a1_kpi_summary.sql
\i 03_a1_trend.sql
\i 04_a1_branch_summary.sql
\i 05_a1_rep_summary.sql
\i 06_a1_payment_methods.sql
\i 07_a1_payment_status.sql
\i 08_a1_customer_quality.sql
\i 09_a2_line_facts.sql
\i 10_a2_product_margin.sql
\i 11_a2_margin_bands.sql
\i 12_a2_cost_analysis.sql
\i 13_a2_whatif_products.sql
\i 14_a2_whatif_portfolio.sql
\i 15_a2_profit_trend.sql
\i 16_a2_unknown_profit_items.sql
\i 17_a2_kpi_summary.sql
\i 99_reconciliation_checks.sql

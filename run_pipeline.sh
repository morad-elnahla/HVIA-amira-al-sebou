#!/usr/bin/env bash
# =====================================================================
# run_pipeline.sh | الـ pipeline كله بأمر واحد:
#
#   data/raw (SQL الأصلي)
#     → 1) profile   فحص الداتا واكتشاف المشاكل            → reports/profiling/
#     → 2) clean     تنضيف بدون حذف + Repair Log + Lineage    → reports/cleaning/
#     → 3) marts     جداول App 1..5 (SQL + Python للتنبؤ والشذوذ)
#     → 4) checks    كل فحوصات المطابقة لازم تكون PASS
#     → 5) export    ملفات CSV → web/public/data/ (الموقع بيقراها)
#
# التشغيل:
#   bash run_pipeline.sh            # الـ pipeline بس
#   bash run_pipeline.sh --web      # + تثبيت الموقع واختباره وبناءه (محتاج Node.js 22.12+)
#
# محتاج: PostgreSQL 14+ و Python 3 و psycopg2 (بيتثبتوا تلقائي على Ubuntu/Debian لو مش موجودين).
# متغيّرات اختيارية: PGHOST PGPORT PGUSER PGPASSWORD PGDATABASE (الافتراضي: amira)
# =====================================================================
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=pipeline/lib/pg.sh
source "$ROOT/pipeline/lib/pg.sh"
PY="$(command -v python3 || command -v python)"   # على ويندوز (Git Bash) الاسم غالبًا python
RAW_SQL="$ROOT/data/raw/amira_training_original_invoices_fixed.sql"

step() { echo; echo "=== $* ==="; }

sql_dir() {                              # يشغّل ملف SQL من جوه فولدره (عشان \i النسبي)
    (cd "$ROOT/pipeline/$1/sql" && psql -v ON_ERROR_STOP=1 -q -f "$2" >/dev/null)
}

expect_zero() {                          # $1 = وصف الفحص ، $2 = استعلام لازم يرجّع 0
    local n; n="$(psql -Atc "$2")"
    if [ "$n" != "0" ]; then echo "FAIL  $1  ($n)"; exit 1; fi
    echo "PASS  $1"
}

step "0) setup: PostgreSQL + قاعدة فاضية ($PGDATABASE)"
install_deps; start_server; recreate_db

step "1) load: تحميل الداتا الأصلية في schema public"
psql -v ON_ERROR_STOP=1 -q -f "$RAW_SQL" >/dev/null
psql -Atc "SELECT count(*) || ' جدول، ' || (SELECT count(*) FROM public.invoices) || ' فاتورة، ' || (SELECT count(*) FROM public.products) || ' منتج' FROM information_schema.tables WHERE table_schema='public'"

step "2) profile: فحص الداتا (قراءة فقط)"
"$PY" "$ROOT/pipeline/01_profile/profile.py" "$RAW_SQL" | tail -n 3

step "3) clean: التنضيف (public ← clean + audit)"
"$PY" "$ROOT/pipeline/02_clean/clean.py" | tail -n 4

step "4) marts: App 1+2 (المبيعات والتسعير)"
sql_dir 03_marts_sales_pricing build_all.sql
step "5) marts: App 3+4 (العملاء والخزنة)"
sql_dir 04_marts_customers_treasury build_all.sql
step "6) marts: App 5 (التنبؤ والشذوذ: SQL ← Python ← SQL)"
sql_dir 05_forecast_anomalies build_structure.sql
"$PY" "$ROOT/pipeline/05_forecast_anomalies/forecasting.py" | tail -n 3
"$PY" "$ROOT/pipeline/05_forecast_anomalies/anomalies.py" | tail -n 3
sql_dir 05_forecast_anomalies build_final.sql

step "7) checks: كل الفحوصات لازم PASS"
expect_zero "clean  : audit.validation_results"           "SELECT count(*) FROM audit.validation_results WHERE status = 'FAIL'"
expect_zero "App 1+2: mart.reconciliation_checks"          "SELECT count(*) FROM mart.reconciliation_checks WHERE status <> 'PASS'"
expect_zero "App 3+4: mart_s4.reconciliation_checks"       "SELECT count(*) FROM mart_s4.reconciliation_checks WHERE status <> 'PASS'"
expect_zero "App 5  : mart_s5.app5_reconciliation_checks"  "SELECT count(*) FROM mart_s5.app5_reconciliation_checks WHERE status <> 'PASS'"

step "8) export: CSV → web/public/data"
"$PY" "$ROOT/pipeline/export_csv.py" | tail -n 3

if [ "${1:-}" = "--web" ]; then
    step "9) web: install + test + build"
    (cd "$ROOT/web" && npm ci --no-audit --no-fund && npm test && npm run build)
fi

echo; echo "تم. التقارير في reports/ والـ CSV في web/public/data/"

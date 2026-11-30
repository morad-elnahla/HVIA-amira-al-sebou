#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
clean.py - الخطوة 2 (Cleaning / ETL): بيشغّل كل حاجة بالترتيب في أمر واحد.

الترتيب:
  1) يتأكد إن PostgreSQL شغّال (ويشغّله لو واقف).
  2) 00_create_schemas.sql        -> clean و audit + نسخ الجداول
  3) بناء audit.arabic_text_map    -> بـ arabic_cleaner.py
  4) 01 ... 10 .sql                -> الإصلاحات ثم التحقق (كل ملف في Transaction: لو فشل بيرجّع كل حاجة)
  5) التقارير في reports/          -> repair_log.csv, validation_before_after.csv, cleaning_report.md, ...

الاستخدام (بيتشغّل تلقائي من run_pipeline.sh):
  export PGHOST=localhost PGUSER=postgres PGDATABASE=amira
  python3 pipeline/02_clean/clean.py
(القاعدة لازم تكون متحمّلة بالداتا الأصلية في schema اسمه public.)

قاعدة الكود: function واحدة لكل مهمة. مفيش Classes.
"""
import csv
import glob
import os
import subprocess
import sys
import time

import psycopg2
import psycopg2.extras

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import arabic_cleaner  # noqa: E402

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
ROOT_DIR = os.path.dirname(os.path.dirname(BASE_DIR))
SQL_DIR = os.path.join(BASE_DIR, "sql")
REPORTS_DIR = os.path.join(ROOT_DIR, "reports", "cleaning")

DB = dict(
    host=os.environ.get("PGHOST", "localhost"),
    port=os.environ.get("PGPORT", "5432"),
    user=os.environ.get("PGUSER", "postgres"),
    password=os.environ.get("PGPASSWORD", ""),
    dbname=os.environ.get("PGDATABASE", "amira"),
)

# الأعمدة العربي اللي بتتنضّف (جدول، عمود) - لازم تطابق ملفات 01 و07 و08
ARABIC_COLUMNS = [("customers", "name"), ("products", "name"), ("invoice_items", "product_name"),
                  ("sales_people", "name"), ("treasury_additions", "reason"), ("expenses", "reason")]

# معنى الأعمدة الجديدة في clean: (الجدول، العمود) -> (العمود المصدر، المعنى)
NEW_COLUMNS = {
    ("customers", "name_original"): ("name", "نسخة من الاسم الأصلي زي ما هو"),
    ("customers", "name_clean"): ("name", "الاسم بعد التنضيف (أ/إ/آ->ا، ى->ي، من غير تشكيل/تطويل/مسافات زايدة، أرقام 0-9). NULL لو الاسم فاضي/N/A"),
    ("customers", "name_normalized"): ("name", "مفتاح مطابقة: name_clean + lower + ة->ه. للمطابقة فقط، مش هوية العميل (الهوية = id)"),
    ("customers", "email_clean"): ("email", "الإيميل بعد التنضيف. NULL لكل القيم الوهمية (كلها وهمية حاليًا)"),
    ("customers", "notes_clean"): ("notes", "الملاحظات بعد التنضيف. NULL للفاضي/N/A"),
    ("customers", "phone_is_valid"): ("phone", "true لو الرقم موبايل مصري صالح. false لكل TEST/N-A/000 (كلهم false حاليًا). التليفون الأصلي في phone"),
    ("customer_addresses", "address_clean"): ("address", "العنوان بعد التنضيف. NULL للفاضي/N/A"),
    ("branches", "phone_clean"): ("phone", "تليفون الفرع. NULL لو '00' أو فاضي"),
    ("branches", "address_clean"): ("address", "عنوان الفرع. NULL لو فاضي"),
    ("products", "name_original"): ("name", "نسخة من اسم المنتج الأصلي"),
    ("products", "name_clean"): ("name", "اسم المنتج بعد التنضيف"),
    ("products", "name_normalized"): ("name", "مفتاح مطابقة لاسم المنتج"),
    ("products", "sale_price_original"): ("sale_price", "سعر البيع الأصلي قبل ما القيم الوهمية تتحوّل NULL"),
    ("products", "cost_price_original"): ("cost_price", "التكلفة الأصلية قبل ما القيم الوهمية تتحوّل NULL"),
    ("products", "price_is_placeholder"): ("sale_price, cost_price", "true لو سعر البيع أو التكلفة كانت قيمة وهمية (-10 أو 999999.99). السعر الوهمي نفسه بقى NULL"),
    ("products", "price_diverges_from_sales"): ("sale_price + invoice_items", "true لو سعر الكتالوج بعيد أكتر من 10 أضعاف عن سعر البيع الفعلي في بند فاتورة. سعر الفاتورة هو الحقيقة"),
    ("invoice_items", "product_name_original"): ("product_name", "نسخة من اسم البند الأصلي"),
    ("invoice_items", "product_name_clean"): ("product_name", "اسم البند بعد التنضيف"),
    ("invoice_items", "product_name_normalized"): ("product_name", "مفتاح مطابقة لاسم البند"),
    ("invoice_items", "cost_known"): ("unit_cost_price", "false لو التكلفة صفر (مجهولة، 324 بند يدوي). لا تحسب ربح للصفوف دي (استخدم view invoice_items_profit)"),
    ("invoices", "replaced_by_invoice_id"): ("invoices + payments", "للفاتورة الملغاة: رقم الفاتورة البديلة (نفس العميل والإجمالي). NULL لباقي الفواتير"),
    ("invoices", "replaces_invoice_id"): ("invoices + payments", "للفاتورة البديلة: رقم الفاتورة الملغاة اللي حلّت محلها"),
    ("payments", "is_duplicate_of_cancelled"): ("invoice_id, amount, paid_at", "true لو الدفعة على فاتورة ملغاة واتكررت بنفس المبلغ على البديلة (3 دفعات). view payments_effective بيستبعدها"),
    ("payments", "replacement_invoice_id"): ("invoices.replaced_by_invoice_id", "الفاتورة البديلة اللي اتكررت عليها الدفعة"),
    ("payments", "replacement_payment_id"): ("payments", "الدفعة المقابلة على الفاتورة البديلة"),
    ("treasury_additions", "reason_original"): ("reason", "نسخة من السبب الأصلي"),
    ("treasury_additions", "reason_clean"): ("reason", "السبب بعد التنضيف"),
    ("treasury_additions", "reason_normalized"): ("reason", "مفتاح مطابقة للسبب"),
    ("treasury_additions", "flag_outlier"): ("amount", "true لو المبلغ >= 999999 (3 صفوف بقيمة 1,000,000). المبلغ ما اتغيّرش"),
    ("treasury_additions", "flag_suspicious"): ("amount", "true لو المبلغ <= 0 (4 سالب + 7 صفر). المبلغ ما اتغيّرش"),
    ("treasury_additions", "flag_possible_double_count"): ("reason", "true لو السبب فيه باقي/تحصيل/سداد: احتمال متسجل كمان في payments. الحكم للمرحلة 4"),
    ("expenses", "reason_original"): ("reason", "نسخة من السبب الأصلي"),
    ("expenses", "reason_clean"): ("reason", "السبب بعد التنضيف"),
    ("expenses", "reason_normalized"): ("reason", "مفتاح مطابقة للسبب"),
    ("sales_people", "name_original"): ("name", "نسخة من الاسم الأصلي"),
    ("sales_people", "name_clean"): ("name", "الاسم بعد التنضيف"),
    ("sales_people", "name_normalized"): ("name", "مفتاح مطابقة للاسم"),
}

VIEWS = {
    "payments_effective": ("payments", "الدفعات من غير المكررة على الفواتير الملغاة. استخدمه لأي مجموع تحصيل"),
    "invoices_active": ("invoices", "الفواتير غير الملغاة (status <> CANCELLED). استخدمه للإيراد"),
    "invoice_items_profit": ("invoice_items + invoices", "البنود مع line_cost و line_profit (NULL لما cost_known = false)"),
    "treasury_flag_summary": ("treasury_additions", "ملخص الخزنة حسب العلامات (outlier / suspicious / possible_double_count)"),
}


# ---------------------------------------------------------------- تشغيل PostgreSQL والاتصال
def connect():
    return psycopg2.connect(**DB)


def ensure_postgres_running():
    """بيجرّب الاتصال، ولو فشل بيشغّل الكلاستر (pg_ctlcluster) ويستنّى."""
    for attempt in range(2):
        try:
            connect().close()
            return
        except psycopg2.OperationalError:
            if attempt == 0:
                print("PostgreSQL واقف، بشغّله...")
                subprocess.run(["pg_ctlcluster", "16", "main", "start"], check=False)
                time.sleep(3)
    connect().close()  # لو لسه مش شغّال هيرمي الخطأ بوضوح


def run_sql_file(path):
    """بيشغّل ملف SQL كامل (الملف نفسه فيه BEGIN/COMMIT). لو فشل بنرجّع ونوقّف."""
    conn = connect()
    conn.autocommit = True
    name = os.path.basename(path)
    try:
        with open(path, encoding="utf-8") as f:
            conn.cursor().execute(f.read())
        print(f"  تم: {name}")
    except psycopg2.Error as err:
        conn.cursor().execute("ROLLBACK")
        print(f"  فشل: {name}\n    {err}")
        raise SystemExit(1)
    finally:
        conn.close()


def query(sql, params=None):
    conn = connect()
    try:
        with conn.cursor(cursor_factory=psycopg2.extras.RealDictCursor) as cur:
            cur.execute(sql, params)
            return [dict(r) for r in cur.fetchall()]
    finally:
        conn.close()


# ---------------------------------------------------------------- الخطوة: ترجمة النصوص العربي
def build_arabic_text_map():
    """بيقرا القيم الفريدة من public (قراءة بس)، وينضّفها بـ arabic_cleaner، ويحمّلها في audit.arabic_text_map."""
    arabic_cleaner.selftest()
    conn = connect()
    try:
        cur = conn.cursor()
        rows = []
        for table, column in ARABIC_COLUMNS:
            cur.execute(f"SELECT DISTINCT {column} FROM public.{table} WHERE {column} IS NOT NULL")
            for (value,) in cur.fetchall():
                rows.append((table, column, value,
                             arabic_cleaner.clean_arabic_text(value),
                             arabic_cleaner.normalize_for_matching(value)))
        cur.execute("TRUNCATE audit.arabic_text_map")
        psycopg2.extras.execute_values(
            cur, "INSERT INTO audit.arabic_text_map (source_table, source_column, original_text, clean_text, normalized_text) VALUES %s", rows)
        conn.commit()
        print(f"  تم: audit.arabic_text_map ({len(rows)} قيمة فريدة)")
    finally:
        conn.close()


# ---------------------------------------------------------------- التقارير
def write_csv(path, rows, columns):
    with open(path, "w", newline="", encoding="utf-8-sig") as f:
        writer = csv.DictWriter(f, fieldnames=columns, extrasaction="ignore")
        writer.writeheader()
        writer.writerows(rows)


def export_repair_log():
    rows = query("SELECT * FROM audit.repair_log ORDER BY repair_id")
    cols = ["repair_id", "issue_id", "table_name", "column_name", "action", "rows_affected",
            "before_example", "after_example", "reason", "applied_at", "script_name"]
    write_csv(os.path.join(REPORTS_DIR, "repair_log.csv"), rows, cols)
    return rows


def export_validation():
    rows = query("""
        SELECT v.check_id, v.issue_id, s.issue_type, s.severity, c.status AS issue_status, v.table_name,
               v.description, v.before_value, v.after_value, v.expected_after, v.status, v.note
        FROM audit.validation_results v
        LEFT JOIN audit.stage1_issues s ON s.issue_id = v.issue_id
        LEFT JOIN audit.issue_coverage c ON c.issue_id = v.issue_id
        ORDER BY v.validation_id""")
    cols = ["check_id", "issue_id", "issue_type", "severity", "issue_status", "table_name", "description",
            "before_value", "after_value", "expected_after", "status", "note"]
    write_csv(os.path.join(REPORTS_DIR, "validation_before_after.csv"), rows, cols)
    return rows


def md_cell(text, limit=70):
    text = (text or "").replace("|", "/").replace("\n", " ")
    return text if len(text) <= limit else text[:limit - 1] + "…"


def num(value):
    if value is None:
        return "-"
    return f"{value:,.2f}" if value != int(value) else f"{int(value):,}"


def write_cleaning_report():
    status = {r["status"]: r["n"] for r in query("SELECT status, count(*) n FROM audit.validation_results GROUP BY 1")}
    cover = query("SELECT severity, status, count(*) n FROM audit.issue_coverage GROUP BY 1, 2 ORDER BY 1, 2")
    high = query("""SELECT count(*) FILTER (WHERE c.status = 'APPLIED') AS handled, count(*) AS total,
                           count(*) FILTER (WHERE c.status = 'APPLIED' AND EXISTS (SELECT 1 FROM audit.repair_log r WHERE r.issue_id = c.issue_id)) AS logged
                    FROM audit.issue_coverage c WHERE c.severity = 'High'""")[0]
    parity = query("SELECT count(*) FILTER (WHERE status = 'PASS') p, count(*) n FROM audit.validation_results WHERE check_id LIKE 'R-%'")[0]
    fingerprint = query("SELECT count(*) FILTER (WHERE status = 'PASS') p, count(*) n FROM audit.validation_results WHERE check_id LIKE 'P-%'")[0]
    originals = query("SELECT count(*) FILTER (WHERE status = 'PASS') p, count(*) n FROM audit.validation_results WHERE check_id LIKE 'O-%'")[0]
    formulas = query("SELECT count(*) FILTER (WHERE status = 'PASS') p, count(*) n FROM audit.validation_results WHERE check_id BETWEEN 'F12' AND 'F18'")[0]
    money = query("SELECT check_id, description, before_value, after_value, status FROM audit.validation_results WHERE check_id BETWEEN 'F01' AND 'F11' ORDER BY check_id")
    applied = query("""SELECT s.issue_id, s.severity, s.issue_type, r.table_name AS clean_table, r.column_name AS clean_column, c.script_name, r.action, r.rows_affected,
                              r.before_example, r.after_example, v.before_value, v.after_value, v.status
                       FROM audit.issue_coverage c
                       JOIN audit.stage1_issues s USING (issue_id)
                       JOIN audit.repair_log r USING (issue_id)
                       LEFT JOIN audit.validation_results v ON v.issue_id = s.issue_id AND v.check_id ~ '^[BI][0-9]'
                       WHERE c.status = 'APPLIED'
                       ORDER BY s.issue_id, r.repair_id""")
    out = []
    out.append("# تقرير التنضيف - المرحلة 2 (HVIA Task 04 - أميرة السبوع)\n")
    out.append("كل رقم هنا طالع من استعلام فعلي (audit.repair_log و audit.validation_results). الأصل في `public` ما اتلمسش، والنسخة النضيفة في `clean`.\n")

    out.append("## 1) معايير القبول\n")
    out.append("| المعيار | النتيجة |")
    out.append("|---------|---------|")
    out.append(f"| عدد الصفوف في clean = public لكل جدول (صفر حذف) | {parity['p']} من {parity['n']} جدول PASS |")
    out.append(f"| كل مشاكل High اتصلّحت/اتعلّمت وليها صف في repair_log | {high['logged']} من {high['total']} |")
    out.append(f"| فحوصات المرحلة 1 اتشغّلت تاني (قبل/بعد) | PASS: {status.get('PASS', 0)}، FAIL: {status.get('FAIL', 0)}، مشاكل متروكة (OPEN/NO_ACTION): {status.get('OPEN', 0) + status.get('NO_ACTION', 0)} |")
    out.append(f"| الحسابات المالية للفواتير سليمة (7 قواعد) | {formulas['p']} من {formulas['n']} PASS |")
    out.append(f"| public ما اتعدّلش (بصمة md5 قبل = بعد) | {fingerprint['p']} من {fingerprint['n']} جدول PASS |")
    out.append(f"| القيم الأصلية محفوظة في clean (بصمة الأعمدة الأصلية) | {originals['p']} من {originals['n']} فحص PASS |")
    out.append("")

    out.append("## 2) تغطية الـ 94 مشكلة من المرحلة 1\n")
    out.append("| الخطورة | APPLIED (اتصلّحت/اتعلّمت) | OPEN (محتاج قرار) | NO_ACTION (متوثّقة/لا تحتاج) |")
    out.append("|---------|----------------------------|--------------------|-------------------------------|")
    by = {}
    for r in cover:
        by.setdefault(r["severity"], {})[r["status"]] = r["n"]
    for sev in ("High", "Med", "Low"):
        d = by.get(sev, {})
        out.append(f"| {sev} | {d.get('APPLIED', 0)} | {d.get('OPEN', 0)} | {d.get('NO_ACTION', 0)} |")
    out.append("\nالمشاكل المفتوحة بالتفصيل في `open_issues.md`.\n")

    out.append("## 3) الأرقام المالية: قبل (public) وبعد (clean)\n")
    out.append("| الفحص | قبل | بعد | النتيجة |")
    out.append("|-------|-----|-----|---------|")
    for r in money:
        out.append(f"| {r['check_id']} {md_cell(r['description'], 90)} | {num(r['before_value'])} | {num(r['after_value'])} | {r['status']} |")
    out.append("")
    out.append("ملحوظة: مجموع `payments_effective` أقل من مجموع الدفعات بمقدار الدفعات المكررة على الفواتير الملغاة (5 و21 و39)، "
               "وهو يساوي بالظبط مجموع `paid_amount` للفواتير غير الملغاة (F11).\n")

    out.append("## 4) قبل/بعد لكل مشكلة اتصلّحت أو اتعلّمت\n")
    out.append("`before` = عدد صفوف المشكلة في public، `after` = عدد الصفوف اللي لسه من غير معالجة في clean (المتوقع 0).\n")
    out.append("| ISS | الخطورة | الجدول.العمود (في clean) | الإجراء | صفوف | before | after | النتيجة | مثال قبل -> بعد |")
    out.append("|-----|---------|----------------|---------|------|--------|-------|---------|------------------|")
    for r in applied:
        example = f"{md_cell(r['before_example'], 45)} -> {md_cell(r['after_example'], 45)}"
        out.append(f"| {r['issue_id']} | {r['severity']} | {r['clean_table']}.{r['clean_column']} | {r['action']} | {r['rows_affected']} | {num(r['before_value'])} | {num(r['after_value'])} | {r['status'] or '-'} | {example} |")
    out.append("")
    out.append("ملحوظات على الجدول: (1) ISS-072: عدد الصفوف = المنتجات المعلّمة، و before = البنود المتأثرة. "
               "(2) ISS-043 و ISS-044: المقصود إن ما يتغيّرش حاجة (قرار 1: ما ندمجش)، فـ before = after والنتيجة PASS/INFO معناها \"العملاء فاضلين زي ما هما\". "
               "(3) ISS-011 و ISS-080 ليهم سطرين: FLAG في الجدول و EXCLUDE_IN_VIEW في الـ view.\n")

    out.append("## 5) ملحوظات مهمة\n")
    distinct = query("SELECT after_value FROM audit.validation_results WHERE check_id = 'I02'")[0]
    customers_n = query("SELECT after_value FROM audit.validation_results WHERE check_id = 'F20'")[0]
    out.append(f"- العملاء ما اتدمجوش (قرار 1). عدد الأسماء الفريدة بعد التوحيد: {int(distinct['after_value'])} اسم فقط لـ {int(customers_n['after_value'])} عميل، "
               "يعني الاسم مش هوية. الهوية = `customers.id`.")
    out.append("- الخزنة: كل المبالغ زي الأصل (F09 = 3,214,982.42 بما فيها 1,000,000 × 3). العلامات فقط، والحكم للمرحلة 4.")
    out.append("- الفواتير والبنود: صفر فرق في أي مبلغ أو عميل أو مندوب أو حالة بين public و clean (تحقق في 05).")
    out.append("")
    with open(os.path.join(REPORTS_DIR, "cleaning_report.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(out))


def write_lineage():
    log = query("""SELECT r.issue_id, r.table_name, r.column_name, r.action, r.rows_affected, r.script_name
                   FROM audit.repair_log r ORDER BY r.table_name, r.script_name, r.issue_id""")
    out = []
    out.append("# Lineage: الجدول الأصل <- الإصلاح <- الجدول النضيف\n")
    out.append("## 1) الجداول\n")
    out.append("كل جدول في `clean` بيبدأ كنسخة كاملة من `public` (ملف 00)، وبعدين بنضيف أعمدة. الجداول اللي ما اتعدّلتش ليها نفس الأعمدة بالظبط.\n")
    out.append("| الجدول الأصل | الإصلاحات (ملفات) | الجدول النضيف |")
    out.append("|--------------|-------------------|----------------|")
    scripts = {}
    for r in log:
        scripts.setdefault(r["table_name"], set()).add(r["script_name"])
    tables = [r["table_name"] for r in query("SELECT table_name FROM information_schema.tables WHERE table_schema = 'clean' AND table_type = 'BASE TABLE' ORDER BY 1")]
    for t in tables:
        s = ", ".join(sorted(scripts.get(t, []))) or "(نسخة مطابقة فقط، 00)"
        out.append(f"| public.{t} | {s} | clean.{t} |")
    out.append("\n## 2) الأعمدة: عمود الأصل <- إجراء <- عمود النضيف\n")
    out.append("| الأصل (public) | issue | الإجراء | الملف | النضيف (clean) | صفوف |")
    out.append("|----------------|-------|---------|-------|-----------------|------|")
    for r in log:
        src = NEW_COLUMNS.get((r["table_name"], r["column_name"]), ("", ""))[0] or r["column_name"]
        if r["action"] == "NULLIFY" and r["table_name"] == "products":
            src = r["column_name"]
        out.append(f"| public.{r['table_name']}.{src} | {r['issue_id']} | {r['action']} | {r['script_name']} | clean.{r['table_name']}.{r['column_name']} | {r['rows_affected']} |")
    out.append("\n## 3) الـ Views (ملف 09)\n")
    out.append("| View | بتتبني من | الغرض |")
    out.append("|------|-----------|--------|")
    for v, (src, purpose) in VIEWS.items():
        out.append(f"| clean.{v} | clean.{src} | {purpose} |")
    out.append("\n## 4) طبقة التوثيق (audit)\n")
    out.append("- `audit.stage1_issues`: قايمة الـ 94 مشكلة من المرحلة 1 (مرجع issue_id).")
    out.append("- `audit.arabic_text_map`: كل قيمة نصية أصلية <- نضيفة <- مفتاح مطابقة (بيتبني من arabic_cleaner.py).")
    out.append("- `audit.repair_log`: كل تصليح مربوط بـ issue_id.")
    out.append("- `audit.validation_defs` و `audit.validation_results`: استعلامات التحقق ونتايجها.")
    out.append("- `audit.issue_coverage`: حالة كل مشكلة (APPLIED / OPEN / NO_ACTION).")
    out.append("- `audit.public_fingerprint`: بصمة public قبل وبعد.")
    with open(os.path.join(REPORTS_DIR, "lineage.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(out))


def write_data_dictionary():
    cols = query("""SELECT c.table_name, c.column_name, c.data_type, c.is_nullable, c.ordinal_position,
                           (p.column_name IS NULL) AS is_new
                    FROM information_schema.columns c
                    LEFT JOIN information_schema.columns p ON p.table_schema = 'public' AND p.table_name = c.table_name AND p.column_name = c.column_name
                    WHERE c.table_schema = 'clean' AND c.table_name IN (SELECT table_name FROM information_schema.tables WHERE table_schema = 'clean' AND table_type = 'BASE TABLE')
                    ORDER BY c.table_name, c.ordinal_position""")
    by_table = {}
    for c in cols:
        by_table.setdefault(c["table_name"], []).append(c)
    changed = [t for t, cs in by_table.items() if any(c["is_new"] for c in cs) or t == "products"]
    out = []
    out.append("# Data Dictionary - طبقة clean\n")
    out.append("الجداول في `clean` = جداول `public` + الأعمدة الجديدة المذكورة هنا. أي عمود مش مذكور كـ \"جديد\" معناه نفس العمود الأصلي بنفس القيم.\n")
    out.append("## الأعمدة الجديدة\n")
    out.append("| الجدول | العمود | النوع | بيتحسب من | المعنى |")
    out.append("|--------|--------|-------|-----------|--------|")
    missing = []
    for t in sorted(changed):
        for c in by_table[t]:
            if c["is_new"]:
                src, meaning = NEW_COLUMNS.get((t, c["column_name"]), ("-", "-"))
                if meaning == "-":
                    missing.append(f"{t}.{c['column_name']}")
                out.append(f"| {t} | **{c['column_name']}** | {c['data_type']} | {src} | {meaning} |")
    if missing:
        raise SystemExit("أعمدة جديدة من غير وصف في NEW_COLUMNS: " + ", ".join(missing))
    out.append("\n## أعمدة اتغيّرت قيمها (مش بس اتضافت)\n")
    out.append("| الجدول | العمود | التغيير |")
    out.append("|--------|--------|---------|")
    out.append("| products | sale_price | القيم الوهمية (-10 و999999.99) بقت NULL، والأصل في sale_price_original. العمود بقى يقبل NULL في clean بس |")
    out.append("| products | cost_price | نفس الكلام، والأصل في cost_price_original |")
    out.append("\n## Views\n")
    out.append("| View | المعنى |")
    out.append("|------|--------|")
    for v, (_, purpose) in VIEWS.items():
        out.append(f"| clean.{v} | {purpose} |")
    out.append("\n## الجداول الكاملة للجداول اللي اتعدّلت\n")
    for t in sorted(changed):
        out.append(f"### clean.{t}\n")
        out.append("| العمود | النوع | NULL؟ | جديد؟ |")
        out.append("|--------|-------|-------|-------|")
        for c in by_table[t]:
            out.append(f"| {c['column_name']} | {c['data_type']} | {c['is_nullable']} | {'نعم' if c['is_new'] else ''} |")
        out.append("")
    untouched = sorted(set(by_table) - set(changed))
    out.append("## جداول نسخة مطابقة للأصل (من غير أي عمود جديد)\n")
    out.append("، ".join(untouched) + "\n")
    with open(os.path.join(REPORTS_DIR, "data_dictionary.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(out))


def write_open_issues():
    openrows = query("""SELECT s.issue_id, s.severity, s.issue_type, s.table_name, s.column_name, s.rows_affected, c.note
                        FROM audit.issue_coverage c JOIN audit.stage1_issues s USING (issue_id)
                        WHERE c.status = 'OPEN' ORDER BY s.severity = 'High' DESC, s.severity = 'Med' DESC, s.issue_id""")
    pending = query("""SELECT s.issue_id, s.issue_type, c.note FROM audit.issue_coverage c JOIN audit.stage1_issues s USING (issue_id)
                       WHERE c.status = 'APPLIED' AND s.issue_type IN ('treasury_additions_look_like_collections', 'sentinel_values', 'negative_values', 'zero_values')
                         AND s.table_name = 'treasury_additions' ORDER BY s.issue_id""")
    out = []
    out.append("# المشاكل المفتوحة (محتاجة قرار)\n")
    out.append("دي المشاكل اللي ما اتطبّقش عليها تصليح لأنها خارج القرارات المعتمدة (البند 7: اسأل قبل التطبيق). الأصل ما اتلمسش.\n")
    out.append("## 1) مشاكل OPEN\n")
    out.append("| ISS | الخطورة | الفحص | الجدول.العمود | صفوف | ملاحظة |")
    out.append("|-----|---------|-------|----------------|------|--------|")
    for r in openrows:
        out.append(f"| {r['issue_id']} | {r['severity']} | {r['issue_type']} | {r['table_name']}.{r['column_name']} | {r['rows_affected']} | {md_cell(r['note'], 120)} |")
    out.append("\n## 2) الأسئلة المطلوب قرارك فيها\n")
    qs = [
        "**العملاء التجريبيين والفاضيين (ISS-005 و ISS-092):** نعلّم is_test ونستبعد فواتيرهم من الإيراد، ولا نسيبهم؟",
        "**المرتجعات المتسجلة كمصروفات (ISS-090):** نعيد تصنيفها كمرتجعات (expense_category = refund) من غير تغيير المبلغ؟",
        "**التصنيفات (ISS-007):** نبني تصنيف لكل منتج من كلمات الاسم؟ لو أيوه، قايمة التصنيفات منك.",
        "**منتجات سعرها صفر (ISS-009):** مين يسعّرها؟ لحد ما يتحدد بتفضل صفر في clean.",
        "**بنود من غير product_id (ISS-010):** نحاول نربطها بالمنتجات بمطابقة الاسم (مع درجة ثقة)؟ التكلفة معلّمة cost_known = false في كل الأحوال.",
        "**منتجات مكررة (ISS-047 و ISS-048) ومندوب مكرر (ISS-052):** ندمجهم بجدول mapping؟ المندوب 5 و6 \"أميره السبوع\" غالبًا نفس الشخص.",
        "**توحيد الإملاء (ISS-035..042):** اكليرك/اكليريك، شوكليت/شيكولات، شنطه/شنطة، سره/سرة: نوحّدها؟ حاليًا *_clean ما بيغيّرش ة/ه، و*_normalized بيوحّدهم.",
        "**أسماء إنجليزي (ISS-028 و ISS-029 و ISS-046):** جدول مطابقة يدوي إنجليزي -> عربي.",
        "**تكلفة أكبر من السعر (ISS-087 للبنود و ISS-088 للمنتجات):** نعلّمها loss_item/review_pricing؟",
        "**الكمية 1.001 (ISS-071):** غلط إدخال؟ نعلّمها فقط (الفاتورة هي الحقيقة).",
        "**customers.updated_at قبل created_at (ISS-089):** نعيد ضبط updated_at في clean؟ (مفيش أثر مالي).",
    ]
    for i, q in enumerate(qs, start=1):
        out.append(f"{i}. {q}")
    out.append("\n## 3) طُبّق علامة فقط، والحكم النهائي متروك للمرحلة 4\n")
    out.append("| ISS | الفحص | ملاحظة |")
    out.append("|-----|-------|--------|")
    for r in pending:
        out.append(f"| {r['issue_id']} | {r['issue_type']} | {md_cell(r['note'], 120)} |")
    out.append("\n- **الخزنة (flag_possible_double_count، 66 صف):** هل التحصيلات دي نفسها اللي في payments؟ لازم مصدر الحقيقة من صاحب المحل.")
    out.append("- **1,000,000 و -250 والأصفار في الخزنة:** معلّمة بس. هل تتستبعد من مجموع الخزنة؟")
    out.append("\n## 4) افتراضات اتاخدت في المرحلة دي\n")
    out.append("- \"الأرقام الهندية لعربية موحّدة\" فهمتها: ٠-٩ تتحوّل لـ 0-9 (الأرقام العربية الشائعة). لو قصدك العكس قولّي.")
    out.append("- `*_clean` بيوحّد أ/إ/آ->ا و ى->ي بس (حسب قرار 6)، وة->ه موجودة في `*_normalized` فقط (مفتاح مطابقة).")
    out.append("- الفواتير ما اتلمسّتش خالص (القرار 3): حتى `product_name` الأصلي في البنود فاضل، والاسم النضيف في `product_name_clean`.")
    out.append("- التصليحات الإضافية البسيطة (email_clean و notes_clean و address_clean و phone_clean للفروع): أعمدة جديدة فقط، والأصل محفوظ.")
    with open(os.path.join(REPORTS_DIR, "open_issues.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(out))


# ---------------------------------------------------------------- التشغيل
def main():
    os.makedirs(REPORTS_DIR, exist_ok=True)
    ensure_postgres_running()
    files = sorted(glob.glob(os.path.join(SQL_DIR, "[0-9][0-9]_*.sql")))
    print("1) إنشاء الطبقات")
    run_sql_file(files[0])
    print("2) تنضيف العربي (python)")
    build_arabic_text_map()
    print("3) الإصلاحات والتحقق")
    for path in files[1:]:
        run_sql_file(path)
    print("4) التقارير")
    export_repair_log()
    export_validation()
    write_cleaning_report()
    write_lineage()
    write_data_dictionary()
    write_open_issues()
    fails = query("SELECT count(*) n FROM audit.validation_results WHERE status = 'FAIL'")[0]["n"]
    print(f"\nخلص. فحوصات فاشلة: {fails}. التقارير في {REPORTS_DIR}")


if __name__ == "__main__":
    main()

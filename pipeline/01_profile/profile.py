#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
profile.py  -  الخطوة 1: Data Profiling (فحص فقط، من غير أي تعديل).

بيعمل إيه:
  1) بيتصل بقاعدة PostgreSQL بوضع "قراءة فقط" (read-only) عشان مفيش حاجة تتعدّل.
  2) بيشغّل كل فحص من ملفات sql/ (كل فحص = بلوك اسمه "-- @check اسم_الفحص").
  3) بيكتب في reports/profiling/:  issues_catalog.csv ، table_summary.csv ، data_quality_report.md ، schema_map.md

الاستخدام:
  export PGHOST=localhost PGUSER=postgres PGPASSWORD=postgres PGDATABASE=amira
  python3 pipeline/01_profile/profile.py [مسار_ملف_SQL_الأصلي]      # المسار اختياري (لمقارنة عدد الصفوف بملف الاستيراد)

القاعدة: function واحدة لكل فحص، واسمها check_<اسم الفحص>. مفيش Classes.
"""
import csv
import os
import re
import sys
from datetime import datetime

import psycopg2
import psycopg2.extras

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
ROOT_DIR = os.path.dirname(os.path.dirname(BASE_DIR))
SQL_DIR = os.path.join(BASE_DIR, "sql")
REPORTS_DIR = os.path.join(ROOT_DIR, "reports", "profiling")

# ---------------------------------------------------------------- حالة التشغيل (قوايم بسيطة)
issues = []          # كل مشكلة: dict (بيتحوّل لـ issues_catalog.csv)
clean_checks = []    # فحوصات طلعت سليمة (rows_affected = 0)
results = {}         # نتائج فحوصات متعددة الصفوف (جرد الجداول، الأرقام المرجعية...)
conn = None

PRIORITY_TABLES = ["invoices", "invoice_items", "payments", "products", "customers",
                   "sales_people", "expenses", "treasury_additions"]
SEV_ORDER = {"High": 0, "Med": 1, "Low": 2}
DIMENSIONS = ["Completeness", "Validity", "Uniqueness", "Consistency"]

# الأعمدة "الأساسية" اللي بنحسب عليها نسبة القيم الفاضية/الوهمية في table_summary.csv
KEY_COLUMNS = {
    "invoices": ["number"], "invoice_items": ["product_name"], "payments": ["receipt_number", "method"],
    "products": ["sku", "name"], "customers": ["name", "phone", "email"], "sales_people": ["name", "phone"],
    "expenses": ["reason"], "treasury_additions": ["reason"],
}


# ---------------------------------------------------------------- أدوات مساعدة
def connect():
    """اتصال read-only: أي محاولة تعديل هتفشل."""
    c = psycopg2.connect(
        host=os.environ.get("PGHOST", "localhost"),
        port=os.environ.get("PGPORT", "5432"),
        user=os.environ.get("PGUSER", "postgres"),
        password=os.environ.get("PGPASSWORD", ""),
        dbname=os.environ.get("PGDATABASE", "amira"),
    )
    c.set_session(readonly=True, autocommit=True)
    return c


def load_check(sql_file, check_name):
    """بيرجّع نص الاستعلام بتاع فحص معين من ملف SQL."""
    with open(os.path.join(SQL_DIR, sql_file), encoding="utf-8") as f:
        text = f.read()
    parts = re.split(r"^-- @check (\w+)[ \t]*$", text, flags=re.MULTILINE)
    # parts = [مقدمة, اسم1, نص1, اسم2, نص2, ...]
    for i in range(1, len(parts), 2):
        if parts[i] == check_name:
            return parts[i + 1].strip()
    raise KeyError(f"الفحص {check_name} مش موجود في {sql_file}")


def run_check(sql_file, check_name):
    """بيشغّل الفحص ويرجّع صفوف على شكل list of dict."""
    sql = load_check(sql_file, check_name)
    with conn.cursor(cursor_factory=psycopg2.extras.RealDictCursor) as cur:
        cur.execute(sql)
        return [dict(r) for r in cur.fetchall()]


def add_issue(table, column, issue_type, severity, dimension, rows_affected, example, fix, risk):
    issues.append({
        "table": table, "column": column, "issue_type": issue_type, "severity": severity,
        "dimension": dimension, "rows_affected": int(rows_affected),
        "example_values": (example or "").replace("\n", " "),
        "proposed_fix": fix, "risk_if_fixed_wrong": risk,
    })


def run_and_add(sql_file, check_name, severity, dimension, fix, risk, severity_by_table=None):
    """بيشغّل فحص بيرجّع (table_name, column_name, rows_affected, example_values).
    الصف اللي rows_affected فيه > 0 بيتسجّل كمشكلة، والباقي بيتسجّل كـ "سليم"."""
    rows = run_check(sql_file, check_name)
    if not rows:  # الاستعلام ما رجّعش ولا صف = مفيش أي قيمة مخالفة في كل الأعمدة المفحوصة
        clean_checks.append({"table": "كل الأعمدة المفحوصة", "column": "-", "check": check_name, "dimension": dimension})
    for r in rows:
        sev = (severity_by_table or {}).get(r["table_name"], severity)
        if r["rows_affected"] and r["rows_affected"] > 0:
            add_issue(r["table_name"], r["column_name"], check_name, sev, dimension,
                      r["rows_affected"], r["example_values"], fix, risk)
        else:
            clean_checks.append({"table": r["table_name"], "column": r["column_name"],
                                 "check": check_name, "dimension": dimension})
    return rows


HIST = "HIGH RISK (فاتورة/بيانات مالية تاريخية): "


# ================================================================ 01 - جرد الجداول
def check_table_row_counts():
    results["table_counts"] = {r["table_name"]: r["row_count"] for r in run_check("01_table_inventory.sql", "table_row_counts")}
    results["column_counts"] = {r["table_name"]: r["column_count"] for r in run_check("01_table_inventory.sql", "table_columns_count")}
    results["fks"] = run_check("01_table_inventory.sql", "declared_foreign_keys")
    results["pks"] = {r["table_name"]: r["pk_column"] for r in run_check("01_table_inventory.sql", "primary_keys")}


def check_row_counts_match_file(sql_path):
    """بيعدّ صفوف كل COPY في ملف الاستيراد ويقارنها بالقاعدة."""
    results["file_counts"] = {}
    if not sql_path or not os.path.isfile(sql_path):
        results["file_check"] = "ملف الـ SQL الأصلي مش متاح، فمقارنة الأعداد مع الملف اتخطّت."
        return
    current = None
    with open(sql_path, encoding="utf-8") as f:
        for line in f:
            m = re.match(r"COPY public\.(\w+) ", line)
            if m:
                current = m.group(1)
                results["file_counts"][current] = 0
            elif current:
                if line.startswith("\\."):
                    current = None
                else:
                    results["file_counts"][current] += 1
    mismatches = [t for t, n in results["file_counts"].items() if results["table_counts"].get(t) != n]
    if mismatches:
        results["file_check"] = "عدم تطابق في: " + ", ".join(mismatches)
    else:
        results["file_check"] = (f"تطابق كامل: {len(results['file_counts'])} جدول، "
                                 f"{sum(results['file_counts'].values())} صف في الملف = نفسها في القاعدة.")


def check_control_totals():
    results["control_totals"] = {r["metric"]: r["value"] for r in run_check("01_table_inventory.sql", "control_totals")}


def check_empty_tables_data_locations():
    results["empty_tables"] = run_check("01_table_inventory.sql", "empty_tables_data_locations")


# ================================================================ 02 - ناقص ووهمي
F02 = "02_nulls_and_placeholders.sql"


def check_placeholder_scan():
    results["placeholder_scan"] = run_check(F02, "placeholder_scan")


def check_customers_blank_or_na_name():
    run_and_add(F02, "customers_blank_or_na_name", "Med", "Completeness",
                "نسيب القيمة الأصلية، ونعمل name_clean = 'عميل غير معروف' (أو NULL). ما نمسحش العميل لأن عليه فواتير.",
                "لو اتمسح العميل الفاتورة تفقد ارتباطها وبيضيع إيراد من تقارير العملاء.")


def check_customers_phone_placeholder():
    run_and_add(F02, "customers_phone_placeholder", "High", "Validity",
                "ننقل القيمة الأصلية لـ phone_raw ونعمل phone_clean = NULL لأي قيمة مش رقم موبايل مصري. مفيش رقم صالح نصلّحه؛ الأرقام تدريبية.",
                "لو اتعاملت TEST-010-00001 كرقم حقيقي هتدمج عملاء مختلفين. ولو مسحنا الأصل بنضيّع أثر التدقيق.")


def check_customers_email_placeholder():
    run_and_add(F02, "customers_email_placeholder", "Med", "Completeness",
                "email_clean = NULL لكل القيم الوهمية (N/A, NULL, invalid_email, email?, @example.invalid) مع الاحتفاظ بالأصل.",
                "منخفض: الإيميلات كلها غير صالحة أصلاً، فمفيش معلومة بتضيع.")


def check_customers_notes_placeholder():
    run_and_add(F02, "customers_notes_placeholder", "Low", "Completeness",
                "نحوّل الفاضي والمسافة الواحدة و N/A إلى NULL موحّد في notes_clean.",
                "منخفض.")


def check_customers_test_names():
    run_and_add(F02, "customers_test_names", "Med", "Validity",
                "نعلّم العميل is_test = true في عمود جديد؛ ما نمسحش ولا نستبعد فواتيره قبل ما صاحب المحل يأكّد.",
                HIST + "العملاء دول مربوطين بفواتير؛ مسحهم يكسر الربط ويغيّر الإجماليات.")


def check_customer_addresses_placeholder():
    run_and_add(F02, "customer_addresses_placeholder", "Low", "Completeness",
                "address_clean = NULL للفاضي و N/A.", "منخفض.")


def check_products_missing_category():
    run_and_add(F02, "products_missing_category", "Med", "Completeness",
                "التصنيف مش موجود في الداتا. نبني تصنيف من كلمات اسم المنتج (شنطه، بوكس، سبحه...) في مرحلة التنضيف، بعد موافقتك على قايمة التصنيفات.",
                "تصنيف غلط بيشوّه تقارير المبيعات حسب الفئة.")


def check_products_missing_image():
    run_and_add(F02, "products_missing_image", "Low", "Completeness",
                "مفيش إصلاح (مفيش مصدر للصور). نسيبها NULL.", "منخفض.")


def check_products_zero_price_and_cost():
    run_and_add(F02, "products_zero_price_and_cost", "Med", "Validity",
                "نعلّمها needs_pricing = true. ما نحطش سعر متوسط أو تخمين.",
                "تخمين السعر بيعمل ربح وهمي. الفواتير التاريخية فيها سعر البيع الفعلي.")


def check_invoice_items_without_product_link():
    run_and_add(F02, "invoice_items_without_product_link", "Med", "Completeness",
                "نحاول نربطها بالمنتج بمطابقة الاسم الموحّد ونسجّل درجة الثقة. اللي ما اتطابقش يفضل manual.",
                HIST + "ربط بند بمنتج غلط بيغيّر تحليل الأكتر مبيعًا؛ لا نغيّر product_name الأصلي.")


def check_invoice_items_zero_cost():
    run_and_add(F02, "invoice_items_zero_cost", "High", "Completeness",
                "ما نخمّنش تكلفة. نعلّم unit_cost_known = false ونحسب الربح للبنود معروفة التكلفة بس، أو نطلب التكاليف من صاحب المحل.",
                HIST + "حط تكلفة تقديرية بيخلق ربح وهمي في الفواتير القديمة.")


def check_invoice_items_zero_price():
    run_and_add(F02, "invoice_items_zero_price", "Med", "Validity",
                "نفرّق بين هدية مقصودة (سعر 0) وخطأ، بعد تأكيدك. نعلّم is_gift فقط.",
                HIST + "البند سعره في الفاتورة صفر فعلاً؛ تعديله بيغيّر إجمالي الفاتورة.")


def check_sales_people_missing_phone():
    run_and_add(F02, "sales_people_missing_phone", "Low", "Completeness",
                "مفيش إصلاح. نسيبها NULL.", "منخفض.")


def check_branches_placeholder_contact():
    run_and_add(F02, "branches_placeholder_contact", "Low", "Completeness",
                "phone_clean = NULL للقيمة '00'، والعنوان الفاضي NULL.", "منخفض.")


def check_payments_expenses_treasury_blank_notes():
    run_and_add(F02, "payments_expenses_treasury_blank_notes", "Low", "Completeness",
                "ملاحظات اختيارية؛ نسيبها NULL. ما نحاولش نملّيها.", "منخفض.")


# ================================================================ 03 - النص العربي
F03 = "03_arabic_text.sql"


def check_arabic_extra_spaces():
    run_and_add(F03, "arabic_extra_spaces", "Med", "Consistency",
                "trim + دمج المسافات المتكررة في نسخة *_clean (الأصل يفضل زي ما هو).",
                "منخفض. ما نغيّرش اسم المنتج الأصلي في بنود الفواتير.")


def check_arabic_tashkeel_tatweel():
    run_and_add(F03, "arabic_tashkeel_tatweel", "Low", "Consistency",
                "شيل التشكيل والتطويل في *_clean.", "منخفض.")


def check_arabic_indic_digits():
    run_and_add(F03, "arabic_indic_digits", "Low", "Consistency",
                "تحويل الأرقام الهندية (٠-٩) لأرقام إنجليزية في *_clean.",
                "منخفض. لازم نتأكد إن التحويل مش بيغيّر معنى تواريخ مكتوبة في الأسباب (مثلاً ٢٩/١٠).")


def check_mixed_arabic_latin():
    run_and_add(F03, "mixed_arabic_latin", "Low", "Consistency",
                "نسيبها (غالبًا ألوان/أسماء بالإنجليزي زي 'its girl'). مجرد علامة على الاختلاط.",
                "منخفض. ترجمتها أو تعريبها بتغيّر الاسم التجاري.")


def check_latin_only_values():
    run_and_add(F03, "latin_only_values", "Med", "Consistency",
                "نبني جدول مطابقة (mapping) يدوي: اسم إنجليزي -> الاسم العربي، ونعتمده قبل الدمج. المندوبين (Tony, Nour...) أسماء أصلية وليها مقابل عربي في ملاحظات الإلغاء (توني، نور).",
                "الترجمة الآلية للأسماء بتغلط؛ دمج عملاء على أساسها خطر.",
                severity_by_table={"sales_people": "Low"})


def check_orthography_variant_groups():
    run_and_add(F03, "orthography_variant_groups", "Med", "Consistency",
                "نبني مفتاح موحّد (name_norm): أ/إ/آ->ا، ى->ي، ة->ه، شيل التشكيل والتطويل، توحيد المسافات. نستخدمه للمطابقة والدمج ونسيب الأصل.",
                "توحيد ة/ه و ى/ي بيدمج كلمات مختلفة أحيانًا. المفتاح الموحّد للمطابقة بس، مش لاستبدال العرض.")


def check_common_word_spelling_split():
    run_and_add(F03, "common_word_spelling_split", "Low", "Consistency",
                "قرار منك: هل نوحّد الإملاء (اكليرك/اكليريك، شوكليت/شيكولات) في النسخة النظيفة؟",
                "منخفض.")


# ================================================================ 04 - التكرارات
F04 = "04_duplicates.sql"


def check_duplicate_customers_exact_name():
    run_and_add(F04, "duplicate_customers_exact_name", "High", "Uniqueness",
                "التوصية: ما ندمجش. الأسماء مجهّلة (حسب README) ومسحوبة من قايمة صغيرة، والتليفونات وهمية، فالاسم مش هوية. الهوية الفعلية = customers.id. القرار النهائي ليك (سؤال مفتوح).",
                HIST + "دمج عملاء مختلفين بنفس الاسم بيخلط سجل الفواتير والإيراد لكل عميل.")


def check_duplicate_customers_normalized_name():
    run_and_add(F04, "duplicate_customers_normalized_name", "High", "Uniqueness",
                "نفس التوصية: عدد الأسماء الفريدة بعد التوحيد أقل بكتير من عدد العملاء (انظر المثال)، فالدمج بالاسم هيطوي مئات العملاء في عشرات. لو اتقرر الدمج نعمل customer_map (id قديم -> id موحّد) ونسيب الجدول الأصلي.",
                HIST + "الدمج الخاطئ يضيّع تاريخ شراء العميل.")


def check_duplicate_customers_phone_digits():
    run_and_add(F04, "duplicate_customers_phone_digits", "Med", "Uniqueness",
                "أرقام تدريبية بصيغ مختلفة (TEST-010-0000x)؛ ما تتستخدمش كمفتاح دمج.",
                "الدمج بالرقم الوهمي بيدمج أشخاص مختلفين.")


def check_duplicate_customers_cross_script():
    run_and_add(F04, "duplicate_customers_cross_script", "Med", "Uniqueness",
                "جدول مطابقة يدوي (إنجليزي -> عربي) بعد مراجعتك.",
                "المطابقة الآلية بتغلط.")


def check_duplicate_products_exact_name():
    run_and_add(F04, "duplicate_products_exact_name", "Med", "Uniqueness",
                "نختار المنتج النشط ونعلّم التاني duplicate_of. ما نمسحش لو عليه بنود فواتير.",
                HIST + "بنود الفواتير مربوطة بـ product_id؛ المسح بيكسر الربط.")


def check_duplicate_products_normalized_name():
    run_and_add(F04, "duplicate_products_normalized_name", "Med", "Uniqueness",
                "نفس الأعلى مع المفتاح الموحّد (ة/ه، الهمزات).",
                HIST + "دمج منتجين بسعرين مختلفين بيغيّر تحليل الأسعار.")


def check_duplicate_invoice_numbers():
    run_and_add(F04, "duplicate_invoice_numbers", "High", "Uniqueness", "-", "-")


def check_duplicate_receipt_numbers():
    run_and_add(F04, "duplicate_receipt_numbers", "High", "Uniqueness", "-", "-")


def check_duplicate_product_sku():
    run_and_add(F04, "duplicate_product_sku", "High", "Uniqueness", "-", "-")


def check_duplicate_invoice_item_rows():
    run_and_add(F04, "duplicate_invoice_item_rows", "Low", "Uniqueness",
                "مراجعة يدوية: ممكن بند متكرر مقصود (قطعتين بنفس السعر في سطرين). ما نمسحش آليًا.",
                HIST + "المسح بيغيّر إجمالي الفاتورة.")


def check_repeated_payments_same_invoice_amount():
    run_and_add(F04, "repeated_payments_same_invoice_amount", "Low", "Uniqueness",
                "ما نمسحش. الفاصل الزمني بالأيام معناه أقساط حقيقية مش تكرار.",
                HIST + "مسح دفعة بيغيّر المدفوع والمتبقي.")


def check_near_identical_invoices_same_customer():
    run_and_add(F04, "near_identical_invoices_same_customer", "Low", "Uniqueness",
                "نسيبها: فاتورة اتلغت واتعملت من جديد (واحدة منهم CANCELLED). نوثّقها بس.",
                HIST + "مسح الفاتورة الملغية بيضيع سجل الإلغاء.")


def check_duplicate_sales_people():
    run_and_add(F04, "duplicate_sales_people", "Med", "Uniqueness",
                "نعمل salesperson_map: المندوب 'أميره السبوع' (الفرع 2 مؤرشف) -> الفرع 1. ما نمسحش.",
                HIST + "الفواتير مربوطة بـ sales_person_id؛ تغييره بيغيّر أداء المندوبين.")


# ================================================================ 05 - القيم الشاذة
F05 = "05_outliers.sql"


def check_negative_values():
    run_and_add(F05, "negative_values", "High", "Validity",
                "القيمة -10 وهمية (placeholder). نخليها NULL في *_clean ونعلّم الصف price_unknown. ما نحطش 0.",
                "تحويلها 0 أو متوسط بيعمل ربح/خسارة وهمية.")


def check_zero_values():
    run_and_add(F05, "zero_values", "Med", "Validity",
                "نفرّق صفر مقصود (رصيد أول المدة، هدية) عن صفر ناقص. نراجع كل حالة.",
                HIST + "تعديل مبلغ صفر في الخزنة/الدفعات بيغيّر الأرصدة.")


def check_sentinel_values():
    run_and_add(F05, "sentinel_values", "High", "Validity",
                "القيم 999999.99 و 1,000,000 مش حقيقية. نخليها NULL في *_clean ونعلّم الصف، ونستبعدها من أي مجموع لحد ما صاحب المحل يأكّد.",
                HIST + "لو اتحسبت في مجموع الخزنة بتضخّم الرقم بالملايين.")


def check_iqr_outliers():
    run_and_add(F05, "iqr_outliers", "Low", "Validity",
                "مرشّحة للمراجعة بس، مش أخطاء: طلبيات الجملة (كميات 100-400) سليمة. نراجعها يدوي ونسيبها.",
                HIST + "مسح أو تعديل طلبية جملة حقيقية بيضيّع إيراد.")


def check_fractional_quantities():
    run_and_add(F05, "fractional_quantities", "Low", "Validity",
                "الكسور المنطقية (حمص 3.5 كيلو) تفضل. الكمية 1.001 غريبة؛ نراجعها مع صاحب المحل.",
                HIST + "الكمية 1.001 × 720 = 720.72 داخلة في إجمالي الفاتورة.")


def check_product_catalog_price_vs_sold_price():
    run_and_add(F05, "product_catalog_price_vs_sold_price", "High", "Consistency",
                "فرق أكبر من 10 أضعاف بين الكتالوج وسعر البيع. ملف الـ SQL نفسه بيقول إن أسعار الكتالوج اتعدّلت والفواتير أصلية، فنعتمد سعر الفاتورة ونعلّم سعر الكتالوج suspect. (مثال 413: كتالوج 102750 مقابل بيع 685).",
                HIST + "ما نغيّرش سعر البند في الفاتورة بسعر الكتالوج الغريب.")


# ================================================================ 06 - العلاقات
F06 = "06_foreign_keys.sql"


def check_declared_fk_orphans():
    run_and_add(F06, "declared_fk_orphans", "High", "Consistency",
                "نربط اليتيم بقيمة 'Unknown' أو نراجع المصدر.",
                HIST + "مسح اليتيم بيكسر الأرقام.")


def check_invoice_item_name_vs_catalog_name():
    run_and_add(F06, "invoice_item_name_vs_catalog_name", "Med", "Consistency",
                "نراجع الربط: ممكن البند اتربط بالمنتج الغلط. نعتمد اسم البند في الفاتورة.",
                HIST + "ما نغيّرش product_name أو product_id في الفاتورة من غير تأكيد.")


def check_invoice_item_price_vs_catalog_price():
    run_and_add(F06, "invoice_item_price_vs_catalog_price", "Low", "Consistency",
                "متوقع: الداتا تدريبية والكتالوج اتعدّل. نعتمد سعر الفاتورة كحقيقة تاريخية، ونتجاهل سعر الكتالوج في التحليل.",
                HIST + "استبدال سعر الفاتورة بسعر الكتالوج يغيّر كل الإيرادات.")


def check_manual_flag_vs_product_link():
    run_and_add(F06, "manual_flag_vs_product_link", "Low", "Consistency",
                "نوثّق المعنى: manual_product = true معناه إن البند اتكتب يدوي، حتى لو اتربط بمنتج بعدين (matched). نسيبه.",
                "منخفض.")


def check_invoice_id_gaps():
    run_and_add(F06, "invoice_id_gaps", "Low", "Consistency",
                "نوثّق الفجوات (فواتير اتمسحت أو أرقام اتحرقت). ما نملّيهاش.",
                HIST + "اختلاق فواتير ناقصة ممنوع.")


def check_salesperson_branch_vs_invoice_branch():
    run_and_add(F06, "salesperson_branch_vs_invoice_branch", "Med", "Consistency", "نراجع الفروع.", HIST + "تعديل الفرع بيغيّر تقارير الفروع.")


def check_links_to_archived_or_inactive_records():
    run_and_add(F06, "links_to_archived_or_inactive_records", "Low", "Consistency",
                "طبيعي (مؤرشف بعد الاستخدام). نوثّقه بس.", "منخفض.")


# ================================================================ 07 - قواعد العمل
F07 = "07_business_rules.sql"


def check_invoice_total_formula():
    run_and_add(F07, "invoice_total_formula", "High", "Consistency", "نراجع فاتورة فاتورة.", HIST + "إعادة حساب الإجمالي بتغيّر الإيراد.")


def check_invoice_subtotal_vs_items_sum():
    run_and_add(F07, "invoice_subtotal_vs_items_sum", "High", "Consistency", "نراجع فاتورة فاتورة.", HIST + "إعادة حساب subtotal بتغيّر الإيراد.")


def check_invoice_line_total_formula():
    run_and_add(F07, "invoice_line_total_formula", "High", "Consistency", "نراجع بند بند.", HIST + "تعديل line_total بيغيّر الإيراد.")


def check_invoice_paid_vs_payments_sum():
    run_and_add(F07, "invoice_paid_vs_payments_sum", "High", "Consistency", "نراجع فاتورة فاتورة.", HIST + "تعديل المدفوع بيغيّر الخزنة.")


def check_invoice_paid_greater_than_total():
    run_and_add(F07, "invoice_paid_greater_than_total", "High", "Consistency", "نراجع.", HIST + "تعديل المدفوع بيغيّر الخزنة.")


def check_invoice_remaining_formula():
    run_and_add(F07, "invoice_remaining_formula", "High", "Consistency", "نراجع.", HIST + "تعديل المتبقي بيغيّر الديون.")


def check_payment_status_vs_amounts():
    run_and_add(F07, "payment_status_vs_amounts", "Med", "Consistency",
                "نحسب payment_status_clean من المبالغ.", HIST + "تغيير الحالة بيغيّر تقارير الديون.")


def check_cancelled_invoices_with_payments():
    run_and_add(F07, "cancelled_invoices_with_payments", "High", "Consistency",
                "الفواتير دي ليها فاتورة بديلة بنفس العميل والإجمالي (انظر الفحص اللي بعده)، فالأرجح مش مرتجع. قرار منك: الدفعة على الملغي تتعدّ ولا لأ. ما نغيّرش paid_amount.",
                HIST + "تجاهلها بيضخّم أو يقلّل الخزنة بالمبلغ ده.")


def check_cancelled_invoice_payments_repeated_on_replacement():
    run_and_add(F07, "cancelled_invoice_payments_repeated_on_replacement", "High", "Consistency",
                "نعلّم دفعة الفاتورة الملغاة double_counted_candidate. قرار منك: نستبعدها من مجموع الدفعات والخزنة؟ ما نمسحش.",
                HIST + "لو اتحسبت الدفعتين الخزنة متضخّمة بالمبلغ ده، ولو اتشالت الدفعة الخطأ الفاتورة البديلة تظهر ناقصة.")


def check_invoice_status_vs_payment_status():
    run_and_add(F07, "invoice_status_vs_payment_status", "Med", "Consistency",
                "عمود status مش بيتحدّث (NEW حتى بعد الدفع). نعتمد payment_status كحالة السداد، و status فقط لمعرفة الإلغاء.",
                "منخفض لو اعتمدنا payment_status؛ خطر لو فسّرنا NEW على إنها 'لسه ما اتدفعتش'.")


def check_constant_or_unused_invoice_columns():
    run_and_add(F07, "constant_or_unused_invoice_columns", "Low", "Completeness",
                "أعمدة بلا معلومة. نتجاهلها في التحليل.", "منخفض.")


def check_items_cost_greater_than_price():
    run_and_add(F07, "items_cost_greater_than_price", "Med", "Consistency",
                "نعلّمها loss_item. ما نغيّرش التكلفة أو السعر (ممكن بيع بخسارة فعلي).",
                HIST + "تعديل التكلفة بيغيّر الربح التاريخي.")


def check_products_cost_greater_than_price():
    run_and_add(F07, "products_cost_greater_than_price", "Med", "Consistency",
                "نعلّمها review_pricing ونسأل صاحب المحل.", "منخفض: بيانات الكتالوج التدريبية معدّلة.")


def check_future_or_illogical_dates():
    run_and_add(F07, "future_or_illogical_dates", "Med", "Validity",
                "نراجع كل حالة. updated_at < created_at غالبًا ضوضاء تدريبية؛ نعيد ضبط updated_at = created_at في *_clean.",
                "منخفض: التواريخ دي مش بتأثر على أرقام مالية.")


def check_refunds_recorded_as_expenses():
    run_and_add(F07, "refunds_recorded_as_expenses", "Med", "Consistency",
                "قرار منك: نعيد تصنيفها كمرتجعات (جدول refunds) أو نسيبها كمصروفات؟ نضيف expense_category = 'refund' من غير تغيير المبلغ.",
                HIST + "إعادة تصنيفها بتغيّر صافي المبيعات والمصروفات.")


def check_treasury_additions_look_like_collections():
    run_and_add(F07, "treasury_additions_look_like_collections", "High", "Consistency",
                "قرار منك: هل 'باقي أوردر/تحصيل فاتورة' في الخزنة هي نفسها دفعات في payments (تسجيل مزدوج)؟ لو أه نعلّمها duplicate_of_payment بعد المطابقة بالتاريخ والمبلغ.",
                HIST + "لو اتحسبت مرتين الإيراد/السيولة بتتضخّم؛ ولو اتشالت غلط بتنقص.")


def check_invoices_linked_to_test_or_blank_customers():
    run_and_add(F07, "invoices_linked_to_test_or_blank_customers", "Med", "Validity",
                "نعلّمها is_test_customer ونقرر مع صاحب المحل نستبعدها من الإيراد أو لا.",
                HIST + "الفواتير ليها إجماليات؛ استبعادها بيغيّر الإيراد.")


def check_pending_price_reviews():
    run_and_add(F07, "pending_price_reviews", "Med", "Consistency",
                "نوثّقها pending كما هي. ما نغيّرش الأسعار قبل ما حد يراجعها.",
                HIST + "اعتماد سعر قبل المراجعة بيغيّر الإيراد.")


def check_treasury_opening_balance_zero():
    run_and_add(F07, "treasury_opening_balance_zero", "Low", "Completeness",
                "نسأل صاحب المحل عن رصيد أول المدة الحقيقي.", "منخفض.")


# ================================================================ التقارير
def severity_key(issue):
    total = max(results["table_counts"].get(issue["table"], 1), 1)
    return (SEV_ORDER[issue["severity"]], -issue["rows_affected"] / total, issue["issue_id"])


def write_issues_catalog():
    for n, issue in enumerate(issues, start=1):
        issue["issue_id"] = f"ISS-{n:03d}"
    cols = ["issue_id", "table", "column", "issue_type", "severity", "rows_affected",
            "example_values", "proposed_fix", "risk_if_fixed_wrong"]
    with open(os.path.join(REPORTS_DIR, "issues_catalog.csv"), "w", newline="", encoding="utf-8-sig") as f:
        w = csv.DictWriter(f, fieldnames=cols, extrasaction="ignore")
        w.writeheader()
        w.writerows(issues)


def write_table_summary():
    cols = ["table", "priority", "row_count", "column_count", "rows_in_sql_file", "matches_sql_file", "is_empty",
            "issues_total", "issues_high", "issues_med", "issues_low", "max_pct_rows_affected",
            "key_cols_blank_or_na_pct"]
    scan = {(r["table_name"], r["column_name"]): r for r in results["placeholder_scan"]}
    rows = []
    for table in sorted(results["table_counts"]):
        n = results["table_counts"][table]
        mine = [i for i in issues if i["table"] == table]
        key_cells = key_bad = 0
        for col in KEY_COLUMNS.get(table, []):
            s = scan.get((table, col))
            if s:
                key_cells += s["total_rows"]
                key_bad += s["null_rows"] + s["blank_rows"] + s["placeholder_rows"]
        in_file = results["file_counts"].get(table)
        rows.append({
            "table": table,
            "priority": "high" if table in PRIORITY_TABLES else "low",
            "row_count": n,
            "column_count": results["column_counts"].get(table, ""),
            "rows_in_sql_file": "" if in_file is None else in_file,
            "matches_sql_file": "" if in_file is None else (in_file == n),
            "is_empty": n == 0,
            "issues_total": len(mine),
            "issues_high": sum(i["severity"] == "High" for i in mine),
            "issues_med": sum(i["severity"] == "Med" for i in mine),
            "issues_low": sum(i["severity"] == "Low" for i in mine),
            "max_pct_rows_affected": round(max([100.0 * i["rows_affected"] / n for i in mine] or [0]), 1) if n else "",
            "key_cols_blank_or_na_pct": round(100.0 * key_bad / key_cells, 1) if key_cells else "",
        })
    with open(os.path.join(REPORTS_DIR, "table_summary.csv"), "w", newline="", encoding="utf-8-sig") as f:
        w = csv.DictWriter(f, fieldnames=cols)
        w.writeheader()
        w.writerows(rows)
    results["table_summary_rows"] = rows


def cell(table, dim):
    """خلية في جدول الجودة: عدد المشاكل وأعلى نسبة تأثير."""
    mine = [i for i in issues if i["table"] == table and i["dimension"] == dim]
    n = results["table_counts"].get(table, 0)
    if not mine:
        return "OK"
    pct = max(min(100.0, 100.0 * i["rows_affected"] / n) for i in mine) if n else 0
    return f"{len(mine)} مشكلة (أعلى تأثير {pct:.0f}%)"


def short(text, limit=230):
    text = text or ""
    return text if len(text) <= limit else text[:limit - 1] + "…"


def md_escape(text):
    return (text or "").replace("|", "/")


def write_quality_report():
    sev_count = {s: sum(i["severity"] == s for i in issues) for s in SEV_ORDER}
    ranked = sorted(issues, key=severity_key)
    out = []
    out.append("# تقرير جودة البيانات - HVIA Task 04 (أميرة السبوع)\n")
    out.append(f"المرحلة 1: Import + Profiling (فحص فقط، ولا تعديل). اتولّد تلقائيًا بتاريخ {datetime.now():%Y-%m-%d %H:%M}.\n")
    out.append("كل رقم هنا طالع من استعلام فعلي في ملفات `sql/`. `issue_type` في الكتالوج = اسم الفحص في ملف الـ SQL.\n")

    out.append("## 1) الملخص\n")
    out.append(f"- الاستيراد: {results['file_check']}")
    out.append(f"- عدد الجداول: {len(results['table_counts'])}، منها فاضي: {sum(1 for n in results['table_counts'].values() if n == 0)}.")
    out.append(f"- المشاكل المسجّلة: {len(issues)} (High: {sev_count['High']}، Med: {sev_count['Med']}، Low: {sev_count['Low']}).")
    out.append(f"- فحوصات طلعت سليمة (صفر مشاكل): {len(clean_checks)}.\n")
    out.append("### أهم 10 مشاكل (بالأولوية: الخطورة ثم نسبة الصفوف المتأثرة)\n")
    out.append("| # | ID | الجدول.العمود | المشكلة (الفحص) | الخطورة | الصفوف | نسبة من الجدول |")
    out.append("|---|----|---------------|-----------------|---------|--------|-----------------|")
    for k, i in enumerate(ranked[:10], start=1):
        n = results["table_counts"].get(i["table"], 0)
        pct = f"{100.0 * i['rows_affected'] / n:.0f}%" if n else "-"
        out.append(f"| {k} | {i['issue_id']} | {i['table']}.{md_escape(i['column'])} | {i['issue_type']} | {i['severity']} | {i['rows_affected']} | {pct} |")
    out.append("")

    out.append("## 2) الأرقام المرجعية (Control Totals) قبل أي تنضيف\n")
    out.append("المرحلة 2 لازم تقارن بيها بعد التنضيف عشان نتأكد إن الحقائق المالية التاريخية ما اتغيّرتش.\n")
    out.append("| المقياس | القيمة |")
    out.append("|---------|--------|")
    for metric, value in results["control_totals"].items():
        out.append(f"| {metric} | {value} |")
    out.append("")

    out.append("## 3) جودة كل جدول (Completeness / Validity / Uniqueness / Consistency)\n")
    out.append("الخلية = عدد المشاكل المسجّلة في البُعد ده وأعلى نسبة صفوف متأثرة. `OK` = مفيش مشكلة مسجّلة.\n")
    out.append("| الجدول | صفوف | Completeness | Validity | Uniqueness | Consistency |")
    out.append("|--------|------|--------------|----------|------------|-------------|")
    shown = PRIORITY_TABLES + sorted({i["table"] for i in issues} - set(PRIORITY_TABLES))
    for t in shown:
        out.append(f"| {t} | {results['table_counts'].get(t, 0)} | " + " | ".join(cell(t, d) for d in DIMENSIONS) + " |")
    out.append("")

    out.append("## 4) الفحوصات السليمة (مفيش مشكلة)\n")
    by_check = {}
    for c in clean_checks:
        by_check.setdefault(c["check"], []).append(f"{c['table']}.{c['column']}")
    for check, targets in by_check.items():
        out.append(f"- `{check}`: " + "، ".join(targets))
    out.append("")

    out.append("## 5) الجداول الفاضية والداتا بتاعتها متسجلة فين\n")
    out.append("| الجدول الفاضي | الداتا متسجلة فين | الدليل (من استعلام) |")
    out.append("|----------------|-------------------|----------------------|")
    for r in results["empty_tables"]:
        out.append(f"| {md_escape(r['empty_table'])} | {md_escape(r['data_lives_in'])} | {md_escape(r['evidence'])} |")
    out.append("")

    out.append("## 6) تفاصيل المشاكل (مرتبة حسب الجدول)\n")
    for t in shown:
        mine = sorted([i for i in issues if i["table"] == t], key=lambda i: (SEV_ORDER[i["severity"]], i["issue_id"]))
        if not mine:
            continue
        out.append(f"### {t}  ({results['table_counts'].get(t, 0)} صف)\n")
        for i in mine:
            out.append(f"**{i['issue_id']}** `{i['column']}` - {i['issue_type']} - **{i['severity']}** - {i['rows_affected']} صف")
            out.append(f"- مثال حقيقي: {md_escape(short(i['example_values']))}")
            out.append(f"- الحل المقترح: {i['proposed_fix']}")
            out.append(f"- خطر الحل الغلط: {i['risk_if_fixed_wrong']}\n")

    out.append("## 7) ملاحظات على الجداول قليلة الأولوية\n")
    low = [t for t in sorted(results["table_counts"]) if t not in PRIORITY_TABLES]
    out.append("اتجرد عدد صفوفها بس ولم تتفحص بالتفصيل (أولوية أقل حسب التاسك): " +
               "، ".join(f"{t} ({results['table_counts'][t]})" for t in low) + ".\n")
    with open(os.path.join(REPORTS_DIR, "data_quality_report.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(out))


TABLE_GROUPS = {
    "المبيعات (الأساس)": ["customers", "customer_addresses", "sales_people", "branches", "invoices", "invoice_items", "invoice_versions", "products", "categories"],
    "الفلوس": ["payments", "payment_proofs", "refunds", "expenses", "treasury_additions", "partners", "partner_transactions"],
    "الموردين والمخزون": ["supplier_importers", "supplier_purchases", "supplier_purchase_items", "supplier_payments", "importer_credits",
                        "importer_credit_payments", "inventory_locations", "inventory_stocks", "inventory_movements", "inventory_counts", "inventory_transfers"],
    "النظام والمراجعة": ["users", "approval_requests", "manual_product_suggestions", "audit_logs", "notifications", "business_rules", "system_settings",
                        "sales_targets", "scheduled_reports", "report_runs", "backup_records"],
    "Nexus (أولوية أقل)": ["nexus_files", "nexus_messages", "nexus_records", "nexus_sessions"],
}


def write_schema_map():
    out = []
    out.append("# خريطة العلاقات بين الجداول (Schema Map)\n")
    out.append("اتولّدت من كتالوج PostgreSQL نفسه (مش من تخمين).\n")
    out.append("## 1) الصورة المبسّطة للجداول الأساسية\n")
    out.append("```")
    out.append("customers (1) ──< invoices (N) >── (1) sales_people ── (N..1) branches")
    out.append("customers (1) ──< customer_addresses (N)")
    out.append("invoices  (1) ──< invoice_items (N) >── (0..1) products        # product_id ممكن يكون NULL (بند يدوي)")
    out.append("invoices  (1) ──< payments (N)                                  # مجموع الدفعات = invoices.paid_amount")
    out.append("invoices  (1) ──< invoice_versions (N)                          # تاريخ تعديل الفاتورة (snapshot)")
    out.append("invoices  (1) ──< refunds (N)                                   # فاضي")
    out.append("expenses / treasury_additions  >── users, branches              # مفيش ربط بفاتورة")
    out.append("invoice_items (1) ──< manual_product_suggestions (N)            # اقتراحات ربط البنود اليدوية بمنتجات")
    out.append("```\n")
    out.append("روابط **مش معرّفة** كـ Foreign Key (ربط بالاسم/المعنى بس):\n")
    out.append("- `invoice_items.product_name` يقابل `products.name` (نص حر، ممكن يختلف).")
    out.append("- `treasury_additions.reason` ('باقي أوردر/تحصيل فاتورة') قد يقابل `payments` (مفيش مفتاح بينهم).")
    out.append("- `expenses.reason` ('مرتجع...') بيقابل مرتجعات، والجدول `refunds` فاضي.\n")

    out.append("## 2) كل الـ Foreign Keys المعرّفة فعلاً\n")
    out.append("| الجدول الابن | العمود | الجدول الأب | العمود |")
    out.append("|--------------|--------|-------------|--------|")
    for r in results["fks"]:
        out.append(f"| {r['child_table']} | {r['child_column']} | {r['parent_table']} | {r['parent_column']} |")
    out.append("")

    out.append("## 3) الجداول حسب المجموعة\n")
    for group, tables in TABLE_GROUPS.items():
        out.append(f"### {group}\n")
        out.append("| الجدول | صفوف | أعمدة | Primary Key |")
        out.append("|--------|------|-------|-------------|")
        for t in tables:
            if t in results["table_counts"]:
                out.append(f"| {t} | {results['table_counts'][t]} | {results['column_counts'].get(t, '')} | {results['pks'].get(t, '')} |")
        out.append("")
    listed = {t for ts in TABLE_GROUPS.values() for t in ts}
    rest = sorted(set(results["table_counts"]) - listed)
    if rest:
        out.append("### جداول غير مصنّفة: " + "، ".join(rest) + "\n")
    with open(os.path.join(REPORTS_DIR, "schema_map.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(out))


# ================================================================ التشغيل
ALL_CHECKS = [
    check_table_row_counts, check_control_totals, check_empty_tables_data_locations,
    check_placeholder_scan,
    check_customers_blank_or_na_name, check_customers_phone_placeholder, check_customers_email_placeholder,
    check_customers_notes_placeholder, check_customers_test_names, check_customer_addresses_placeholder,
    check_products_missing_category, check_products_missing_image, check_products_zero_price_and_cost,
    check_invoice_items_without_product_link, check_invoice_items_zero_cost, check_invoice_items_zero_price,
    check_sales_people_missing_phone, check_branches_placeholder_contact, check_payments_expenses_treasury_blank_notes,
    check_arabic_extra_spaces, check_arabic_tashkeel_tatweel, check_arabic_indic_digits, check_mixed_arabic_latin,
    check_latin_only_values, check_orthography_variant_groups, check_common_word_spelling_split,
    check_duplicate_customers_exact_name, check_duplicate_customers_normalized_name, check_duplicate_customers_phone_digits,
    check_duplicate_customers_cross_script, check_duplicate_products_exact_name, check_duplicate_products_normalized_name,
    check_duplicate_invoice_numbers, check_duplicate_receipt_numbers, check_duplicate_product_sku,
    check_duplicate_invoice_item_rows, check_repeated_payments_same_invoice_amount,
    check_near_identical_invoices_same_customer, check_duplicate_sales_people,
    check_negative_values, check_zero_values, check_sentinel_values, check_iqr_outliers,
    check_fractional_quantities, check_product_catalog_price_vs_sold_price,
    check_declared_fk_orphans, check_invoice_item_name_vs_catalog_name, check_invoice_item_price_vs_catalog_price,
    check_manual_flag_vs_product_link, check_invoice_id_gaps, check_salesperson_branch_vs_invoice_branch,
    check_links_to_archived_or_inactive_records,
    check_invoice_total_formula, check_invoice_subtotal_vs_items_sum, check_invoice_line_total_formula,
    check_invoice_paid_vs_payments_sum, check_invoice_paid_greater_than_total, check_invoice_remaining_formula,
    check_payment_status_vs_amounts, check_cancelled_invoices_with_payments, check_cancelled_invoice_payments_repeated_on_replacement, check_invoice_status_vs_payment_status,
    check_constant_or_unused_invoice_columns, check_items_cost_greater_than_price, check_products_cost_greater_than_price,
    check_future_or_illogical_dates, check_refunds_recorded_as_expenses, check_treasury_additions_look_like_collections,
    check_invoices_linked_to_test_or_blank_customers, check_pending_price_reviews, check_treasury_opening_balance_zero,
]


def find_sql_file(cli_path):
    """بندوّر على ملف الاستيراد الأصلي (data/raw)."""
    candidates = [cli_path, os.environ.get("SQL_FILE"),
                  os.path.join(ROOT_DIR, "data", "raw", "amira_training_original_invoices_fixed.sql")]
    for c in candidates:
        if c and os.path.isfile(c):
            return c
    return None


def main():
    global conn
    os.makedirs(REPORTS_DIR, exist_ok=True)
    conn = connect()
    print("اتصال read-only تمام. بشغّل الفحوصات...")
    for check in ALL_CHECKS:
        check()
        print(f"  تم: {check.__name__}")
    check_row_counts_match_file(find_sql_file(sys.argv[1] if len(sys.argv) > 1 else None))
    write_issues_catalog()
    write_table_summary()
    write_quality_report()
    write_schema_map()
    conn.close()
    print(f"\nخلص. المشاكل: {len(issues)} | سليم: {len(clean_checks)} | {results['file_check']}")
    print(f"التقارير في: {REPORTS_DIR}")


if __name__ == "__main__":
    main()

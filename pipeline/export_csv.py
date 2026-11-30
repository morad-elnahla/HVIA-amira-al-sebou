"""
export_csv.py | آخر خطوة في الـ pipeline: بيصدّر جداول mart / mart_s4 / mart_s5 كملفات CSV
جوه web/public/data (UTF-8 مع BOM). الموقع بيقرا الملفات دي وبس.

بعد كل تصدير بيتأكد إن عدد صفوف الـ CSV = عدد صفوف الجدول، وبيمسح أي CSV قديم مالوش جدول.
الاتصال من متغيّرات البيئة: PGHOST PGPORT PGDATABASE PGUSER PGPASSWORD
"""
import csv
import os
import sys

import psycopg2

ROOT_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.getenv("EXPORT_DIR", os.path.join(ROOT_DIR, "web", "public", "data"))

# (schema, {اسم الجدول: اسم الملف}) . reconciliation_checks موجود في schemaين فبنفرّق بالاسم.
SOURCES = [
    ("mart", {"reconciliation_checks": "app12_reconciliation_checks"}),
    ("mart_s4", {"reconciliation_checks": "app34_reconciliation_checks"}),
    ("mart_s5", {}),
]
SKIP = {"series_daily"}   # جدول وسيط لحسابات التوقع، الموقع مش بيستخدمه


def connect():
    """يفتح اتصال بقاعدة البيانات من متغيّرات البيئة."""
    return psycopg2.connect(
        host=os.getenv("PGHOST", "localhost"),
        port=os.getenv("PGPORT", "5432"),
        dbname=os.getenv("PGDATABASE", "amira"),
        user=os.getenv("PGUSER", "postgres"),
        password=os.getenv("PGPASSWORD", ""),
    )


def list_tables(cur, schema):
    """أسماء جداول الـ schema (من غير الجداول اللي اسمها بيبدأ بـ _ أو الوسيطة)."""
    cur.execute(
        "SELECT table_name FROM information_schema.tables "
        "WHERE table_schema = %s AND table_type = 'BASE TABLE' AND table_name NOT LIKE %s "
        "ORDER BY table_name",
        (schema, r"\_%"),
    )
    return [r[0] for r in cur.fetchall() if r[0] not in SKIP]


def format_value(value):
    """NULL = فاضي، boolean = true/false، وأي حاجة تانية نص."""
    if value is None:
        return ""
    if isinstance(value, bool):
        return "true" if value else "false"
    return str(value)


def export_table(cur, schema, table, file_name):
    """يكتب جدول واحد في CSV ويرجّع (المسار، عدد الصفوف المكتوبة، عدد الأعمدة)."""
    path = os.path.join(OUT_DIR, f"{file_name}.csv")
    cur.execute(f'SELECT * FROM {schema}."{table}"')
    columns = [d[0] for d in cur.description]
    written = 0
    with open(path, "w", newline="", encoding="utf-8-sig") as f:
        writer = csv.writer(f)
        writer.writerow(columns)
        for row in cur:
            writer.writerow([format_value(v) for v in row])
            written += 1
    return path, written, len(columns)


def count_db_rows(cur, schema, table):
    cur.execute(f'SELECT COUNT(*) FROM {schema}."{table}"')
    return cur.fetchone()[0]


def count_csv_rows(path):
    """عدد صفوف البيانات في الـ CSV (من غير العناوين)."""
    with open(path, newline="", encoding="utf-8-sig") as f:
        return sum(1 for _ in csv.reader(f)) - 1


def has_bom(path):
    with open(path, "rb") as f:
        return f.read(3) == b"\xef\xbb\xbf"


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    conn = connect()
    cur = conn.cursor()
    expected, problems = set(), []
    print(f"{'file':38} {'rows_db':>8} {'rows_csv':>9} {'cols':>5}  BOM")
    for schema, renames in SOURCES:
        tables = list_tables(cur, schema)
        if not tables:
            sys.exit(f"مفيش جداول في schema {schema}. شغّل الخطوة الخاصة بيه الأول.")
        for table in tables:
            name = renames.get(table, table)
            if name in expected:
                sys.exit(f"اسم ملف مكرر: {name}")
            expected.add(name)
            path, written, ncols = export_table(cur, schema, table, name)
            rows_db, rows_csv, bom = count_db_rows(cur, schema, table), count_csv_rows(path), has_bom(path)
            print(f"{name:38} {rows_db:>8} {rows_csv:>9} {ncols:>5}  {'yes' if bom else 'NO'}")
            if not (rows_db == rows_csv == written) or not bom:
                problems.append(name)
    for old in os.listdir(OUT_DIR):                      # ملفات يتيمة
        if old.endswith(".csv") and old[:-4] not in expected:
            os.remove(os.path.join(OUT_DIR, old))
            print(f"اتمسح ملف قديم: {old}")
    cur.close()
    conn.close()
    if problems:
        sys.exit("عدد الصفوف أو الـ BOM مش مظبوط في: " + ", ".join(problems))
    print(f"تمام: {len(expected)} ملف CSV في {OUT_DIR}")


if __name__ == "__main__":
    main()

"""
anomalies.py | الشذوذ الإحصائي في السلاسل اليومية (المبيعات والأوردرات) وكتابته في mart_s5.anomaly_alerts.

التشغيل (بعد forecasting.py):
    python3 anomalies.py            # يكتشف ويكتب
    python3 anomalies.py --dry      # يكتشف ويطبع بس

3 كواشف بسيطة (كلها بعتبة معلنة):
    1) demand_spike / demand_drop : اليوم بعيد عن اللي الموديل المختار كان متوقعه (توقع "اليوم اللي بعده").
    2) value_outlier              : قيمة اليوم بعيدة عن الأيام المعتادة (على أيام فيها مبيعات بس).
    3) no_activity_day            : يوم مفيهوش أي حركة في أي جدول (فواتير ولا دفعات ولا مصروفات ولا خزنة).

المقياس: Z-score متين (Robust Z) = 0.6745 × (القيمة - الوسيط) ÷ MAD
         (MAD = وسيط الانحرافات المطلقة عن الوسيط). مش بيتأثر بالقيم الشاذة نفسها، عكس المتوسط والانحراف المعياري.
العتبة:  |Z| >= 3.5 تنبيه (متوسطة)، |Z| >= 5 (عالية). 3.5 هي العتبة الشائعة لهذا المقياس (Iglewicz & Hoaglin).
تحذير:   التنبيه للمراجعة مش حكم إن في خطأ. وبنكتب "سبب محتمل" من فواتير اليوم نفسها.
"""
import statistics
import sys

import psycopg2
from psycopg2.extras import execute_values

import forecasting as fc

Z_THRESHOLD = 3.5
Z_HIGH = 5.0
SCHEMA = fc.SCHEMA


def robust_z(values):
    """يرجّع (الوسيط، MAD، قايمة Robust Z). لو MAD = 0 مفيش Z (بنرجّع أصفار)."""
    med = statistics.median(values)
    mad = statistics.median([abs(v - med) for v in values])
    if mad == 0:
        return med, mad, [0.0] * len(values)
    return med, mad, [0.6745 * (v - med) / mad for v in values]


def severity_from_z(z):
    """الخطورة من حجم Z: 5 فأكتر عالية، غير كده متوسطة (بعد عتبة 3.5)."""
    return ("high", "عالية") if abs(z) >= Z_HIGH else ("medium", "متوسطة")


def find_anomalies(series_name, dates, values, zero_flags, model_fn):
    """يكتشف الشذوذ الإحصائي في سلسلة واحدة. بيرجّع قايمة قواميس (كل واحد = تنبيه من غير السبب المحتمل).
    الترتيب: (1) القفزات/الهبوط بالنسبة للمتوقع، (2) القيم الشاذة في المستوى، (3) الأيام الفاضية."""
    alerts = []
    unit = "EGP" if series_name == "daily_sales" else "orders"
    label = "المبيعات" if series_name == "daily_sales" else "عدد الأوردرات"

    # (1) قفزة/هبوط بالنسبة لتوقع الموديل المختار (اليوم اللي بعده). الأيام الصفرية مش بنحكم عليها هنا.
    rows = fc.one_step_errors(model_fn, values, dates)
    errs = [a - p for (_i, a, p) in rows]
    _med, _mad, zs = robust_z(errs)
    spike_dates = set()
    level_med, _lmad, _ = robust_z([v for v, z in zip(values, zero_flags) if not z])
    level_z = {dates[i]: z for i, z in zip(range(len(values)), _level_z_all(values, zero_flags))}
    for (i, actual, pred), z in zip(rows, zs):
        if zero_flags[i] or abs(z) < Z_THRESHOLD:
            continue
        kind = "demand_spike" if z > 0 else "demand_drop"
        sev, sev_ar = severity_from_z(z)
        spike_dates.add(dates[i])
        extra = f" وكمان قيمته بعيدة عن الأيام المعتادة (Z = {level_z[dates[i]]:.2f} على المستوى)." if abs(level_z[dates[i]]) >= Z_THRESHOLD else ""
        alerts.append({
            "alert_type": kind, "alert_type_ar": "قفزة طلب" if z > 0 else "هبوط مفاجئ في الطلب",
            "severity": sev, "severity_ar": sev_ar, "date": dates[i], "series_name": series_name,
            "description_ar": f"{label} يوم {dates[i]} = {actual:,.0f} مقابل متوقع {pred:,.0f} من موديل {fc.MODELS[_selected_name(model_fn)][1]} (الانحراف {actual - pred:+,.0f}).{extra}",
            "value": actual, "value_unit": unit, "expected": pred, "deviation": actual - pred, "score": z, "score_label": "robust_z",
            "rule": f"خطأ توقع اليوم اللي بعده: |Robust Z| >= {Z_THRESHOLD} (وسيط الأخطاء وMAD على {len(errs)} يوم)",
        })

    # (2) قيمة شاذة في المستوى (على الأيام اللي فيها مبيعات بس)، ومن غير الأيام اللي اتسجّلت قفزة فوق
    for i, z in enumerate(_level_z_all(values, zero_flags)):
        if zero_flags[i] or abs(z) < Z_THRESHOLD or dates[i] in spike_dates:
            continue
        sev, sev_ar = severity_from_z(z)
        alerts.append({
            "alert_type": "value_outlier", "alert_type_ar": "قيمة شاذة",
            "severity": sev, "severity_ar": sev_ar, "date": dates[i], "series_name": series_name,
            "description_ar": f"{label} يوم {dates[i]} = {values[i]:,.0f} مقابل وسيط الأيام المعتادة {level_med:,.0f} (Z = {z:.2f}).",
            "value": values[i], "value_unit": unit, "expected": level_med, "deviation": values[i] - level_med, "score": z, "score_label": "robust_z",
            "rule": f"|Robust Z| >= {Z_THRESHOLD} على الأيام اللي فيها مبيعات ({sum(1 for f in zero_flags if not f)} يوم)",
        })
    return alerts


def _level_z_all(values, zero_flags):
    """Robust Z للمستوى لكل يوم (محسوب على الأيام الفعّالة بس، والأيام الصفرية Z = 0)."""
    active = [v for v, z in zip(values, zero_flags) if not z]
    med, mad, _ = robust_z(active)
    return [0.0 if (z or mad == 0) else 0.6745 * (v - med) / mad for v, z in zip(values, zero_flags)]


def _selected_name(model_fn):
    """اسم الموديل من الدالة (للوصف)."""
    for name, (fn, _l, _d) in fc.MODELS.items():
        if fn is model_fn:
            return name
    return "naive"


def find_no_activity_days(rows):
    """الأيام الفاضية: rows = (day_index, date, weekday_name, other_records). بتتعلّم بس لو مفيش أي حركة تانية."""
    alerts = []
    for day_index, d, wname, other, is_zero in rows:
        if is_zero and other == 0:
            alerts.append({
                "alert_type": "no_activity_day", "alert_type_ar": "يوم بدون أي حركة", "severity": "low", "severity_ar": "منخفضة",
                "date": d, "series_name": "both", "source_row_id": day_index,
                "description_ar": f"يوم {wname} {d}: مفيش فواتير ولا دفعات ولا مصروفات ولا إضافات خزنة. اتحسب صفر في السلاسل.",
                "value": 0, "value_unit": "EGP", "expected": None, "deviation": None, "score": None, "score_label": None,
                "rule": "يوم من أول يوم لآخر يوم في الداتا مفيهوش أي صف في الفواتير والدفعات والمصروفات والخزنة",
                "reason": "غالبًا المحل مقفول، أو الحركة ما اتسجّلتش في النظام ده. لو مقفول فالصفر حقيقي، ولو مش مسجّل فالمبيعات الحقيقية أعلى. محتاج تأكيد من صاحب المحل.",
            })
    return alerts


def explain_day(cur, d, series_name):
    """السبب المحتمل من فواتير اليوم نفسها: أوردر واحد كبير؟ عدد أوردرات مرتفع؟ عميل 284؟"""
    cur.execute("""
        SELECT count(*), coalesce(sum(total),0), coalesce(max(total),0),
               (array_agg(number ORDER BY total DESC))[1],
               count(*) FILTER (WHERE customer_id = 284)
        FROM clean.invoices_active WHERE (created_at AT TIME ZONE 'Africa/Cairo')::date = %s""", (d,))
    n, total, top, top_no, c284 = cur.fetchone()
    cur.execute(f"SELECT percentile_cont(0.5) WITHIN GROUP (ORDER BY orders) FROM {SCHEMA}.series_daily WHERE NOT is_zero_day")
    med_orders = float(cur.fetchone()[0])
    parts = []
    if total and float(top) / float(total) >= 0.35:
        parts.append(f"أوردر واحد ({top_no}) بـ {float(top):,.0f} ج.م = {100 * float(top) / float(total):.0f}% من مبيعات اليوم")
    if n >= 1.5 * med_orders:
        parts.append(f"عدد أوردرات مرتفع ({n} مقابل وسيط {med_orders:.0f})")
    if c284 >= 3:
        parts.append(f"{c284} من الفواتير للعميل 284")
    if not parts:
        parts.append(f"مفيش سبب واحد واضح: {n} أوردر بمتوسط {float(total) / max(n, 1):,.0f} ج.م للأوردر (أعلى من المعتاد بشكل عام)")
    return "من فواتير اليوم: " + "، ".join(parts) + "."


def write_alerts(cur, alerts):
    """يكتب التنبيهات الإحصائية في mart_s5.anomaly_alerts."""
    rows = []
    for a in alerts:
        if a["alert_type"] == "no_activity_day":
            table, ref, row_id = f"{SCHEMA}.series_daily", f"date={a['date']}", a["source_row_id"]
        else:
            table, ref, row_id = "clean.invoices_active", f"date={a['date']}", None
        rows.append(("statistical", a["alert_type"], a["alert_type_ar"], a["severity"], a["severity_ar"], table, ref, row_id,
                     a["date"], a["series_name"], a["description_ar"],
                     None if a["value"] is None else round(a["value"], 2), a["value_unit"],
                     None if a["expected"] is None else round(a["expected"], 2),
                     None if a["deviation"] is None else round(a["deviation"], 2),
                     None if a["score"] is None else round(a["score"], 2), a["score_label"], a["rule"], a["reason"]))
    execute_values(cur, f"""INSERT INTO {SCHEMA}.anomaly_alerts
        (alert_layer, alert_type, alert_type_ar, severity, severity_ar, source_table, source_ref, source_row_id,
         alert_date, series_name, description_ar, value, value_unit, expected_value, deviation, score, score_label,
         detection_rule_ar, possible_reason_ar) VALUES %s""", rows)


def main():
    dry = "--dry" in sys.argv
    conn = fc.connect()
    cur = conn.cursor()
    dates, _wd, sales, orders, zero_flags = fc.read_series(cur)
    cur.execute(f"SELECT series_name, selected_model FROM {SCHEMA}.forecast_summary")
    selected = dict(cur.fetchall())
    cur.execute(f"SELECT day_index, series_date, weekday_name_ar, other_records_that_day, is_zero_day FROM {SCHEMA}.series_daily ORDER BY 1")
    day_rows = cur.fetchall()

    alerts = []
    for series_name, values in (("daily_sales", sales), ("daily_orders", orders)):
        model_fn = fc.MODELS[selected[series_name]][0]
        found = find_anomalies(series_name, dates, values, zero_flags, model_fn)
        for a in found:
            a["reason"] = explain_day(cur, a["date"], series_name)
        alerts += found
    alerts += find_no_activity_days(day_rows)

    for a in alerts:
        print(f"{a['date']} {a['series_name']:13} {a['alert_type']:16} {a['severity']:7} score={a['score'] if a['score'] is None else round(a['score'], 2)}  {a['reason'][:90]}")
    if dry:
        conn.rollback()
    else:
        write_alerts(cur, alerts)
        conn.commit()
        print(f"\nتمام: {len(alerts)} تنبيه إحصائي اتكتب في {SCHEMA}.anomaly_alerts")
    cur.close()
    conn.close()


if __name__ == "__main__":
    main()

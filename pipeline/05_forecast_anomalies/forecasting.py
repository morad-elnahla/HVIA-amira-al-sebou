"""
forecasting.py | توقع المبيعات اليومية وعدد الأوردرات بموديلات بسيطة، مع Backtest ونطاق عدم يقين 95%.

التشغيل:
    python3 forecasting.py            # يحسب ويكتب النتايج في جداول mart_s5
    python3 forecasting.py --dry      # يحسب ويطبع بس (من غير كتابة في القاعدة)

الفكرة في 6 خطوات (كل خطوة function):
    1) read_series        : يقرا السلسلة اليومية من mart_s5.series_daily (44 يوم، الأيام الفاضية = صفر).
    2) fit_*              : 4 موديلات بسيطة (Naive، متوسط متحرك، Exponential Smoothing، متوسط يوم الأسبوع).
    3) backtest           : نتدرّب على أول 30 يوم ونتوقع آخر 14 يوم، ونحسب MAPE و MAE و WAPE لكل موديل.
    4) rolling_errors     : أخطاء توقع حقيقية من نقاط بدء كتير؛ منها بنحسب نطاق الـ 95% (من الأخطاء مش من معادلة).
    5) decompose          : Trend (متوسط متحرك 7 أيام) + أثر يوم الأسبوع + Residual، واختبار هل أثر الأسبوع أكتر من الصدفة.
    6) run_series         : يجمّع الخطوات لسلسلة واحدة، و write_results يكتب الجداول.

ليه موديلات بسيطة؟ الداتا 44 يوم بس: مفيش موسمية سنوية ولا حاجة لموديلات تقيلة (Prophet/LSTM).
من غير Classes: كل مهمة function واضحة.
"""
import os
import random
import statistics
import sys

import psycopg2
from psycopg2.extras import execute_values

SCHEMA = "mart_s5"
TEST_DAYS = 14           # أسبوعين اختبار في الآخر
HORIZON = 14             # أفق التوقع: 14 يوم (نفس الأفق اللي اتعمله Backtest)
MIN_TRAIN = 14           # أقل عدد أيام تدريب في اختبار النافذة المتحركة
LEVEL = 95               # مستوى عدم اليقين
N_PERMUTATIONS = 5000    # عدد مرات التبديل في اختبار الموسمية
SEED = 42                # ثابت عشان النتايج تتكرر بنفس الأرقام

SERIES = {   # اسم السلسلة -> (عمود في series_daily، الاسم بالعربي، الوحدة، جدول النتيجة)
    "daily_sales":  ("sales_net", "المبيعات اليومية (صافي بعد الخصم)", "ج.م", "forecast_daily_sales"),
    "daily_orders": ("orders",    "عدد الأوردرات اليومية",              "أوردر", "forecast_daily_orders"),
}
WEEKDAY_AR = {1: "الاثنين", 2: "الثلاثاء", 3: "الأربعاء", 4: "الخميس", 5: "الجمعة", 6: "السبت", 7: "الأحد"}
SORT_ORDER = {6: 1, 7: 2, 1: 3, 2: 4, 3: 5, 4: 6, 5: 7}   # الأسبوع في مصر يبدأ السبت


# ---------------------------------------------------------------------
# 1) قراءة الداتا
# ---------------------------------------------------------------------
def connect():
    """يفتح اتصال بالقاعدة من متغيّرات البيئة."""
    return psycopg2.connect(
        host=os.getenv("PGHOST", "localhost"), port=os.getenv("PGPORT", "5432"),
        dbname=os.getenv("PGDATABASE", "amira"), user=os.getenv("PGUSER", "postgres"),
        password=os.getenv("PGPASSWORD", ""))


def read_series(cur):
    """يرجّع (التواريخ، أيام الأسبوع، المبيعات، الأوردرات، هل اليوم صفر) من mart_s5.series_daily."""
    cur.execute(f"SELECT series_date, weekday_iso, sales_net, orders, is_zero_day FROM {SCHEMA}.series_daily ORDER BY series_date")
    rows = cur.fetchall()
    dates = [r[0] for r in rows]
    weekdays = [r[1] for r in rows]
    sales = [float(r[2]) for r in rows]
    orders = [float(r[3]) for r in rows]
    zero_flags = [r[4] for r in rows]
    return dates, weekdays, sales, orders, zero_flags


# ---------------------------------------------------------------------
# 2) الموديلات (كل موديل: بياخد التدريب + التواريخ الجاية، ويرجّع قايمة توقعات)
# ---------------------------------------------------------------------
def fit_naive(train_values, train_dates, future_dates):
    """Naive: التوقع = آخر قيمة اتشافت، ثابتة لكل الأيام الجاية. أبسط موديل ومرجع المقارنة:
    أي موديل مش أحسن منه مفيش داعي ليه."""
    return [train_values[-1]] * len(future_dates)


def fit_moving_average(train_values, train_dates, future_dates, window=7):
    """متوسط متحرك 7 أيام: التوقع = متوسط آخر 7 أيام، ثابت لكل الأيام الجاية.
    بيهدّي القفزات لأنه بياخد متوسط أسبوع كامل (فيه كل أيام الأسبوع مرة)."""
    last = train_values[-window:]
    return [sum(last) / len(last)] * len(future_dates)


def fit_exp_smoothing(train_values, train_dates, future_dates):
    """Exponential Smoothing (مستوى بس): كل يوم جديد بيعدّل "المستوى" الحالي بنسبة alpha:
    المستوى = alpha × قيمة اليوم + (1 - alpha) × المستوى القديم. الأيام الأحدث وزنها أكبر.
    alpha بيتختار من التدريب بس (أقل مربع خطأ لتوقع اليوم اللي بعده)، فمفيش تسريب من الاختبار.
    التوقع ثابت لكل الأيام الجاية (من غير اتجاه ولا موسمية لأن الداتا قصيرة)."""
    best_alpha, best_sse = 0.5, None
    for k in range(1, 20):                       # alpha من 0.05 لـ 0.95
        alpha = k / 20
        level, sse = train_values[0], 0.0
        for y in train_values[1:]:
            sse += (y - level) ** 2              # الخطأ في توقع اليوم باللي قبله
            level = alpha * y + (1 - alpha) * level
        if best_sse is None or sse < best_sse:
            best_alpha, best_sse = alpha, sse
    level = train_values[0]
    for y in train_values[1:]:
        level = best_alpha * y + (1 - best_alpha) * level
    return [level] * len(future_dates)


def fit_weekday_average(train_values, train_dates, future_dates):
    """متوسط يوم الأسبوع: التوقع ليوم الأحد = متوسط كل أيام الأحد في التدريب (الأيام الصفرية داخلة)، وهكذا.
    بيلتقط لو لأيام الأسبوع نمط ثابت. كل يوم متاح له 4 إلى 6 مرات بس، فالنمط ممكن يبقى صدفة."""
    by_day = {}
    for v, d in zip(train_values, train_dates):
        by_day.setdefault(d.isoweekday(), []).append(v)
    overall = sum(train_values) / len(train_values)
    return [sum(by_day[d.isoweekday()]) / len(by_day[d.isoweekday()]) if d.isoweekday() in by_day else overall
            for d in future_dates]


MODELS = {   # الاسم -> (الدالة، الاسم بالعربي، شرح بسطرين)
    "naive": (fit_naive, "Naive (آخر قيمة)",
              "التوقع = آخر يوم اتسجّل، ثابت. ده المرجع: أي موديل لازم يكسبه."),
    "moving_average_7": (fit_moving_average, "متوسط متحرك 7 أيام",
                         "التوقع = متوسط آخر 7 أيام، ثابت. بيهدّي القفزات وبياخد أسبوع كامل."),
    "exp_smoothing": (fit_exp_smoothing, "Exponential Smoothing",
                      "متوسط بيدّي وزن أكبر للأيام الأحدث (alpha بيتختار من التدريب بس)، من غير اتجاه ولا موسمية."),
    "weekday_average": (fit_weekday_average, "متوسط يوم الأسبوع",
                        "التوقع لكل يوم = متوسط نفس اليوم من الأسابيع اللي فاتت. يلتقط نمط الأسبوع لو موجود."),
}


# ---------------------------------------------------------------------
# 3) مقاييس الدقة + Backtest
# ---------------------------------------------------------------------
def score(actuals, preds):
    """MAE (متوسط الخطأ المطلق، كل الأيام)، MAPE (متوسط نسبة الخطأ، الأيام اللي الفعلي فيها > 0 بس
    لأن القسمة على صفر مش معرّفة)، WAPE (مجموع الخطأ ÷ مجموع الفعلي). بترجّع قاموس."""
    abs_err = [abs(a - p) for a, p in zip(actuals, preds)]
    pct = [100 * abs(a - p) / a for a, p in zip(actuals, preds) if a > 0]
    total_actual = sum(actuals)
    return {
        "mae": sum(abs_err) / len(abs_err),
        "mape": sum(pct) / len(pct) if pct else None,
        "mape_days": len(pct),
        "wape": 100 * sum(abs_err) / total_actual if total_actual > 0 else None,
    }


def backtest(values, dates, test_days=TEST_DAYS):
    """يدرّب كل موديل على الأيام قبل آخر test_days، ويتوقع آخر test_days، ويرجّع:
    { اسم الموديل: {"preds": [...], **المقاييس} } مع تواريخ ومعلومات الاختبار."""
    train_n = len(values) - test_days
    train_v, train_d = values[:train_n], dates[:train_n]
    test_v, test_d = values[train_n:], dates[train_n:]
    out = {}
    for name, (fn, _label, _desc) in MODELS.items():
        preds = fn(train_v, train_d, test_d)
        out[name] = {"preds": preds, **score(test_v, preds)}
    return {"models": out, "train_n": train_n, "test_dates": test_d, "test_values": test_v}


def rolling_errors(model_fn, values, dates, target_limit, horizon=HORIZON, min_train=MIN_TRAIN):
    """أخطاء حقيقية (الفعلي - المتوقع) من اختبار "نافذة متحركة": نقف عند كل يوم من يوم min_train،
    ندرّب على اللي قبله ونتوقع الـ horizon يوم اللي بعده (من غير ما نعدّي target_limit).
    بتخلّي عندنا مئات الأخطاء بدل 14 بس، ومنها بنحسب نطاق الـ 95%. بترجّع قايمة (origin, h, error)."""
    errors = []
    for origin in range(min_train, target_limit):
        future_idx = list(range(origin, min(origin + horizon, target_limit)))
        preds = model_fn(values[:origin], dates[:origin], [dates[i] for i in future_idx])
        for h, (i, p) in enumerate(zip(future_idx, preds), start=1):
            errors.append((origin, h, values[i] - p))
    return errors


def one_step_errors(model_fn, values, dates, start=MIN_TRAIN):
    """خطأ توقع "اليوم اللي بعده" لكل يوم من start لآخر السلسلة: (index, الفعلي، المتوقع).
    بتستخدمها anomalies.py لاكتشاف القفزات بالنسبة للمتوقع."""
    rows = []
    for i in range(start, len(values)):
        pred = model_fn(values[:i], dates[:i], [dates[i]])[0]
        rows.append((i, values[i], pred))
    return rows


# ---------------------------------------------------------------------
# 4) نطاق عدم اليقين 95% من الأخطاء
# ---------------------------------------------------------------------
def quantile(sorted_values, q):
    """كوانتايل بالاستيفاء الخطي (نفس طريقة numpy الافتراضية)."""
    pos = (len(sorted_values) - 1) * q
    lo = int(pos)
    hi = min(lo + 1, len(sorted_values) - 1)
    return sorted_values[lo] + (sorted_values[hi] - sorted_values[lo]) * (pos - lo)


def interval_offsets(errors, level=LEVEL):
    """النطاق = التوقع + (كوانتايل 2.5% من الأخطاء) إلى التوقع + (كوانتايل 97.5%).
    يعني 95% من الأخطاء التاريخية وقعت بين الرقمين دول. بيرجّع (offset_أدنى، offset_أعلى)."""
    errs = sorted(e for (_o, _h, e) in errors)
    tail = (100 - level) / 200
    return quantile(errs, tail), quantile(errs, 1 - tail)


def make_band(point_forecast, lo_off, hi_off):
    """يطبّق الـ offsets على توقع واحد. الحد الأدنى مش بينزل عن صفر (مفيش مبيعات سالبة)."""
    return max(0.0, point_forecast + lo_off), max(0.0, point_forecast + hi_off)


# ---------------------------------------------------------------------
# 5) مكونات السلسلة + اختبار الموسمية الأسبوعية
# ---------------------------------------------------------------------
def decompose(values, dates, zero_flags):
    """Trend = متوسط متحرك مركزي 7 أيام (أول/آخر 3 أيام من غير Trend).
    أثر يوم الأسبوع = متوسط (الفعلي - Trend) لكل يوم أسبوع، متوسّط على صفر. Residual = الباقي.
    بترجّع القوايم + أثر كل يوم + قوة الموسمية + p-value (اختبار التبديل) مرتين:
    مرة بكل الأيام، ومرة من غير الأيام الصفرية (عشان نعرف لو الأثر سببه الأيام الصفرية بس)."""
    n = len(values)
    trend = [None] * n
    for i in range(3, n - 3):
        trend[i] = sum(values[i - 3:i + 4]) / 7
    detr = [(i, values[i] - trend[i]) for i in range(n) if trend[i] is not None]
    by_day = {}
    for i, x in detr:
        by_day.setdefault(dates[i].isoweekday(), []).append(x)
    raw_effect = {d: sum(v) / len(v) for d, v in by_day.items()}
    center = sum(raw_effect.values()) / len(raw_effect)
    effect = {d: e - center for d, e in raw_effect.items()}
    weekday_effect = [effect.get(dates[i].isoweekday()) if trend[i] is not None else None for i in range(n)]
    resid = [values[i] - trend[i] - weekday_effect[i] if trend[i] is not None else None for i in range(n)]

    # قوة الموسمية = نسبة التباين (بعد شيل الاتجاه) اللي بيفسّرها يوم الأسبوع، و p-value بالتبديل.
    xs = [x for _i, x in detr]
    labels = [dates[i].isoweekday() for i, _x in detr]
    strength, p_value = permutation_test(xs, labels)
    # نفس الاختبار من غير الأيام الصفرية: لو الأثر اختفى يبقى سببه الأيام الصفرية (أحد/ثلاثاء) مش نمط مبيعات
    act = [(x, dates[i].isoweekday()) for i, x in detr if not zero_flags[i]]
    strength_active, p_active = permutation_test([a for a, _ in act], [b for _, b in act])
    return {"trend": trend, "weekday_effect": weekday_effect, "residual": resid,
            "effect_by_day": effect, "strength": strength, "p_value": p_value,
            "strength_active": strength_active, "p_active": p_active, "n_active": len(act)}


def permutation_test(xs, labels):
    """بيخلط أسماء الأيام عشوائي 5000 مرة (seed ثابت) ويشوف كام مرة الصدفة تدّي قوة أكبر من الحقيقية.
    بيرجّع (قوة الموسمية، p-value). p صغير = الأثر مش صدفة."""
    strength = _weekday_strength(xs, labels)
    rng = random.Random(SEED)
    hits = 0
    for _ in range(N_PERMUTATIONS):
        shuffled = labels[:]
        rng.shuffle(shuffled)
        if _weekday_strength(xs, shuffled) >= strength:
            hits += 1
    return strength, (hits + 1) / (N_PERMUTATIONS + 1)


def _weekday_strength(xs, labels):
    """نسبة التباين اللي بيفسّرها تجميع القيم بأيام الأسبوع (0 إلى 1)."""
    mean_all = sum(xs) / len(xs)
    total = sum((x - mean_all) ** 2 for x in xs)
    groups = {}
    for x, d in zip(xs, labels):
        groups.setdefault(d, []).append(x)
    between = sum(len(g) * (sum(g) / len(g) - mean_all) ** 2 for g in groups.values())
    return between / total if total > 0 else 0.0


# ---------------------------------------------------------------------
# 6) تجميع كل حاجة لسلسلة واحدة
# ---------------------------------------------------------------------
def select_model(bt):
    """يختار الموديل: أقل MAE في الـ Backtest (بيحسب كل الأيام)، والتعادل بأقل MAPE."""
    ranked = sorted(bt["models"].items(), key=lambda kv: (round(kv[1]["mae"], 6), kv[1]["mape"] if kv[1]["mape"] is not None else 1e9))
    return ranked[0][0], [name for name, _ in ranked]


def accuracy_label(wape):
    """تصنيف الدقة بقاعدة عملية معلنة (مش علمية): WAPE أقل من 20% مقبولة، 20 إلى 40% متوسطة، أكتر من 40% ضعيفة."""
    if wape is None:
        return "غير متاحة"
    return "مقبولة" if wape < 20 else ("متوسطة" if wape < 40 else "ضعيفة")


def run_series(series_name, values, dates, zero_flags):
    """كل الحساب لسلسلة واحدة: Backtest، اختيار الموديل، النطاق، التوقع، المكونات. بترجّع قاموس نتايج."""
    n = len(values)
    bt = backtest(values, dates)
    best, ranking = select_model(bt)
    train_n = bt["train_n"]
    unit = SERIES[series_name][2]

    # فحص تاني للموديلات: MAE من نافذة متحركة على كل التاريخ (مش بيتحكّم في الاختيار)
    roll_mae = {}
    for name, (fn, _l, _d) in MODELS.items():
        errs = rolling_errors(fn, values, dates, target_limit=n)
        roll_mae[name] = sum(abs(e) for (_o, _h, e) in errs) / len(errs)

    best_fn = MODELS[best][0]
    # (أ) نطاق مبني على أخطاء فترة التدريب بس -> نقيس عليه التغطية الفعلية في الاختبار (بدون غش)
    train_errs = rolling_errors(best_fn, values, dates, target_limit=train_n)
    t_lo, t_hi = interval_offsets(train_errs)
    test_preds = bt["models"][best]["preds"]
    test_band = [make_band(p, t_lo, t_hi) for p in test_preds]
    covered = [lo <= a <= hi for a, (lo, hi) in zip(bt["test_values"], test_band)]
    # (ب) النطاق النهائي للتوقع الجاي: من أخطاء كل التاريخ
    all_errs = rolling_errors(best_fn, values, dates, target_limit=n)
    f_lo, f_hi = interval_offsets(all_errs)

    # التوقع الفعلي: نتدرّب على كل الـ 44 يوم
    import datetime as _dt
    future_dates = [dates[-1] + _dt.timedelta(days=k) for k in range(1, HORIZON + 1)]
    future_pred = best_fn(values, dates, future_dates)
    future_band = [make_band(p, f_lo, f_hi) for p in future_pred]

    comp = decompose(values, dates, zero_flags)
    naive_mae = bt["models"]["naive"]["mae"]
    best_m = bt["models"][best]
    return {
        "series_name": series_name, "unit": unit, "dates": dates, "values": values, "zero_flags": zero_flags,
        "bt": bt, "best": best, "ranking": ranking, "roll_mae": roll_mae,
        "train_err_count": len(train_errs), "all_err_count": len(all_errs),
        "test_band": test_band, "covered": covered, "test_offsets": (t_lo, t_hi),
        "offsets": (f_lo, f_hi), "future_dates": future_dates, "future_pred": future_pred, "future_band": future_band,
        "comp": comp, "naive_mae": naive_mae, "best_metrics": best_m,
        "improvement": 100 * (1 - best_m["mae"] / naive_mae) if naive_mae > 0 else None,
    }


# ---------------------------------------------------------------------
# الكتابة في القاعدة
# ---------------------------------------------------------------------
def write_results(cur, res):
    """يكتب نتايج سلسلة واحدة في جداول mart_s5 (الجداول اتعملت من ملفات sql/02..08)."""
    s = res["series_name"]
    dates, values, zero_flags = res["dates"], res["values"], res["zero_flags"]
    best = res["best"]
    table = SERIES[s][3]
    n = len(values)

    # الرسم الرئيسي: الفعلي (44 صف) + التوقع (14 صف)
    rows = [(d, "actual", round(v, 2), None, None, None, False, z) for d, v, z in zip(dates, values, zero_flags)]
    for d, p, (lo, hi) in zip(res["future_dates"], res["future_pred"], res["future_band"]):
        rows.append((d, "forecast", round(p, 2), round(lo, 2), round(hi, 2), best, True, False))
    execute_values(cur, f"INSERT INTO {SCHEMA}.{table} VALUES %s", rows)

    # مقارنة الموديلات
    bt = res["bt"]
    ranking = res["ranking"]
    rows = []
    for name, (_fn, label, desc) in MODELS.items():
        m = bt["models"][name]
        imp = 100 * (1 - m["mae"] / res["naive_mae"]) if res["naive_mae"] > 0 else None
        rows.append((s, name, label, desc, bt["train_n"], len(bt["test_dates"]), bt["test_dates"][0], bt["test_dates"][-1],
                     None if m["mape"] is None else round(m["mape"], 2), m["mape_days"], round(m["mae"], 2),
                     None if m["wape"] is None else round(m["wape"], 2), round(res["roll_mae"][name], 2),
                     None if imp is None else round(imp, 2), ranking.index(name) + 1, name == best))
    execute_values(cur, f"INSERT INTO {SCHEMA}.forecast_model_comparison VALUES %s", rows)

    # توقعات الاختبار (كل موديل × كل يوم اختبار)
    rows = []
    for name in MODELS:
        for k, (d, a) in enumerate(zip(bt["test_dates"], bt["test_values"])):
            p = bt["models"][name]["preds"][k]
            ape = round(100 * abs(a - p) / a, 2) if a > 0 else None
            if name == best:
                lo, hi = res["test_band"][k]
                rows.append((s, d, name, round(a, 2), round(p, 2), round(abs(a - p), 2), ape, round(lo, 2), round(hi, 2), res["covered"][k], True))
            else:
                rows.append((s, d, name, round(a, 2), round(p, 2), round(abs(a - p), 2), ape, None, None, None, False))
    execute_values(cur, f"INSERT INTO {SCHEMA}.forecast_backtest_daily VALUES %s", rows)

    # المكونات + أثر أيام الأسبوع
    comp = res["comp"]
    rows = [(s, dates[i], dates[i].isoweekday(), round(values[i], 2),
             None if comp["trend"][i] is None else round(comp["trend"][i], 2),
             None if comp["weekday_effect"][i] is None else round(comp["weekday_effect"][i], 2),
             None if comp["residual"][i] is None else round(comp["residual"][i], 2)) for i in range(n)]
    execute_values(cur, f"INSERT INTO {SCHEMA}.forecast_components VALUES %s", rows)
    rows = []
    for iso in range(1, 8):
        vals = [values[i] for i in range(n) if dates[i].isoweekday() == iso]
        zeros = sum(1 for i in range(n) if dates[i].isoweekday() == iso and zero_flags[i])
        eff = comp["effect_by_day"].get(iso)
        rows.append((s, iso, WEEKDAY_AR[iso], SORT_ORDER[iso], len(vals), zeros, round(sum(vals) / len(vals), 2),
                     None if eff is None else round(eff, 2)))
    execute_values(cur, f"INSERT INTO {SCHEMA}.forecast_weekday_effects VALUES %s", rows)

    # ملخص السلسلة (مصدر الكروت)
    m = res["best_metrics"]
    t_covered = sum(res["covered"])
    last_n = values[-HORIZON:]
    f_total = sum(res["future_pred"])
    p, pa = comp["p_value"], comp["p_active"]
    if p < 0.05 and pa < 0.05:
        verdict = (f"أثر يوم الأسبوع ظاهر حتى من غير الأيام الصفرية (p = {pa:.3f})، بس على 6 أسابيع فقط؛ اعتبره مؤشر مش قاعدة.")
    elif p < 0.05:
        verdict = (f"أثر يوم الأسبوع ظاهر لما نحسب كل الأيام (p = {p:.3f}) لكنه بيضعف لو شلنا الأيام الصفرية (p = {pa:.2f})؛ "
                   "يعني جزء كبير منه سببه إن بعض أيام الأحد والثلاثاء مفيهاش حركة خالص. مؤشر ضعيف مش قاعدة مؤكدة.")
    else:
        verdict = (f"أثر يوم الأسبوع مش مميّز عن الصدفة (p = {p:.2f})؛ متعتمدش عليه.")
    verdict += " ومفيش أي موسمية شهرية أو سنوية تتقدّر من 44 يوم."
    interval_method = (f"النطاق = التوقع + كوانتايل 2.5% و97.5% من أخطاء توقع حقيقية (نافذة متحركة، {res['all_err_count']} خطأ). "
                       "مش صيغة نظرية: بيتحسب من الأخطاء اللي حصلت فعلًا لما الموديل اتجرّب على التاريخ.")
    horizon_reason = (f"التوقع {HORIZON} يوم بس: ده الأفق اللي اتعمله Backtest، وهو تلت التاريخ تقريبًا (44 يوم). "
                      "أبعد من كده مفيش داتا نتأكد بيها، والمناسبات (مواسم، سبوع، أعياد) مش معروفة للموديل.")
    execute_values(cur, f"INSERT INTO {SCHEMA}.forecast_summary VALUES %s", [(
        s, SERIES[s][1], SERIES[s][2], dates[0], dates[-1], n, sum(zero_flags), round(sum(values), 2),
        bt["train_n"], len(bt["test_dates"]), best, MODELS[best][1],
        None if m["mape"] is None else round(m["mape"], 2), m["mape_days"], round(m["mae"], 2),
        None if m["wape"] is None else round(m["wape"], 2), round(res["naive_mae"], 2),
        None if res["improvement"] is None else round(res["improvement"], 2), accuracy_label(m["wape"]),
        LEVEL, interval_method, res["all_err_count"], round(res["offsets"][0], 2), round(res["offsets"][1], 2),
        t_covered, round(100 * t_covered / len(res["covered"]), 2),
        res["future_dates"][0], res["future_dates"][-1], HORIZON, round(f_total, 2), round(sum(last_n), 2),
        round(100 * (f_total / sum(last_n) - 1), 2) if sum(last_n) > 0 else None,
        round(100 * comp["strength"], 2), round(p, 4), round(pa, 4), verdict, horizon_reason)])


def print_report(res):
    """طباعة سريعة للنتايج (للتشغيل --dry وللمراجعة)."""
    s = res["series_name"]
    print(f"\n===== {s} | n={len(res['values'])} | selected={res['best']} | ranking={res['ranking']}")
    for name in MODELS:
        m = res["bt"]["models"][name]
        print(f"  {name:18} MAE={m['mae']:10.2f}  MAPE={m['mape']:7.2f}% ({m['mape_days']}d)  WAPE={m['wape']:6.2f}%  rollingMAE={res['roll_mae'][name]:10.2f}")
    print(f"  interval offsets (train-only)={tuple(round(x, 1) for x in res['test_offsets'])}  coverage={sum(res['covered'])}/{len(res['covered'])}")
    print(f"  interval offsets (all)={tuple(round(x, 1) for x in res['offsets'])}  errors={res['all_err_count']}")
    print(f"  forecast total {HORIZON}d={sum(res['future_pred']):.2f}  last {HORIZON}d actual={sum(res['values'][-HORIZON:]):.2f}")
    print(f"  seasonality strength={res['comp']['strength']:.3f} p={res['comp']['p_value']:.4f} | active-only p={res['comp']['p_active']:.4f} (n={res['comp']['n_active']})")


def main():
    dry = "--dry" in sys.argv
    conn = connect()
    cur = conn.cursor()
    dates, _weekdays, sales, orders, zero_flags = read_series(cur)
    data = {"daily_sales": sales, "daily_orders": orders}
    for series_name, values in data.items():
        res = run_series(series_name, values, dates, zero_flags)
        print_report(res)
        if not dry:
            write_results(cur, res)
    if dry:
        conn.rollback()
    else:
        conn.commit()
        print("\nتمام: اتكتبت جداول forecast_* في mart_s5")
    cur.close()
    conn.close()


if __name__ == "__main__":
    main()

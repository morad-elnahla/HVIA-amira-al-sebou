# معمارية المشروع (Architecture)

## الـ pipeline
```
data/raw/*.sql  (الداتا الأصلية)
     │  1) load
     ▼
 public            الأصل: 42 جدول. ما بيتلمسش أبدًا
     │  2) profile  (قراءة فقط)  ──► reports/profiling/   (94 مشكلة)
     │  3) clean    (بدون حذف)   ──► reports/cleaning/    (Repair Log + Lineage)
     ▼
 clean + audit     clean = نسخة نضيفة + علامات + views  |  audit = سجل التصليحات والفحوصات
     │
     ├──► mart      App 1 + App 2   (SQL)                      18 جدول ┐
     ├──► mart_s4   App 3 + App 4   (SQL)                      19 جدول ├─► 4) checks ─► 5) export ─► web/public/data/*.csv (48 ملف)
     └──► mart_s5   App 5           (SQL + Python)             12 جدول ┘                                   │
                                                                                                           ▼
                                                                                              web/  (React: بيعرض بس)
```
كل `mart` بتقرا من `clean` مباشرة (مش من mart تانية). والأمر كله: `bash run_pipeline.sh`.

## وظيفة كل طبقة
| الطبقة | بتعمل إيه | قواعدها |
|--------|-----------|----------|
| `public` | الداتا الأصلية زي ما جت | ممنوع التعديل. بصمة md5 قبل = بعد |
| `clean` | نفس الجداول (نفس عدد الصفوف) + أعمدة `*_clean` و`*_normalized` و`*_original` وعلامات (`cost_known`, `flag_outlier`...) + views جاهزة للتحليل | صفر حذف. ما بتتعدّلش بعد خطوة التنضيف |
| `audit` | `repair_log` و`validation_results`: كل تصليح ومشكلة ISS-xxx | توثيق |
| `mart` | جداول App 1 و 2: المبيعات، التحصيل، الربح، الأسعار | الموقع بيعرض من غير حساب |
| `mart_s4` | جداول App 3 و 4: RFM، الاحتفاظ، الخزنة وصيغها وتطابقها | زي بعض |
| `mart_s5` | `forecast_*` (توقع + Backtest + نطاق + مكونات)، `anomaly_alerts` و`anomaly_summary`، `app5_reconciliation_checks` | جداول فعلية، مش views |
| `web/public/data/*.csv` | كل جدول mart بملف CSV (UTF-8 مع BOM) وعدد صفوفه = عدد صفوف الجدول | ده الواجهة الوحيدة بين الداتا والموقع |
| `web/` | بيرسم الصفحات من CSV بس: فلترة وترتيب وعرض | الأرقام كلها جاية من القاعدة |

## داخل App 5 (`pipeline/05_forecast_anomalies`)
```
build_structure.sql ─► series_daily (44 يوم، الأيام الفاضية = 0) + جداول فاضية + تنبيهات قواعد العمل
forecasting.py      ─► forecast_daily_sales / forecast_daily_orders / forecast_model_comparison
                       forecast_backtest_daily / forecast_components / forecast_weekday_effects / forecast_summary
anomalies.py        ─► تنبيهات إحصائية في anomaly_alerts
build_final.sql     ─► anomaly_summary + app5_reconciliation_checks (آخر حاجة)
```
- **SQL** بيبني الجداول ويحسب اللي ينفع يتحسب بـ SQL. **Python** (من غير مكتبات تقيلة ومن غير Classes) للموديلات والـ Backtest والنطاق والتنبيهات الإحصائية.

## ضمانات
- **ما بنلمسش public/clean/audit:** عند بناء كل mart بنسجّل (عدد الصفوف + md5) لكل جدول وبنقارن في الآخر: 91 جدول (public 42 + clean 42 + audit 7)، 0 تغيير.
- **كل خطوة بتقف لو فيه فحص فاشل:** `run_pipeline.sh` بيقف لو أي فحص في audit أو أي mart مش PASS.
- **قابل للإعادة:** التشغيل بيبني القاعدة من الصفر، والـ CSV الناتجة بتطابق (SHA-256) اللي الموقع بيختبرها بـ `npm test`.
- **كل رقم من استعلام:** كل جدول فيه ملف SQL بتعليق عربي "بيحسب إيه ولييه".
- **التتبع:** كل تنبيه ليه `source_table` و`source_ref` ترجّعه لصف في clean.

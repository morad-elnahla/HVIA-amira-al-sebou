-- =====================================================================
-- mart_s5.anomaly_summary | ملخص التنبيهات (صف لكل نوع × خطورة)
-- بيحسب إيه؟  عدد التنبيهات وإجمالي قيمتها (للأنواع اللي بالجنيه) وأول وآخر تاريخ، لكل نوع وخطورة.
-- ليه؟       كروت الصفحة وفلتر النوع/الخطورة من غير ما الواجهة تعدّ. (يتشغّل بعد anomalies.py)
-- ملاحظة:    total_value_egp بيتجمّع على نفس النوع فقط؛ متجمعش أنواع مختلفة مع بعض
--            (مبلغ الخزنة 3 مليون مش مبيعات).
-- =====================================================================
CREATE TABLE mart_s5.anomaly_summary AS
SELECT alert_layer, alert_type, alert_type_ar, severity, severity_ar,
       count(*)::int AS alerts_count,
       sum(value) FILTER (WHERE value_unit = 'EGP') AS total_value_egp,
       min(alert_date) AS first_date, max(alert_date) AS last_date,
       CASE severity WHEN 'high' THEN 1 WHEN 'medium' THEN 2 ELSE 3 END AS severity_order
FROM mart_s5.anomaly_alerts
GROUP BY alert_layer, alert_type, alert_type_ar, severity, severity_ar
ORDER BY severity_order, alert_layer, alert_type;

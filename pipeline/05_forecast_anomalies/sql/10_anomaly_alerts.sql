-- =====================================================================
-- mart_s5.anomaly_alerts | جدول التنبيهات الموحّد (شذوذ قواعد العمل من SQL + شذوذ إحصائي من بايثون)
-- بيحسب إيه؟  كل تنبيه = صف واحد: النوع، الخطورة، الجدول المصدر، المرجع (رقم فاتورة/عميل/صف)،
--            الوصف، القيمة، المتوقع، والانحراف. الملف ده بيبني الجدول وبيملّي تنبيهات قواعد العمل (6 أنواع).
--            تنبيهات السلاسل اليومية (إحصائي) بتتضاف بعد كده من anomalies.py.
-- ليه؟       مكان واحد لكل حاجة "مش منطقية"، وكل تنبيه ليه مصدر تقدر ترجعله في clean.
-- تحذير:      التنبيه = للمراجعة، مش حكم إن في خطأ. مفيش أي داتا اتعدّلت.
-- القواعد (كلها محسوبة من clean مباشرة، ومقارنة بأرقام المراحل اللي فاتت في 99_reconciliation_checks):
--   1) customer_burst         : عميل بـ 10 فواتير غير ملغاة أو أكتر (التاني بعده 5).
--   2) large_order            : فاتورة غير ملغاة total >= 5,000. عالية >= 20,000، متوسطة >= 10,000.
--   3) price_outlier          : سعر بند بعيد عن الوسيط المرجعي للمنتج (>= 1.5× أو <= 0.5×، وللمرجع 3 بنود فأكتر).
--                               عالية: 10× أو أكتر / 0.1× أو أقل (غالبًا غلط وحدة)، متوسطة: 3× / ثلث.
--   4) treasury_*             : خزنة 1,000,000 (عالية) و -250 (متوسطة) و صفر (منخفضة) من علامات المرحلة 2.
--   5) cost_above_price       : بند تكلفة وحدته > سعر بيعه. متوسطة لو الخسارة >= 50 ج.م، غير كده منخفضة.
--   6) cancelled_no_replacement: فاتورة ملغاة من غير بديلة. عالية >= 10,000، متوسطة >= 4,000.
-- =====================================================================
CREATE TABLE mart_s5.anomaly_alerts (
    alert_id           int GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    alert_layer        text NOT NULL CHECK (alert_layer IN ('statistical','business_rule')),
    alert_type         text NOT NULL,
    alert_type_ar      text NOT NULL,
    severity           text NOT NULL CHECK (severity IN ('high','medium','low')),
    severity_ar        text NOT NULL,
    source_table       text NOT NULL,           -- الجدول في clean (أو mart_s5.series_daily للأيام الصفرية)
    source_ref         text NOT NULL,           -- المرجع: رقم الفاتورة / customer_id / id الصف / التاريخ
    source_row_id      int,                     -- id الصف في الجدول المصدر (لو في)
    alert_date         date,
    series_name        text,                    -- daily_sales / daily_orders للتنبيهات الإحصائية
    description_ar     text NOT NULL,
    value              numeric(16,2),
    value_unit         text,                    -- EGP / orders / invoices
    expected_value     numeric(16,2),           -- المتوقع أو المرجع (لو في)
    deviation          numeric(16,2),           -- value - expected_value
    score              numeric(10,2),           -- الدرجة: robust_z أو x_median أو x_reference
    score_label        text,
    detection_rule_ar  text NOT NULL,
    possible_reason_ar text NOT NULL,
    review_note_ar     text NOT NULL DEFAULT 'تنبيه للمراجعة، مش حكم إن في خطأ.'
);

-- ---------- 1) عميل بفواتير كتير جدًا ----------
INSERT INTO mart_s5.anomaly_alerts
    (alert_layer, alert_type, alert_type_ar, severity, severity_ar, source_table, source_ref, source_row_id,
     alert_date, description_ar, value, value_unit, expected_value, deviation, score, score_label,
     detection_rule_ar, possible_reason_ar)
SELECT 'business_rule', 'customer_burst', 'عميل بفواتير كتيرة', 'medium', 'متوسطة',
       'clean.invoices_active', 'customer_id=' || a.customer_id, a.customer_id,
       a.last_day,
       'العميل id ' || a.customer_id || ' (' || coalesce(c.name_clean, '') || '): ' || a.n || ' فاتورة في ' || a.days
         || ' أيام مختلفة بإجمالي ' || to_char(a.total_sum, 'FM999,999,990.00') || ' ج.م.',
       a.total_sum, 'EGP', NULL, NULL, a.n, 'invoices_count',
       'عميل بـ 10 فواتير غير ملغاة أو أكتر في الفترة',
       'ممكن عميل بيشتري كتير فعلًا، أو حساب مجمّع بيتسجّل عليه مبيعات يومية (سؤال 11 في المرحلة 4). بيشوّه متوسط الفواتير للعميل.'
FROM (SELECT customer_id, count(*) AS n, count(DISTINCT (created_at AT TIME ZONE 'Africa/Cairo')::date) AS days,
             sum(total) AS total_sum, max((created_at AT TIME ZONE 'Africa/Cairo')::date) AS last_day
      FROM clean.invoices_active GROUP BY customer_id HAVING count(*) >= 10) a
JOIN clean.customers c ON c.id = a.customer_id;

-- ---------- 2) أوردرات كبيرة (5,000 فأكتر) ----------
INSERT INTO mart_s5.anomaly_alerts
    (alert_layer, alert_type, alert_type_ar, severity, severity_ar, source_table, source_ref, source_row_id,
     alert_date, description_ar, value, value_unit, expected_value, deviation, score, score_label,
     detection_rule_ar, possible_reason_ar)
WITH med AS (SELECT (percentile_cont(0.5) WITHIN GROUP (ORDER BY total))::numeric AS m FROM clean.invoices_active),
day_tot AS (SELECT (created_at AT TIME ZONE 'Africa/Cairo')::date AS d, sum(total) AS s FROM clean.invoices_active GROUP BY 1)
SELECT 'business_rule', 'large_order', 'أوردر كبير',
       CASE WHEN i.total >= 20000 THEN 'high' WHEN i.total >= 10000 THEN 'medium' ELSE 'low' END,
       CASE WHEN i.total >= 20000 THEN 'عالية' WHEN i.total >= 10000 THEN 'متوسطة' ELSE 'منخفضة' END,
       'clean.invoices_active', i.number, i.id, dd.d,
       'فاتورة ' || i.number || ' بقيمة ' || to_char(i.total, 'FM999,999,990.00') || ' ج.م ('
         || round(i.total / med.m, 1) || ' ضعف الوسيط).',
       i.total, 'EGP', round(med.m, 2), round(i.total - med.m, 2), round(i.total / med.m, 2), 'x_median',
       'فاتورة غير ملغاة total >= 5,000 (عالية >= 20,000، متوسطة >= 10,000)',
       'تمثّل ' || round(100 * i.total / dt.s, 1) || '% من مبيعات يومها. ممكن توريدة/باقة كبيرة حقيقية أو خطأ إدخال مبلغ.'
FROM clean.invoices_active i
CROSS JOIN med
CROSS JOIN LATERAL (SELECT (i.created_at AT TIME ZONE 'Africa/Cairo')::date AS d) dd
JOIN day_tot dt ON dt.d = dd.d
WHERE i.total >= 5000;

-- ---------- 3) أسعار بيع بعيدة عن المرجع (غلط وحدة غالبًا) ----------
INSERT INTO mart_s5.anomaly_alerts
    (alert_layer, alert_type, alert_type_ar, severity, severity_ar, source_table, source_ref, source_row_id,
     alert_date, description_ar, value, value_unit, expected_value, deviation, score, score_label,
     detection_rule_ar, possible_reason_ar)
WITH base AS (
    SELECT ii.id AS line_id, ii.product_id, ii.product_name_clean, ii.unit_sale_price, ii.quantity,
           i.number AS invoice_number, (i.created_at AT TIME ZONE 'Africa/Cairo')::date AS d
    FROM clean.invoice_items ii JOIN clean.invoices_active i ON i.id = ii.invoice_id
    WHERE ii.product_id IS NOT NULL
),
ref AS (
    SELECT product_id, count(*) AS n, (percentile_cont(0.5) WITHIN GROUP (ORDER BY unit_sale_price))::numeric AS ref_price
    FROM base GROUP BY product_id HAVING count(*) >= 3
)
SELECT 'business_rule', 'price_outlier', 'سعر بيع شاذ',
       CASE WHEN b.unit_sale_price >= 10 * r.ref_price OR b.unit_sale_price <= 0.1 * r.ref_price THEN 'high'
            WHEN b.unit_sale_price >= 3 * r.ref_price  OR b.unit_sale_price <= r.ref_price / 3 THEN 'medium' ELSE 'low' END,
       CASE WHEN b.unit_sale_price >= 10 * r.ref_price OR b.unit_sale_price <= 0.1 * r.ref_price THEN 'عالية'
            WHEN b.unit_sale_price >= 3 * r.ref_price  OR b.unit_sale_price <= r.ref_price / 3 THEN 'متوسطة' ELSE 'منخفضة' END,
       'clean.invoice_items', b.invoice_number || ' / بند ' || b.line_id, b.line_id, b.d,
       b.product_name_clean || ': سعر الوحدة ' || to_char(b.unit_sale_price, 'FM999,990.00') || ' مقابل مرجع ' || to_char(r.ref_price, 'FM999,990.00')
         || ' (' || round(b.unit_sale_price / r.ref_price, 2) || '×).',
       b.unit_sale_price, 'EGP', round(r.ref_price, 2), round(b.unit_sale_price - r.ref_price, 2),
       round(b.unit_sale_price / r.ref_price, 2), 'x_reference',
       'سعر البند >= 1.5× أو <= 0.5× وسيط سعر نفس المنتج (3 بنود فأكتر). عالية: 10× أو 0.1×، متوسطة: 3× أو ثلث',
       CASE WHEN b.unit_sale_price >= 10 * r.ref_price OR b.unit_sale_price <= 0.1 * r.ref_price
            THEN 'فرق كبير جدًا: غالبًا غلط وحدة أو خانة (مثلًا سعر القطعة بدل سعر الكرتونة)، أو منتج متباع بأسماء مختلفة.'
            ELSE 'ممكن خصم/زيادة مقصودة أو اختلاف مقاس/باقة تحت نفس الاسم.' END
FROM base b JOIN ref r USING (product_id)
WHERE b.unit_sale_price >= 1.5 * r.ref_price OR b.unit_sale_price <= 0.5 * r.ref_price;

-- ---------- 4) مبالغ الخزنة (من علامات المرحلة 2) ----------
INSERT INTO mart_s5.anomaly_alerts
    (alert_layer, alert_type, alert_type_ar, severity, severity_ar, source_table, source_ref, source_row_id,
     alert_date, description_ar, value, value_unit, expected_value, deviation, score, score_label,
     detection_rule_ar, possible_reason_ar)
SELECT 'business_rule',
       CASE WHEN t.amount = 1000000 THEN 'treasury_outlier_amount' WHEN t.amount < 0 THEN 'treasury_negative_amount' ELSE 'treasury_zero_amount' END,
       CASE WHEN t.amount = 1000000 THEN 'خزنة: مبلغ مليون' WHEN t.amount < 0 THEN 'خزنة: مبلغ سالب' ELSE 'خزنة: مبلغ صفر' END,
       CASE WHEN t.amount = 1000000 THEN 'high' WHEN t.amount < 0 THEN 'medium' ELSE 'low' END,
       CASE WHEN t.amount = 1000000 THEN 'عالية' WHEN t.amount < 0 THEN 'متوسطة' ELSE 'منخفضة' END,
       'clean.treasury_additions', 'treasury_additions.id=' || t.id, t.id,
       (t.created_at AT TIME ZONE 'Africa/Cairo')::date,
       'إضافة خزنة id ' || t.id || ' بمبلغ ' || to_char(t.amount, 'FM9,999,990.00') || ' ج.م، السبب: ' || coalesce(t.reason_clean, t.reason) || '.',
       t.amount, 'EGP', NULL, NULL, NULL, NULL,
       CASE WHEN t.amount = 1000000 THEN 'علامة flag_outlier من المرحلة 2 (مبلغ 1,000,000)'
            WHEN t.amount < 0 THEN 'علامة flag_suspicious: مبلغ سالب (-250)' ELSE 'علامة flag_suspicious: مبلغ صفر' END,
       CASE WHEN t.amount = 1000000 THEN 'غالبًا خطأ إدخال (أصفار زيادة)؛ بيضخّم رصيد الخزنة بـ 3 مليون. محتاج تأكيد المبلغ الحقيقي.'
            WHEN t.amount < 0 THEN 'ممكن تصحيح لإضافة سابقة أو خطأ إدخال.'
            WHEN t.id = 1 THEN 'ده صف "رصيد أول المدة" بصفر؛ غالبًا مقصود (سؤال 6 في المرحلة 4).' ELSE 'إضافة بدون مبلغ: ممكن إدخال ناقص.' END
FROM clean.treasury_additions t
WHERE t.flag_outlier OR t.flag_suspicious;

-- ---------- 5) بنود تكلفتها أعلى من سعرها ----------
INSERT INTO mart_s5.anomaly_alerts
    (alert_layer, alert_type, alert_type_ar, severity, severity_ar, source_table, source_ref, source_row_id,
     alert_date, description_ar, value, value_unit, expected_value, deviation, score, score_label,
     detection_rule_ar, possible_reason_ar)
SELECT 'business_rule', 'cost_above_price', 'تكلفة أعلى من السعر',
       CASE WHEN ip.quantity * (ip.unit_cost_price - ip.unit_sale_price) >= 50 THEN 'medium' ELSE 'low' END,
       CASE WHEN ip.quantity * (ip.unit_cost_price - ip.unit_sale_price) >= 50 THEN 'متوسطة' ELSE 'منخفضة' END,
       'clean.invoice_items', i.number || ' / بند ' || ip.id, ip.id,
       (i.created_at AT TIME ZONE 'Africa/Cairo')::date,
       ip.product_name_clean || ': بيع بـ ' || to_char(ip.unit_sale_price, 'FM999,990.00') || ' وتكلفته ' || to_char(ip.unit_cost_price, 'FM999,990.00')
         || ' للوحدة (الكمية ' || trim(trailing '.' FROM trim(trailing '0' FROM ip.quantity::text)) || '، خسارة ' || to_char(ip.quantity * (ip.unit_cost_price - ip.unit_sale_price), 'FM999,990.00') || ' ج.م).',
       ip.unit_sale_price, 'EGP', ip.unit_cost_price, ip.unit_sale_price - ip.unit_cost_price, NULL, NULL,
       'بند تكلفة وحدته (معروفة) > سعر بيع الوحدة، في فاتورة غير ملغاة',
       'ممكن بيع بخسارة مقصود (عرض)، أو تكلفة تدريبية/غلط في الكتالوج (ISS-087/088).'
FROM clean.invoice_items_profit ip JOIN clean.invoices_active i ON i.id = ip.invoice_id
WHERE ip.cost_known AND ip.unit_cost_price > ip.unit_sale_price;

-- ---------- 6) فواتير ملغاة بدون بديلة ----------
INSERT INTO mart_s5.anomaly_alerts
    (alert_layer, alert_type, alert_type_ar, severity, severity_ar, source_table, source_ref, source_row_id,
     alert_date, description_ar, value, value_unit, expected_value, deviation, score, score_label,
     detection_rule_ar, possible_reason_ar)
SELECT 'business_rule', 'cancelled_no_replacement', 'فاتورة ملغاة بدون بديلة',
       CASE WHEN i.total >= 10000 THEN 'high' WHEN i.total >= 4000 THEN 'medium' ELSE 'low' END,
       CASE WHEN i.total >= 10000 THEN 'عالية' WHEN i.total >= 4000 THEN 'متوسطة' ELSE 'منخفضة' END,
       'clean.invoices', i.number, i.id, (i.created_at AT TIME ZONE 'Africa/Cairo')::date,
       'فاتورة ملغاة ' || i.number || ' بقيمة ' || to_char(i.total, 'FM999,999,990.00') || ' ج.م ومفيش فاتورة بديلة ليها.',
       i.total, 'EGP', NULL, NULL, NULL, NULL,
       'فاتورة status = CANCELLED ومفيش replaced_by_invoice_id ولا replaces_invoice_id',
       CASE WHEN i.total = 0 THEN 'فاتورة بقيمة صفر ملغاة: غالبًا فاتورة تجريبية أو فاضية.'
            ELSE 'ممكن خسارة مبيعات حقيقية أو تصحيح إدخال اتعمل من غير فاتورة بديلة مربوطة (سؤال 8 في المرحلة 3).' END
FROM clean.invoices i
WHERE i.status = 'CANCELLED' AND i.replaced_by_invoice_id IS NULL AND i.replaces_invoice_id IS NULL;

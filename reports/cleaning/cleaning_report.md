# تقرير التنضيف - المرحلة 2 (HVIA Task 04 - أميرة السبوع)

كل رقم هنا طالع من استعلام فعلي (audit.repair_log و audit.validation_results). الأصل في `public` ما اتلمسش، والنسخة النضيفة في `clean`.

## 1) معايير القبول

| المعيار | النتيجة |
|---------|---------|
| عدد الصفوف في clean = public لكل جدول (صفر حذف) | 42 من 42 جدول PASS |
| كل مشاكل High اتصلّحت/اتعلّمت وليها صف في repair_log | 14 من 14 |
| فحوصات المرحلة 1 اتشغّلت تاني (قبل/بعد) | PASS: 214، FAIL: 0، مشاكل متروكة (OPEN/NO_ACTION): 60 |
| الحسابات المالية للفواتير سليمة (7 قواعد) | 7 من 7 PASS |
| public ما اتعدّلش (بصمة md5 قبل = بعد) | 42 من 42 جدول PASS |
| القيم الأصلية محفوظة في clean (بصمة الأعمدة الأصلية) | 43 من 43 فحص PASS |

## 2) تغطية الـ 94 مشكلة من المرحلة 1

| الخطورة | APPLIED (اتصلّحت/اتعلّمت) | OPEN (محتاج قرار) | NO_ACTION (متوثّقة/لا تحتاج) |
|---------|----------------------------|--------------------|-------------------------------|
| High | 14 | 0 | 0 |
| Med | 13 | 14 | 6 |
| Low | 7 | 10 | 30 |

المشاكل المفتوحة بالتفصيل في `open_issues.md`.

## 3) الأرقام المالية: قبل (public) وبعد (clean)

| الفحص | قبل | بعد | النتيجة |
|-------|-----|-----|---------|
| F01 إجمالي الفواتير (كل الحالات) | 1,088,639.22 | 1,088,639.22 | PASS |
| F02 إجمالي الفواتير غير الملغاة | 1,045,974.22 | 1,045,974.22 | PASS |
| F03 مجموع المدفوع في الفواتير | 926,047.50 | 926,047.50 | PASS |
| F04 مجموع المتبقي في الفواتير | 162,591.72 | 162,591.72 | PASS |
| F05 مجموع الخصومات | 9,456 | 9,456 | PASS |
| F06 مجموع line_total لبنود الفواتير | 1,098,095.22 | 1,098,095.22 | PASS |
| F07 مجموع كل الدفعات (clean.payments، بدون استبعاد) | 926,047.50 | 926,047.50 | PASS |
| F08 مجموع المصروفات | 714,650 | 714,650 | PASS |
| F09 مجموع الخزنة (من غير حذف أي مبلغ حتى 1,000,000) | 3,214,982.42 | 3,214,982.42 | PASS |
| F10 مجموع payments_effective = مجموع الدفعات - دفعات الفواتير الملغاة 5 و21 و39 | 923,747.50 | 923,747.50 | PASS |
| F11 تسوية: مجموع payments_effective = مجموع paid_amount للفواتير غير الملغاة | 923,747.50 | 923,747.50 | PASS |

ملحوظة: مجموع `payments_effective` أقل من مجموع الدفعات بمقدار الدفعات المكررة على الفواتير الملغاة (5 و21 و39)، وهو يساوي بالظبط مجموع `paid_amount` للفواتير غير الملغاة (F11).

## 4) قبل/بعد لكل مشكلة اتصلّحت أو اتعلّمت

`before` = عدد صفوف المشكلة في public، `after` = عدد الصفوف اللي لسه من غير معالجة في clean (المتوقع 0).

| ISS | الخطورة | الجدول.العمود (في clean) | الإجراء | صفوف | before | after | النتيجة | مثال قبل -> بعد |
|-----|---------|----------------|---------|------|--------|-------|---------|------------------|
| ISS-001 | Med | customers.name_clean | NULLIFY | 11 | 11 | 0 | PASS | "" / "N/A" -> "NULL" / "NULL" |
| ISS-002 | High | customers.phone_is_valid | FLAG | 335 | 335 | 0 | PASS | "" / "TEST 010 00002" -> phone_is_valid=false / phone_is_valid=false |
| ISS-003 | Med | customers.email_clean | NULLIFY | 335 | 335 | 0 | PASS | "" / "" -> "NULL" / "NULL" |
| ISS-004 | Low | customers.notes_clean | NULLIFY | 102 | 102 | 0 | PASS | "" / " " -> "NULL" / "NULL" |
| ISS-006 | Low | customer_addresses.address_clean | NULLIFY | 111 | 111 | 0 | PASS | "" / "  " -> "NULL" / "NULL" |
| ISS-011 | High | invoice_items.cost_known | FLAG | 324 | 324 | 0 | PASS | item=5 cost=0.00 / item=24 cost=0.00 -> cost_known=false / cost_known=false |
| ISS-011 | High | invoice_items.line_profit | EXCLUDE_IN_VIEW | 324 | 324 | 0 | PASS | line_profit كان هيطلع = line_total (التكلفة … -> invoice_items_profit.line_profit = NULL لـ 3… |
| ISS-014 | Low | branches.phone_clean | NULLIFY | 2 | 2 | 0 | PASS | phone="00" address="" / phone="00" address="" -> phone_clean=NULL address_clean=NULL / phone_… |
| ISS-018 | Med | customers.name_clean | NORMALIZE | 22 | 22 | 0 | PASS | "فاطمة شريف " / "ليلى  عمر" -> "فاطمة شريف" / "ليلي عمر" |
| ISS-019 | Med | expenses.reason_clean | NORMALIZE | 3 | 3 | 0 | PASS | "من حساب عمر شمع اجمالي 9100  متبقي 4000" / … -> "من حساب عمر شمع اجمالي 9100 متبقي 4000" / "… |
| ISS-020 | Med | invoice_items.product_name_clean | NORMALIZE | 7 | 7 | 0 | PASS | "شنطه فاكيوم كبيرة + لف بوكس شفاف بالحشو + ط… -> "شنطه فاكيوم كبيرة + لف بوكس شفاف بالحشو + ط… |
| ISS-021 | Med | sales_people.name_clean | NORMALIZE | 1 | 1 | 0 | PASS | "أميره السبوع " -> "اميره السبوع" |
| ISS-022 | Med | treasury_additions.reason_clean | NORMALIZE | 1 | 1 | 0 | PASS | "تحصيل  فاتورة ب اسم خيال وخديجه" -> "تحصيل فاتورة ب اسم خيال وخديجه" |
| ISS-023 | Low | invoice_items.product_name_clean | NORMALIZE | 1 | 1 | 0 | PASS | "شنطه بوكس ٢حبل جواها ملاهي روز +سرة حمص روز… -> "شنطه بوكس 2حبل جواها ملاهي روز +سرة حمص روز… |
| ISS-024 | Low | products.name_clean | NORMALIZE | 1 | 1 | 0 | PASS | "شنطه بوكس ٢حبل جواها ملاهي روز +سرة حمص روز… -> "شنطه بوكس 2حبل جواها ملاهي روز +سرة حمص روز… |
| ISS-025 | Low | treasury_additions.reason_clean | NORMALIZE | 1 | 1 | 0 | PASS | "زياده يوم ٢٩/١٠" -> "زياده يوم 29/10" |
| ISS-030 | Med | customers.name_normalized | NORMALIZE | 127 | 127 | 0 | PASS | "ندى سمير" / "ليلى عمر" -> "ندي سمير" / "ليلي عمر" |
| ISS-031 | Med | invoice_items.product_name_normalized | NORMALIZE | 9 | 9 | 0 | PASS | "طارة كبيرة" / "طارة كبيرة" -> "طاره كبيره" / "طاره كبيره" |
| ISS-032 | Med | products.name_normalized | NORMALIZE | 2 | 2 | 0 | PASS | "طارة كبيرة" / "طاره كبيره" -> "طاره كبيره" / "طاره كبيره" |
| ISS-033 | Med | sales_people.name_normalized | NORMALIZE | 2 | 2 | 0 | PASS | "أميره السبوع " / "أميره السبوع" -> "اميره السبوع" / "اميره السبوع" |
| ISS-034 | Med | treasury_additions.reason_normalized | NORMALIZE | 8 | 8 | 0 | PASS | "زياده" / "زياده" -> "زياده" / "زياده" |
| ISS-043 | High | customers.name_normalized | NORMALIZE | 307 | 307 | 307 | PASS | "ندى سمير" / "محمود كريم" -> "ندي سمير" / "محمود كريم" |
| ISS-044 | High | customers.name_normalized | NORMALIZE | 322 | 37 | 37 | INFO | "ندى سمير" / "محمود كريم" -> "ندي سمير" / "محمود كريم" |
| ISS-053 | High | products.cost_price | NULLIFY | 11 | 11 | 0 | PASS | cost=-10.00 / cost=-10.00 -> cost=NULL / cost=NULL |
| ISS-054 | High | products.sale_price | NULLIFY | 11 | 11 | 0 | PASS | sale=-10.00 / sale=-10.00 -> sale=NULL / sale=NULL |
| ISS-055 | High | treasury_additions.flag_suspicious | FLAG | 4 | 4 | 0 | PASS | id=26 amount=-250.00 / id=56 amount=-250.00 -> flag_suspicious=true / flag_suspicious=true |
| ISS-057 | Med | treasury_additions.flag_suspicious | FLAG | 7 | 7 | 0 | PASS | id=1 amount=0.00 / id=22 amount=0.00 -> flag_suspicious=true / flag_suspicious=true |
| ISS-058 | High | products.cost_price | NULLIFY | 6 | 6 | 0 | PASS | cost=999999.99 / cost=999999.99 -> cost=NULL / cost=NULL |
| ISS-059 | High | products.sale_price | NULLIFY | 6 | 6 | 0 | PASS | sale=999999.99 / sale=999999.99 -> sale=NULL / sale=NULL |
| ISS-060 | High | treasury_additions.flag_outlier | FLAG | 3 | 3 | 0 | PASS | id=34 amount=1000000.00 / id=74 amount=10000… -> flag_outlier=true / flag_outlier=true |
| ISS-072 | High | products.price_diverges_from_sales | FLAG | 19 | 38 | 0 | PASS | catalog=13.07 / catalog=4.48 -> price_diverges_from_sales=true / price_diver… |
| ISS-079 | High | invoices.replaced_by_invoice_id | FLAG | 3 | 3 | 0 | PASS | inv=5 status=CANCELLED paid=1500.00 / inv=21… -> replaced_by_invoice_id=6 / replaced_by_invoi… |
| ISS-079 | High | invoices.replaces_invoice_id | FLAG | 3 | 3 | 0 | PASS | inv=6 status=NEW total=3500.00 / inv=22 stat… -> replaces_invoice_id=5 / replaces_invoice_id=… |
| ISS-080 | High | payments.is_duplicate_of_cancelled | FLAG | 3 | 3 | 0 | PASS | payment 6 on inv 5 amount=1500.00 / payment … -> is_duplicate_of_cancelled=true replacement_p… |
| ISS-080 | High | payments.is_duplicate_of_cancelled | EXCLUDE_IN_VIEW | 3 | 3 | 0 | PASS | clean.payments = 571 صف -> clean.payments_effective = 568 صف |
| ISS-091 | High | treasury_additions.flag_possible_double_count | FLAG | 66 | 66 | 0 | PASS | id=2 420.94 "من باقي اوردر حسن محمد فاتورة غ… -> flag_possible_double_count=true / flag_possi… |
| ISS-094 | Low | treasury_additions.flag_suspicious | FLAG | 1 | 1 | 0 | PASS | id=1 "رصيد اول المده" amount=0.00 -> flag_suspicious=true |

ملحوظات على الجدول: (1) ISS-072: عدد الصفوف = المنتجات المعلّمة، و before = البنود المتأثرة. (2) ISS-043 و ISS-044: المقصود إن ما يتغيّرش حاجة (قرار 1: ما ندمجش)، فـ before = after والنتيجة PASS/INFO معناها "العملاء فاضلين زي ما هما". (3) ISS-011 و ISS-080 ليهم سطرين: FLAG في الجدول و EXCLUDE_IN_VIEW في الـ view.

## 5) ملحوظات مهمة

- العملاء ما اتدمجوش (قرار 1). عدد الأسماء الفريدة بعد التوحيد: 37 اسم فقط لـ 335 عميل، يعني الاسم مش هوية. الهوية = `customers.id`.
- الخزنة: كل المبالغ زي الأصل (F09 = 3,214,982.42 بما فيها 1,000,000 × 3). العلامات فقط، والحكم للمرحلة 4.
- الفواتير والبنود: صفر فرق في أي مبلغ أو عميل أو مندوب أو حالة بين public و clean (تحقق في 05).

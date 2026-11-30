# Data Dictionary - طبقة clean

الجداول في `clean` = جداول `public` + الأعمدة الجديدة المذكورة هنا. أي عمود مش مذكور كـ "جديد" معناه نفس العمود الأصلي بنفس القيم.

## الأعمدة الجديدة

| الجدول | العمود | النوع | بيتحسب من | المعنى |
|--------|--------|-------|-----------|--------|
| branches | **phone_clean** | text | phone | تليفون الفرع. NULL لو '00' أو فاضي |
| branches | **address_clean** | text | address | عنوان الفرع. NULL لو فاضي |
| customer_addresses | **address_clean** | text | address | العنوان بعد التنضيف. NULL للفاضي/N/A |
| customers | **name_original** | text | name | نسخة من الاسم الأصلي زي ما هو |
| customers | **name_clean** | text | name | الاسم بعد التنضيف (أ/إ/آ->ا، ى->ي، من غير تشكيل/تطويل/مسافات زايدة، أرقام 0-9). NULL لو الاسم فاضي/N/A |
| customers | **name_normalized** | text | name | مفتاح مطابقة: name_clean + lower + ة->ه. للمطابقة فقط، مش هوية العميل (الهوية = id) |
| customers | **email_clean** | text | email | الإيميل بعد التنضيف. NULL لكل القيم الوهمية (كلها وهمية حاليًا) |
| customers | **notes_clean** | text | notes | الملاحظات بعد التنضيف. NULL للفاضي/N/A |
| customers | **phone_is_valid** | boolean | phone | true لو الرقم موبايل مصري صالح. false لكل TEST/N-A/000 (كلهم false حاليًا). التليفون الأصلي في phone |
| expenses | **reason_original** | text | reason | نسخة من السبب الأصلي |
| expenses | **reason_clean** | text | reason | السبب بعد التنضيف |
| expenses | **reason_normalized** | text | reason | مفتاح مطابقة للسبب |
| invoice_items | **product_name_original** | text | product_name | نسخة من اسم البند الأصلي |
| invoice_items | **product_name_clean** | text | product_name | اسم البند بعد التنضيف |
| invoice_items | **product_name_normalized** | text | product_name | مفتاح مطابقة لاسم البند |
| invoice_items | **cost_known** | boolean | unit_cost_price | false لو التكلفة صفر (مجهولة، 324 بند يدوي). لا تحسب ربح للصفوف دي (استخدم view invoice_items_profit) |
| invoices | **replaced_by_invoice_id** | integer | invoices + payments | للفاتورة الملغاة: رقم الفاتورة البديلة (نفس العميل والإجمالي). NULL لباقي الفواتير |
| invoices | **replaces_invoice_id** | integer | invoices + payments | للفاتورة البديلة: رقم الفاتورة الملغاة اللي حلّت محلها |
| payments | **is_duplicate_of_cancelled** | boolean | invoice_id, amount, paid_at | true لو الدفعة على فاتورة ملغاة واتكررت بنفس المبلغ على البديلة (3 دفعات). view payments_effective بيستبعدها |
| payments | **replacement_invoice_id** | integer | invoices.replaced_by_invoice_id | الفاتورة البديلة اللي اتكررت عليها الدفعة |
| payments | **replacement_payment_id** | integer | payments | الدفعة المقابلة على الفاتورة البديلة |
| products | **name_original** | text | name | نسخة من اسم المنتج الأصلي |
| products | **name_clean** | text | name | اسم المنتج بعد التنضيف |
| products | **name_normalized** | text | name | مفتاح مطابقة لاسم المنتج |
| products | **sale_price_original** | numeric | sale_price | سعر البيع الأصلي قبل ما القيم الوهمية تتحوّل NULL |
| products | **cost_price_original** | numeric | cost_price | التكلفة الأصلية قبل ما القيم الوهمية تتحوّل NULL |
| products | **price_is_placeholder** | boolean | sale_price, cost_price | true لو سعر البيع أو التكلفة كانت قيمة وهمية (-10 أو 999999.99). السعر الوهمي نفسه بقى NULL |
| products | **price_diverges_from_sales** | boolean | sale_price + invoice_items | true لو سعر الكتالوج بعيد أكتر من 10 أضعاف عن سعر البيع الفعلي في بند فاتورة. سعر الفاتورة هو الحقيقة |
| sales_people | **name_original** | text | name | نسخة من الاسم الأصلي |
| sales_people | **name_clean** | text | name | الاسم بعد التنضيف |
| sales_people | **name_normalized** | text | name | مفتاح مطابقة للاسم |
| treasury_additions | **reason_original** | text | reason | نسخة من السبب الأصلي |
| treasury_additions | **reason_clean** | text | reason | السبب بعد التنضيف |
| treasury_additions | **reason_normalized** | text | reason | مفتاح مطابقة للسبب |
| treasury_additions | **flag_outlier** | boolean | amount | true لو المبلغ >= 999999 (3 صفوف بقيمة 1,000,000). المبلغ ما اتغيّرش |
| treasury_additions | **flag_suspicious** | boolean | amount | true لو المبلغ <= 0 (4 سالب + 7 صفر). المبلغ ما اتغيّرش |
| treasury_additions | **flag_possible_double_count** | boolean | reason | true لو السبب فيه باقي/تحصيل/سداد: احتمال متسجل كمان في payments. الحكم للمرحلة 4 |

## أعمدة اتغيّرت قيمها (مش بس اتضافت)

| الجدول | العمود | التغيير |
|--------|--------|---------|
| products | sale_price | القيم الوهمية (-10 و999999.99) بقت NULL، والأصل في sale_price_original. العمود بقى يقبل NULL في clean بس |
| products | cost_price | نفس الكلام، والأصل في cost_price_original |

## Views

| View | المعنى |
|------|--------|
| clean.payments_effective | الدفعات من غير المكررة على الفواتير الملغاة. استخدمه لأي مجموع تحصيل |
| clean.invoices_active | الفواتير غير الملغاة (status <> CANCELLED). استخدمه للإيراد |
| clean.invoice_items_profit | البنود مع line_cost و line_profit (NULL لما cost_known = false) |
| clean.treasury_flag_summary | ملخص الخزنة حسب العلامات (outlier / suspicious / possible_double_count) |

## الجداول الكاملة للجداول اللي اتعدّلت

### clean.branches

| العمود | النوع | NULL؟ | جديد؟ |
|--------|-------|-------|-------|
| id | integer | NO |  |
| name | character varying | NO |  |
| address | text | NO |  |
| phone | character varying | NO |  |
| phones | json | NO |  |
| active | boolean | NO |  |
| archived | boolean | NO |  |
| created_at | timestamp with time zone | NO |  |
| phone_clean | text | YES | نعم |
| address_clean | text | YES | نعم |

### clean.customer_addresses

| العمود | النوع | NULL؟ | جديد؟ |
|--------|-------|-------|-------|
| id | integer | NO |  |
| customer_id | integer | NO |  |
| label | character varying | NO |  |
| address | text | NO |  |
| is_default | boolean | NO |  |
| address_clean | text | YES | نعم |

### clean.customers

| العمود | النوع | NULL؟ | جديد؟ |
|--------|-------|-------|-------|
| id | integer | NO |  |
| name | character varying | NO |  |
| phone | character varying | NO |  |
| email | character varying | NO |  |
| notes | text | NO |  |
| archived | boolean | NO |  |
| created_at | timestamp with time zone | NO |  |
| updated_at | timestamp with time zone | NO |  |
| name_original | text | YES | نعم |
| name_clean | text | YES | نعم |
| name_normalized | text | YES | نعم |
| email_clean | text | YES | نعم |
| notes_clean | text | YES | نعم |
| phone_is_valid | boolean | YES | نعم |

### clean.expenses

| العمود | النوع | NULL؟ | جديد؟ |
|--------|-------|-------|-------|
| id | integer | NO |  |
| amount | numeric | NO |  |
| reason | character varying | NO |  |
| notes | text | NO |  |
| created_by_id | integer | NO |  |
| branch_id | integer | YES |  |
| method | character varying | NO |  |
| created_at | timestamp with time zone | NO |  |
| reason_original | text | YES | نعم |
| reason_clean | text | YES | نعم |
| reason_normalized | text | YES | نعم |

### clean.invoice_items

| العمود | النوع | NULL؟ | جديد؟ |
|--------|-------|-------|-------|
| id | integer | NO |  |
| invoice_id | integer | NO |  |
| product_id | integer | YES |  |
| inventory_location_id | integer | YES |  |
| product_name | character varying | NO |  |
| manual_product | boolean | NO |  |
| quantity | numeric | NO |  |
| unit_sale_price | numeric | NO |  |
| unit_cost_price | numeric | NO |  |
| line_total | numeric | NO |  |
| price_override_reason | character varying | NO |  |
| price_review_status | character varying | NO |  |
| price_review_note | character varying | NO |  |
| price_review_action | character varying | NO |  |
| price_review_original_price | numeric | YES |  |
| price_reviewed_by_id | integer | YES |  |
| price_reviewed_at | timestamp with time zone | YES |  |
| product_name_original | text | YES | نعم |
| product_name_clean | text | YES | نعم |
| product_name_normalized | text | YES | نعم |
| cost_known | boolean | YES | نعم |

### clean.invoices

| العمود | النوع | NULL؟ | جديد؟ |
|--------|-------|-------|-------|
| id | integer | NO |  |
| number | character varying | NO |  |
| customer_id | integer | NO |  |
| created_by_id | integer | NO |  |
| branch_id | integer | YES |  |
| sales_person_id | integer | NO |  |
| supplier_id | integer | YES |  |
| is_supplier_importer | boolean | NO |  |
| party_type | character varying | YES |  |
| status | USER-DEFINED | NO |  |
| is_draft | boolean | NO |  |
| subtotal | numeric | NO |  |
| discount_type | character varying | NO |  |
| discount_value | numeric | NO |  |
| discount_amount | numeric | NO |  |
| discount_reason | character varying | NO |  |
| shipping_required | boolean | NO |  |
| shipping_price | numeric | NO |  |
| shipping_address | text | NO |  |
| shipping_receiver_name | character varying | NO |  |
| shipping_receiver_phone | character varying | NO |  |
| shipping_notes | text | NO |  |
| shipping_status | USER-DEFINED | YES |  |
| total | numeric | NO |  |
| paid_amount | numeric | NO |  |
| remaining_amount | numeric | NO |  |
| payment_status | USER-DEFINED | NO |  |
| due_date | date | YES |  |
| payment_notes | text | NO |  |
| notes | text | NO |  |
| cancel_reason | text | NO |  |
| cancelled_by_id | integer | YES |  |
| cancelled_at | timestamp with time zone | YES |  |
| version | integer | NO |  |
| created_at | timestamp with time zone | NO |  |
| updated_at | timestamp with time zone | NO |  |
| replaced_by_invoice_id | integer | YES | نعم |
| replaces_invoice_id | integer | YES | نعم |

### clean.payments

| العمود | النوع | NULL؟ | جديد؟ |
|--------|-------|-------|-------|
| id | integer | NO |  |
| receipt_number | character varying | NO |  |
| invoice_id | integer | NO |  |
| amount | numeric | NO |  |
| method | character varying | NO |  |
| notes | text | NO |  |
| recorded_by_id | integer | NO |  |
| paid_at | timestamp with time zone | NO |  |
| is_duplicate_of_cancelled | boolean | NO | نعم |
| replacement_invoice_id | integer | YES | نعم |
| replacement_payment_id | integer | YES | نعم |

### clean.products

| العمود | النوع | NULL؟ | جديد؟ |
|--------|-------|-------|-------|
| id | integer | NO |  |
| sku | character varying | NO |  |
| name | character varying | NO |  |
| category_id | integer | YES |  |
| sale_price | numeric | YES |  |
| cost_price | numeric | YES |  |
| active | boolean | NO |  |
| archived | boolean | NO |  |
| favorite | boolean | NO |  |
| image_url | character varying | YES |  |
| inventory_managed | boolean | NO |  |
| inventory_origin | character varying | NO |  |
| needs_setup | boolean | NO |  |
| low_stock_threshold | numeric | YES |  |
| created_at | timestamp with time zone | NO |  |
| updated_at | timestamp with time zone | NO |  |
| name_original | text | YES | نعم |
| name_clean | text | YES | نعم |
| name_normalized | text | YES | نعم |
| sale_price_original | numeric | YES | نعم |
| cost_price_original | numeric | YES | نعم |
| price_is_placeholder | boolean | YES | نعم |
| price_diverges_from_sales | boolean | YES | نعم |

### clean.sales_people

| العمود | النوع | NULL؟ | جديد؟ |
|--------|-------|-------|-------|
| id | integer | NO |  |
| branch_id | integer | YES |  |
| name | character varying | NO |  |
| phone | character varying | NO |  |
| active | boolean | NO |  |
| archived | boolean | NO |  |
| created_at | timestamp with time zone | NO |  |
| name_original | text | YES | نعم |
| name_clean | text | YES | نعم |
| name_normalized | text | YES | نعم |

### clean.treasury_additions

| العمود | النوع | NULL؟ | جديد؟ |
|--------|-------|-------|-------|
| id | integer | NO |  |
| amount | numeric | NO |  |
| method | character varying | NO |  |
| reason | character varying | NO |  |
| notes | text | NO |  |
| branch_id | integer | YES |  |
| created_by_id | integer | NO |  |
| created_at | timestamp with time zone | NO |  |
| reason_original | text | YES | نعم |
| reason_clean | text | YES | نعم |
| reason_normalized | text | YES | نعم |
| flag_outlier | boolean | YES | نعم |
| flag_suspicious | boolean | YES | نعم |
| flag_possible_double_count | boolean | YES | نعم |

## جداول نسخة مطابقة للأصل (من غير أي عمود جديد)

approval_requests، audit_logs، backup_records، business_rules، categories، importer_credit_payments، importer_credits، inventory_counts، inventory_locations، inventory_movements، inventory_stocks، inventory_transfers، invoice_versions، manual_product_suggestions، nexus_files، nexus_messages، nexus_records، nexus_sessions، notifications، partner_transactions، partners، payment_proofs، refunds، report_runs، sales_targets، scheduled_reports، supplier_importers، supplier_payments، supplier_purchase_items، supplier_purchases، system_settings، users

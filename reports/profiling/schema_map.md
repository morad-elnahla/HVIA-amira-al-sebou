# خريطة العلاقات بين الجداول (Schema Map)

اتولّدت من كتالوج PostgreSQL نفسه (مش من تخمين).

## 1) الصورة المبسّطة للجداول الأساسية

```
customers (1) ──< invoices (N) >── (1) sales_people ── (N..1) branches
customers (1) ──< customer_addresses (N)
invoices  (1) ──< invoice_items (N) >── (0..1) products        # product_id ممكن يكون NULL (بند يدوي)
invoices  (1) ──< payments (N)                                  # مجموع الدفعات = invoices.paid_amount
invoices  (1) ──< invoice_versions (N)                          # تاريخ تعديل الفاتورة (snapshot)
invoices  (1) ──< refunds (N)                                   # فاضي
expenses / treasury_additions  >── users, branches              # مفيش ربط بفاتورة
invoice_items (1) ──< manual_product_suggestions (N)            # اقتراحات ربط البنود اليدوية بمنتجات
```

روابط **مش معرّفة** كـ Foreign Key (ربط بالاسم/المعنى بس):

- `invoice_items.product_name` يقابل `products.name` (نص حر، ممكن يختلف).
- `treasury_additions.reason` ('باقي أوردر/تحصيل فاتورة') قد يقابل `payments` (مفيش مفتاح بينهم).
- `expenses.reason` ('مرتجع...') بيقابل مرتجعات، والجدول `refunds` فاضي.

## 2) كل الـ Foreign Keys المعرّفة فعلاً

| الجدول الابن | العمود | الجدول الأب | العمود |
|--------------|--------|-------------|--------|
| approval_requests | requested_by_id | users | id |
| approval_requests | reviewed_by_id | users | id |
| audit_logs | user_id | users | id |
| backup_records | created_by_id | users | id |
| business_rules | updated_by_id | users | id |
| customer_addresses | customer_id | customers | id |
| expenses | branch_id | branches | id |
| expenses | created_by_id | users | id |
| importer_credit_payments | credit_id | importer_credits | id |
| importer_credit_payments | recorded_by_id | users | id |
| importer_credits | created_by_id | users | id |
| importer_credits | importer_id | supplier_importers | id |
| inventory_counts | created_by_id | users | id |
| inventory_counts | location_id | inventory_locations | id |
| inventory_counts | product_id | products | id |
| inventory_locations | branch_id | branches | id |
| inventory_movements | created_by_id | users | id |
| inventory_movements | location_id | inventory_locations | id |
| inventory_movements | product_id | products | id |
| inventory_stocks | location_id | inventory_locations | id |
| inventory_stocks | product_id | products | id |
| inventory_transfers | created_by_id | users | id |
| inventory_transfers | from_location_id | inventory_locations | id |
| inventory_transfers | product_id | products | id |
| inventory_transfers | to_location_id | inventory_locations | id |
| invoice_items | inventory_location_id | inventory_locations | id |
| invoice_items | invoice_id | invoices | id |
| invoice_items | product_id | products | id |
| invoice_versions | changed_by_id | users | id |
| invoice_versions | invoice_id | invoices | id |
| invoices | branch_id | branches | id |
| invoices | cancelled_by_id | users | id |
| invoices | created_by_id | users | id |
| invoices | customer_id | customers | id |
| invoices | sales_person_id | sales_people | id |
| invoices | supplier_id | supplier_importers | id |
| manual_product_suggestions | created_by_id | users | id |
| manual_product_suggestions | invoice_id | invoices | id |
| manual_product_suggestions | invoice_item_id | invoice_items | id |
| manual_product_suggestions | product_id | products | id |
| manual_product_suggestions | reviewed_by_id | users | id |
| nexus_files | owner_user_id | users | id |
| nexus_messages | session_id | nexus_sessions | id |
| nexus_records | owner_user_id | users | id |
| nexus_sessions | owner_user_id | users | id |
| notifications | recipient_user_id | users | id |
| partner_transactions | branch_id | branches | id |
| partner_transactions | created_by_id | users | id |
| partner_transactions | partner_id | partners | id |
| payment_proofs | invoice_id | invoices | id |
| payment_proofs | payment_id | payments | id |
| payment_proofs | uploaded_by_id | users | id |
| payments | invoice_id | invoices | id |
| payments | recorded_by_id | users | id |
| products | category_id | categories | id |
| refunds | created_by_id | users | id |
| refunds | invoice_id | invoices | id |
| report_runs | scheduled_report_id | scheduled_reports | id |
| sales_people | branch_id | branches | id |
| sales_targets | sales_person_id | sales_people | id |
| supplier_importers | customer_id | customers | id |
| supplier_payments | purchase_id | supplier_purchases | id |
| supplier_payments | recorded_by_id | users | id |
| supplier_purchase_items | purchase_id | supplier_purchases | id |
| supplier_purchases | branch_id | branches | id |
| supplier_purchases | created_by_id | users | id |
| supplier_purchases | supplier_id | supplier_importers | id |
| treasury_additions | branch_id | branches | id |
| treasury_additions | created_by_id | users | id |
| users | branch_id | branches | id |

## 3) الجداول حسب المجموعة

### المبيعات (الأساس)

| الجدول | صفوف | أعمدة | Primary Key |
|--------|------|-------|-------------|
| customers | 335 | 8 | id |
| customer_addresses | 330 | 5 | id |
| sales_people | 6 | 7 | id |
| branches | 2 | 8 | id |
| invoices | 409 | 36 | id |
| invoice_items | 1213 | 17 | id |
| invoice_versions | 19 | 7 | id |
| products | 461 | 16 | id |
| categories | 0 | 6 | id |

### الفلوس

| الجدول | صفوف | أعمدة | Primary Key |
|--------|------|-------|-------------|
| payments | 571 | 8 | id |
| payment_proofs | 0 | 8 | id |
| refunds | 0 | 8 | id |
| expenses | 363 | 8 | id |
| treasury_additions | 115 | 8 | id |
| partners | 3 | 9 | id |
| partner_transactions | 79 | 10 | id |

### الموردين والمخزون

| الجدول | صفوف | أعمدة | Primary Key |
|--------|------|-------|-------------|
| supplier_importers | 3 | 10 | id |
| supplier_purchases | 0 | 12 | id |
| supplier_purchase_items | 0 | 6 | id |
| supplier_payments | 0 | 8 | id |
| importer_credits | 0 | 10 | id |
| importer_credit_payments | 0 | 7 | id |
| inventory_locations | 3 | 7 | id |
| inventory_stocks | 0 | 7 | id |
| inventory_movements | 0 | 11 | id |
| inventory_counts | 0 | 9 | id |
| inventory_transfers | 0 | 9 | id |

### النظام والمراجعة

| الجدول | صفوف | أعمدة | Primary Key |
|--------|------|-------|-------------|
| users | 9 | 19 | id |
| approval_requests | 0 | 11 | id |
| manual_product_suggestions | 1241 | 12 | id |
| audit_logs | 2297 | 7 | id |
| notifications | 1716 | 10 | id |
| business_rules | 6 | 5 | id |
| system_settings | 0 | 4 | id |
| sales_targets | 0 | 5 | id |
| scheduled_reports | 0 | 8 | id |
| report_runs | 0 | 7 | id |
| backup_records | 3 | 5 | id |

### Nexus (أولوية أقل)

| الجدول | صفوف | أعمدة | Primary Key |
|--------|------|-------|-------------|
| nexus_files | 15 | 7 | id |
| nexus_messages | 235 | 6 | id |
| nexus_records | 18 | 9 | id |
| nexus_sessions | 40 | 11 | id |

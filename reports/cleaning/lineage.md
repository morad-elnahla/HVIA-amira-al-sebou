# Lineage: الجدول الأصل <- الإصلاح <- الجدول النضيف

## 1) الجداول

كل جدول في `clean` بيبدأ كنسخة كاملة من `public` (ملف 00)، وبعدين بنضيف أعمدة. الجداول اللي ما اتعدّلتش ليها نفس الأعمدة بالظبط.

| الجدول الأصل | الإصلاحات (ملفات) | الجدول النضيف |
|--------------|-------------------|----------------|
| public.approval_requests | (نسخة مطابقة فقط، 00) | clean.approval_requests |
| public.audit_logs | (نسخة مطابقة فقط، 00) | clean.audit_logs |
| public.backup_records | (نسخة مطابقة فقط، 00) | clean.backup_records |
| public.branches | 02_fix_missing_and_placeholders.sql | clean.branches |
| public.business_rules | (نسخة مطابقة فقط، 00) | clean.business_rules |
| public.categories | (نسخة مطابقة فقط، 00) | clean.categories |
| public.customer_addresses | 02_fix_missing_and_placeholders.sql | clean.customer_addresses |
| public.customers | 01_fix_arabic_text.sql, 02_fix_missing_and_placeholders.sql, 03_fix_customers.sql | clean.customers |
| public.expenses | 08_fix_expenses.sql | clean.expenses |
| public.importer_credit_payments | (نسخة مطابقة فقط، 00) | clean.importer_credit_payments |
| public.importer_credits | (نسخة مطابقة فقط، 00) | clean.importer_credits |
| public.inventory_counts | (نسخة مطابقة فقط، 00) | clean.inventory_counts |
| public.inventory_locations | (نسخة مطابقة فقط، 00) | clean.inventory_locations |
| public.inventory_movements | (نسخة مطابقة فقط، 00) | clean.inventory_movements |
| public.inventory_stocks | (نسخة مطابقة فقط، 00) | clean.inventory_stocks |
| public.inventory_transfers | (نسخة مطابقة فقط، 00) | clean.inventory_transfers |
| public.invoice_items | 01_fix_arabic_text.sql, 05_fix_invoices_and_items.sql, 09_create_clean_views.sql | clean.invoice_items |
| public.invoice_versions | (نسخة مطابقة فقط، 00) | clean.invoice_versions |
| public.invoices | 05_fix_invoices_and_items.sql | clean.invoices |
| public.manual_product_suggestions | (نسخة مطابقة فقط، 00) | clean.manual_product_suggestions |
| public.nexus_files | (نسخة مطابقة فقط، 00) | clean.nexus_files |
| public.nexus_messages | (نسخة مطابقة فقط، 00) | clean.nexus_messages |
| public.nexus_records | (نسخة مطابقة فقط، 00) | clean.nexus_records |
| public.nexus_sessions | (نسخة مطابقة فقط، 00) | clean.nexus_sessions |
| public.notifications | (نسخة مطابقة فقط، 00) | clean.notifications |
| public.partner_transactions | (نسخة مطابقة فقط، 00) | clean.partner_transactions |
| public.partners | (نسخة مطابقة فقط، 00) | clean.partners |
| public.payment_proofs | (نسخة مطابقة فقط، 00) | clean.payment_proofs |
| public.payments | 06_fix_payments.sql, 09_create_clean_views.sql | clean.payments |
| public.products | 01_fix_arabic_text.sql, 04_fix_products.sql | clean.products |
| public.refunds | (نسخة مطابقة فقط، 00) | clean.refunds |
| public.report_runs | (نسخة مطابقة فقط، 00) | clean.report_runs |
| public.sales_people | 01_fix_arabic_text.sql | clean.sales_people |
| public.sales_targets | (نسخة مطابقة فقط، 00) | clean.sales_targets |
| public.scheduled_reports | (نسخة مطابقة فقط، 00) | clean.scheduled_reports |
| public.supplier_importers | (نسخة مطابقة فقط، 00) | clean.supplier_importers |
| public.supplier_payments | (نسخة مطابقة فقط، 00) | clean.supplier_payments |
| public.supplier_purchase_items | (نسخة مطابقة فقط، 00) | clean.supplier_purchase_items |
| public.supplier_purchases | (نسخة مطابقة فقط، 00) | clean.supplier_purchases |
| public.system_settings | (نسخة مطابقة فقط، 00) | clean.system_settings |
| public.treasury_additions | 07_fix_treasury.sql | clean.treasury_additions |
| public.users | (نسخة مطابقة فقط، 00) | clean.users |

## 2) الأعمدة: عمود الأصل <- إجراء <- عمود النضيف

| الأصل (public) | issue | الإجراء | الملف | النضيف (clean) | صفوف |
|----------------|-------|---------|-------|-----------------|------|
| public.branches.phone | ISS-014 | NULLIFY | 02_fix_missing_and_placeholders.sql | clean.branches.phone_clean | 2 |
| public.customer_addresses.address | ISS-006 | NULLIFY | 02_fix_missing_and_placeholders.sql | clean.customer_addresses.address_clean | 111 |
| public.customers.name | ISS-018 | NORMALIZE | 01_fix_arabic_text.sql | clean.customers.name_clean | 22 |
| public.customers.name | ISS-030 | NORMALIZE | 01_fix_arabic_text.sql | clean.customers.name_normalized | 127 |
| public.customers.name | ISS-001 | NULLIFY | 02_fix_missing_and_placeholders.sql | clean.customers.name_clean | 11 |
| public.customers.email | ISS-003 | NULLIFY | 02_fix_missing_and_placeholders.sql | clean.customers.email_clean | 335 |
| public.customers.notes | ISS-004 | NULLIFY | 02_fix_missing_and_placeholders.sql | clean.customers.notes_clean | 102 |
| public.customers.phone | ISS-002 | FLAG | 03_fix_customers.sql | clean.customers.phone_is_valid | 335 |
| public.customers.name | ISS-043 | NORMALIZE | 03_fix_customers.sql | clean.customers.name_normalized | 307 |
| public.customers.name | ISS-044 | NORMALIZE | 03_fix_customers.sql | clean.customers.name_normalized | 322 |
| public.expenses.reason | ISS-019 | NORMALIZE | 08_fix_expenses.sql | clean.expenses.reason_clean | 3 |
| public.invoice_items.product_name | ISS-020 | NORMALIZE | 01_fix_arabic_text.sql | clean.invoice_items.product_name_clean | 7 |
| public.invoice_items.product_name | ISS-023 | NORMALIZE | 01_fix_arabic_text.sql | clean.invoice_items.product_name_clean | 1 |
| public.invoice_items.product_name | ISS-031 | NORMALIZE | 01_fix_arabic_text.sql | clean.invoice_items.product_name_normalized | 9 |
| public.invoice_items.unit_cost_price | ISS-011 | FLAG | 05_fix_invoices_and_items.sql | clean.invoice_items.cost_known | 324 |
| public.invoice_items.line_profit | ISS-011 | EXCLUDE_IN_VIEW | 09_create_clean_views.sql | clean.invoice_items.line_profit | 324 |
| public.invoices.invoices + payments | ISS-079 | FLAG | 05_fix_invoices_and_items.sql | clean.invoices.replaced_by_invoice_id | 3 |
| public.invoices.invoices + payments | ISS-079 | FLAG | 05_fix_invoices_and_items.sql | clean.invoices.replaces_invoice_id | 3 |
| public.payments.invoice_id, amount, paid_at | ISS-080 | FLAG | 06_fix_payments.sql | clean.payments.is_duplicate_of_cancelled | 3 |
| public.payments.invoice_id, amount, paid_at | ISS-080 | EXCLUDE_IN_VIEW | 09_create_clean_views.sql | clean.payments.is_duplicate_of_cancelled | 3 |
| public.products.name | ISS-024 | NORMALIZE | 01_fix_arabic_text.sql | clean.products.name_clean | 1 |
| public.products.name | ISS-032 | NORMALIZE | 01_fix_arabic_text.sql | clean.products.name_normalized | 2 |
| public.products.cost_price | ISS-053 | NULLIFY | 04_fix_products.sql | clean.products.cost_price | 11 |
| public.products.sale_price | ISS-054 | NULLIFY | 04_fix_products.sql | clean.products.sale_price | 11 |
| public.products.cost_price | ISS-058 | NULLIFY | 04_fix_products.sql | clean.products.cost_price | 6 |
| public.products.sale_price | ISS-059 | NULLIFY | 04_fix_products.sql | clean.products.sale_price | 6 |
| public.products.sale_price + invoice_items | ISS-072 | FLAG | 04_fix_products.sql | clean.products.price_diverges_from_sales | 19 |
| public.sales_people.name | ISS-021 | NORMALIZE | 01_fix_arabic_text.sql | clean.sales_people.name_clean | 1 |
| public.sales_people.name | ISS-033 | NORMALIZE | 01_fix_arabic_text.sql | clean.sales_people.name_normalized | 2 |
| public.treasury_additions.reason | ISS-022 | NORMALIZE | 07_fix_treasury.sql | clean.treasury_additions.reason_clean | 1 |
| public.treasury_additions.reason | ISS-025 | NORMALIZE | 07_fix_treasury.sql | clean.treasury_additions.reason_clean | 1 |
| public.treasury_additions.reason | ISS-034 | NORMALIZE | 07_fix_treasury.sql | clean.treasury_additions.reason_normalized | 8 |
| public.treasury_additions.amount | ISS-055 | FLAG | 07_fix_treasury.sql | clean.treasury_additions.flag_suspicious | 4 |
| public.treasury_additions.amount | ISS-057 | FLAG | 07_fix_treasury.sql | clean.treasury_additions.flag_suspicious | 7 |
| public.treasury_additions.amount | ISS-060 | FLAG | 07_fix_treasury.sql | clean.treasury_additions.flag_outlier | 3 |
| public.treasury_additions.reason | ISS-091 | FLAG | 07_fix_treasury.sql | clean.treasury_additions.flag_possible_double_count | 66 |
| public.treasury_additions.amount | ISS-094 | FLAG | 07_fix_treasury.sql | clean.treasury_additions.flag_suspicious | 1 |

## 3) الـ Views (ملف 09)

| View | بتتبني من | الغرض |
|------|-----------|--------|
| clean.payments_effective | clean.payments | الدفعات من غير المكررة على الفواتير الملغاة. استخدمه لأي مجموع تحصيل |
| clean.invoices_active | clean.invoices | الفواتير غير الملغاة (status <> CANCELLED). استخدمه للإيراد |
| clean.invoice_items_profit | clean.invoice_items + invoices | البنود مع line_cost و line_profit (NULL لما cost_known = false) |
| clean.treasury_flag_summary | clean.treasury_additions | ملخص الخزنة حسب العلامات (outlier / suspicious / possible_double_count) |

## 4) طبقة التوثيق (audit)

- `audit.stage1_issues`: قايمة الـ 94 مشكلة من المرحلة 1 (مرجع issue_id).
- `audit.arabic_text_map`: كل قيمة نصية أصلية <- نضيفة <- مفتاح مطابقة (بيتبني من arabic_cleaner.py).
- `audit.repair_log`: كل تصليح مربوط بـ issue_id.
- `audit.validation_defs` و `audit.validation_results`: استعلامات التحقق ونتايجها.
- `audit.issue_coverage`: حالة كل مشكلة (APPLIED / OPEN / NO_ACTION).
- `audit.public_fingerprint`: بصمة public قبل وبعد.
# تعريفات المؤشرات (KPI Definitions)

كل مؤشر = عمود جاهز في جدول mart. العمود `customer_scope` = `all` (الافتراضي) أو `excl_test` (من غير العملاء التجريبيين/الفاضيين).

## App 01
| المؤشر | الجدول.العمود | التعريف | المصدر | القاعدة |
|--------|---------------|---------|--------|---------|
| المبيعات الصافية | a1_kpi_summary.sales_net | مجموع `total` (بعد الخصم، الشحن صفر) | invoices_active | غير ملغاة فقط |
| المبيعات قبل الخصم | sales_gross | مجموع `subtotal` | invoices_active | = إيراد البنود في App 02 |
| الخصومات | discounts | مجموع `discount_amount` | invoices_active | |
| الأوردرات | orders | عدد الفواتير | invoices_active | غير ملغاة فقط |
| متوسط الأوردر | avg_order_value | sales_net ÷ orders | | |
| التحصيلات | collections | مجموع دفعات الفواتير غير الملغاة | **payments_effective** | تستبعد 3 دفعات مكررة (2,300) |
| نسبة التحصيل | collection_rate_pct | collections ÷ sales_net | | |
| المتبقي | outstanding | مجموع `remaining_amount` | invoices_active | غير ملغاة فقط |
| الفواتير الملغاة | cancelled_orders / cancelled_value | عدد وقيمة الفواتير CANCELLED | invoices | مؤشر منفصل، مش مرتجعات |
| المرتجعات | refunds_recorded_count / _amount | من جدول refunds | refunds | فاضي (0) = غير مسجلة |
| الفروع / المندوبين / العملاء | active_branches / active_reps / active_customers | عدد المميزين (بالـ ID) بفواتير غير ملغاة | | الاسم مش هوية |
| مبيعات التجريبيين | test_customers_sales(_share_pct) | مبيعات عملاء `test` و `blank` | | للتحذير فقط |

**العميل التجريبي:** `customer_type = test` (الاسم "عميل تجريبي") أو `blank` (الاسم فاضي/N/A بعد التنضيف). `is_test_customer = customer_type <> 'normal'`. التليفون لم يُستخدم في التعريف (كل التليفونات غير صالحة).

**التواريخ:** بتوقيت القاهرة (`Africa/Cairo`). التحصيلات على تاريخ الدفع، المبيعات والملغاة على تاريخ الفاتورة. `days_since_invoice` = (آخر تاريخ فاتورة في الداتا) − تاريخ الفاتورة.

## App 02
| المؤشر | الجدول.العمود | التعريف |
|--------|---------------|---------|
| إيراد كل البنود | a2_kpi_summary.revenue_all_lines | مجموع `line_total` لبنود الفواتير غير الملغاة |
| الإيراد معروف التكلفة | revenue_cost_known | إيراد البنود `cost_known = true` (المربوطة بمنتج) |
| الربح المعروف | profit_known | مجموع (line_total − qty × unit_cost) لنفس البنود |
| الهامش | margin_known_pct | profit_known ÷ revenue_cost_known (مرجّح بالإيراد) |
| **تغطية التكلفة** | cost_coverage_pct | revenue_cost_known ÷ revenue_all_lines |
| ربح غير قابل للحساب | revenue_cost_unknown / lines_cost_unknown | البنود اليدوية بدون product_id، تكلفتها صفر في الأصل ← ربح NULL |
| شريحة الهامش | margin_band | high ≥ 40%، normal 20% إلى < 40%، low < 20% |
| السعر المرجعي | a2_line_facts.reference_price | وسيط `unit_sale_price` للمنتج في بنود الفواتير غير الملغاة، بشرط ≥ 3 بنود |
| تنبيه السعر | price_flag | `high` لو السعر ≥ 1.5× المرجع، `low` لو ≤ 0.5×، `normal`، `no_reference` (أقل من 3 بنود)، `not_applicable` (بند يدوي) |
| بند خسارة | is_loss_line | تكلفة الوحدة > سعر البيع (والتكلفة معروفة) |
| سعر الكتالوج | catalog_price / gap_vs_catalog_pct | للمقارنة فقط؛ `catalog_usable = false` لو صفر/NULL/وهمي |
| السعر لهامش 20% / 40% | price_for_margin_20 / _40 | avg_unit_cost ÷ 0.8 و ÷ 0.6 |
| What-If | a2_whatif_products | إيراد جديد = الإيراد الفعلي × (1 + النسبة)؛ التكلفة والكمية ثابتتان؛ 0% = الفعلي بالظبط |

**قواعد ثابتة:** سعر الفاتورة هو الحقيقة. لا تعديل على أي فاتورة. لا تكلفة مخترعة (البنود اليدوية بـ NULL). الربح قبل خصم الفاتورة (الخصم على مستوى الفاتورة، 8,201).

# تعريفات المؤشرات (KPI Definitions)

كل تعريف مربوط بجدول وعمود فعلي في `mart_s4`. الفترة كلها **44 يوم** (2026-10-09 إلى 2026-11-21)، وتاريخ المرجع = آخر فاتورة غير ملغاة (2026-11-21).

## App 3: Customer 360 & Retention

| المؤشر | التعريف | المصدر (جدول.عمود) |
|--------|---------|---------------------|
| العميل | الهوية = `customers.id` (مش الاسم، ومفيش دمج). | `customer_rfm.customer_id` |
| العميل المحلَّل | عميل عنده فاتورة غير ملغاة واحدة على الأقل (327 من 335). | `repeat_purchase_summary.customers_analyzed` |
| عميل تجريبي/فاضي | `name_normalized` فاضي أو = "عميل تجريبي" (19 في الجدول، 18 منهم عندهم فواتير). متستبعدش، معلّم بس. | `customer_rfm.is_test_or_blank` |
| Recency | أيام من آخر فاتورة للعميل لحد 2026-11-21. | `customer_rfm.recency_days` |
| Frequency | عدد الفواتير غير الملغاة. | `customer_rfm.frequency` |
| Monetary | مجموع `total` للفواتير غير الملغاة. | `customer_rfm.monetary` |
| R_score | 3 = حتى 7 أيام، 2 = من 8 لـ 21 يوم، 1 = أكتر من 21 يوم (حدود ثابتة). | `customer_rfm.r_score` |
| F_score | 1 = فاتورة، 2 = فاتورتين، 3 = ثلاثة أو أكتر. | `customer_rfm.f_score` |
| M_score | تيرسايل من الإنفاق: <= 1,200.00 -> 1، <= 3,351.67 -> 2، غير كده 3. | `customer_rfm.m_score`، الحدود في `rfm_thresholds` |
| الشريحة | champions: نشط (Recency <= 21) و M_score = 3. loyal_repeat: نشط وفاتورتين+ (ومش champions). new_one_time: نشط وفاتورة واحدة (ومش champions). at_risk: Recency > 21. | `customer_rfm.segment` |
| At Risk | آخر شراء من أكتر من 21 يوم (نصف مدة الداتا تقريبًا). **قاعدة وصفية وليست churn حقيقي.** | `customer_rfm.segment = 'at_risk'` |
| نوع At Risk | high_value (M_score = 3) ثم repeat (فاتورتين+) ثم one_time. | `customer_rfm.at_risk_type` |
| نسبة التكرار (Repeat Rate) | عملاء بفاتورتين+ ÷ العملاء المحلّلين (قد تكون الفاتورتين في نفس اليوم). | `repeat_purchase_summary.repeat_rate_pct` |
| Retention | عملاء اشتروا في يومين مختلفين+ ÷ العملاء المحلّلين. | `repeat_purchase_summary.retention_rate_pct` |
| معدل At Risk | عملاء At Risk ÷ العملاء المحلّلين. | `repeat_purchase_summary.at_risk_rate_pct` |
| عميل Frequency شاذ | Frequency >= 10 (عميل واحد: id 284). | `customer_rfm.is_frequency_outlier` |
| وسيلة الدفع (بديل القناة) | cash / instapay / wallet من `payments_effective`. مش قناة بيع. | `segment_payment_methods.payment_method` |
| الإجراء المقترح | قاعدة حسب الشريحة، مش استجابة عروض. | `customer_next_actions.action_type` |

**نطاق التصفية:** `customer_scope = 'all'` (كل المحلّلين) أو `'excl_test'` (من غير التجريبي/الفاضي). في الجداول على مستوى العميل (`customer_rfm`, `customer_next_actions`) الفلتر `is_test_or_blank = false`.

## App 4: Treasury Reconciliation

| المؤشر | التعريف | المصدر |
|--------|---------|--------|
| التحصيلات الفعلية (Receipts) | مجموع `clean.payments_effective` (من غير 3 دفعات مكررة على فواتير ملغاة، 2,300). | `treasury_position_scenarios.receipts_total` |
| المصروفات (Payments) | مجموع `clean.expenses` (كلها cash). | `treasury_position_scenarios.expenses_total` |
| المرتجعات المسجّلة (Refunds) | جدول `clean.refunds` = 0 صف. | `treasury_report_summary` (section = refunds) |
| مرتجعات محتملة | مصروفات سببها مرتجع/استرجاع (7 صفوف). **غير مؤكدة، ومش معاد تصنيفها.** | `treasury_possible_refunds.amount` |
| Cash Position (أ) | تحصيلات + كل إضافات الخزنة - مصروفات. | `treasury_position_scenarios.cash_position` (A) |
| Cash Position (ب) | زي (أ) بعد استبعاد `flag_outlier` و`flag_suspicious`. | (B) |
| Cash Position (ج) | زي (ب) بعد استبعاد الـ 66 صف `flag_possible_double_count`. | (C) |
| ج-بديل (حساسية) | زي (ب) بعد استبعاد Matched و Probable فقط. | (C_alt) |
| Matched | فرق المبلغ <= 0.01 ج.م، الدفعة في نفس اليوم أو ±يوم، دفعة واحدة لصف واحد. | `treasury_reconciliation_detail.match_status` |
| Probable | فرق المبلغ <= أكبر من (1 ج.م) و(0.5% من المبلغ) بنفس شروط اليوم. **دليل ضعيف.** | نفس العمود |
| Unmatched | غير كده، ومعاه `unmatched_reason`. | نفس العمود |
| Placebo | نفس قاعدة المطابقة بعد إزاحة تاريخ الخزنة ±3..±21 يوم لقياس التطابق بالصدفة. | `treasury_match_placebo` |
| Mismatch (اشتباه) | أي بند في `treasury_mismatches`. كلهم `is_final_verdict = false`. | `treasury_mismatches` |

**كل نتيجة مطابقة = "اشتباه محتاج مراجعة بشرية"، مش حكم نهائي.** (`needs_human_review = true` لكل الصفوف).

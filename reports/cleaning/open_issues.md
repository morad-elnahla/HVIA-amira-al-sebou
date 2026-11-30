# المشاكل المفتوحة (محتاجة قرار)

دي المشاكل اللي ما اتطبّقش عليها تصليح لأنها خارج القرارات المعتمدة (البند 7: اسأل قبل التطبيق). الأصل ما اتلمسش.

## 1) مشاكل OPEN

| ISS | الخطورة | الفحص | الجدول.العمود | صفوف | ملاحظة |
|-----|---------|-------|----------------|------|--------|
| ISS-005 | Med | customers_test_names | customers.name | 8 | عملاء تجريبيين: استبعادهم قرار مفتوح (لم يكن في القرارات المعتمدة) |
| ISS-007 | Med | products_missing_category | products.category_id | 461 | بناء تصنيفات من أسماء المنتجات: محتاج موافقتك على قايمة التصنيفات |
| ISS-009 | Med | products_zero_price_and_cost | products.sale_price/cost_price | 21 | أسعار صفر (21 منتج): مش ضمن القرارات؛ محتاج تسعير من صاحب المحل |
| ISS-010 | Med | invoice_items_without_product_link | invoice_items.product_id | 324 | ربط البنود اليدوية بمنتجات (324 بند): محتاج قرار؛ التكلفة معلّمة cost_known = false |
| ISS-028 | Med | latin_only_values | customers.name | 6 | أسماء إنجليزي: محتاج جدول مطابقة يدوي |
| ISS-046 | Med | duplicate_customers_cross_script | customers.name | 6 | جدول مطابقة إنجليزي/عربي: يدوي |
| ISS-047 | Med | duplicate_products_exact_name | products.name | 2 | منتجات مكررة: قرار الدمج مفتوح |
| ISS-048 | Med | duplicate_products_normalized_name | products.name | 4 | منتجات مكررة بعد التوحيد: قرار الدمج مفتوح |
| ISS-052 | Med | duplicate_sales_people | sales_people.name | 2 | أميره السبوع (id 5 و6): غالبًا نفس الشخص، محتاج تأكيد |
| ISS-087 | Med | items_cost_greater_than_price | invoice_items.unit_cost_price | 14 | 14 بند تكلفة > سعر: قرار مفتوح (ممكن بيع بخسارة) |
| ISS-088 | Med | products_cost_greater_than_price | products.cost_price | 63 | 63 منتج تكلفة > سعر: قرار مفتوح |
| ISS-089 | Med | future_or_illogical_dates | customers.updated_at | 26 | customers.updated_at < created_at (26): مش ضمن القرارات |
| ISS-090 | Med | refunds_recorded_as_expenses | expenses.reason | 7 | إعادة تصنيف المرتجعات: قرار مفتوح (سؤال 6 في تقرير الفحص reports/profiling) |
| ISS-092 | Med | invoices_linked_to_test_or_blank_customers | invoices.customer_id | 15 | استبعاد فواتير العملاء التجريبيين: قرار مفتوح |
| ISS-029 | Low | latin_only_values | sales_people.name | 4 | أسماء إنجليزي: محتاج جدول مطابقة يدوي |
| ISS-035 | Low | common_word_spelling_split | products.name | 1 | توحيد الإملاء (شنطه/شنطة، اكليرك/اكليريك...): قرار مفتوح |
| ISS-036 | Low | common_word_spelling_split | products.name | 1 | توحيد الإملاء (شنطه/شنطة، اكليرك/اكليريك...): قرار مفتوح |
| ISS-037 | Low | common_word_spelling_split | products.name | 5 | توحيد الإملاء (شنطه/شنطة، اكليرك/اكليريك...): قرار مفتوح |
| ISS-038 | Low | common_word_spelling_split | products.name | 24 | توحيد الإملاء (شنطه/شنطة، اكليرك/اكليريك...): قرار مفتوح |
| ISS-039 | Low | common_word_spelling_split | invoice_items.product_name | 11 | توحيد الإملاء (شنطه/شنطة، اكليرك/اكليريك...): قرار مفتوح |
| ISS-040 | Low | common_word_spelling_split | invoice_items.product_name | 11 | توحيد الإملاء (شنطه/شنطة، اكليرك/اكليريك...): قرار مفتوح |
| ISS-041 | Low | common_word_spelling_split | invoice_items.product_name | 17 | توحيد الإملاء (شنطه/شنطة، اكليرك/اكليريك...): قرار مفتوح |
| ISS-042 | Low | common_word_spelling_split | invoice_items.product_name | 123 | توحيد الإملاء (شنطه/شنطة، اكليرك/اكليريك...): قرار مفتوح |
| ISS-071 | Low | fractional_quantities | invoice_items.quantity | 2 | الكمية 1.001 في البند: محتاج تأكيد |

## 2) الأسئلة المطلوب قرارك فيها

1. **العملاء التجريبيين والفاضيين (ISS-005 و ISS-092):** نعلّم is_test ونستبعد فواتيرهم من الإيراد، ولا نسيبهم؟
2. **المرتجعات المتسجلة كمصروفات (ISS-090):** نعيد تصنيفها كمرتجعات (expense_category = refund) من غير تغيير المبلغ؟
3. **التصنيفات (ISS-007):** نبني تصنيف لكل منتج من كلمات الاسم؟ لو أيوه، قايمة التصنيفات منك.
4. **منتجات سعرها صفر (ISS-009):** مين يسعّرها؟ لحد ما يتحدد بتفضل صفر في clean.
5. **بنود من غير product_id (ISS-010):** نحاول نربطها بالمنتجات بمطابقة الاسم (مع درجة ثقة)؟ التكلفة معلّمة cost_known = false في كل الأحوال.
6. **منتجات مكررة (ISS-047 و ISS-048) ومندوب مكرر (ISS-052):** ندمجهم بجدول mapping؟ المندوب 5 و6 "أميره السبوع" غالبًا نفس الشخص.
7. **توحيد الإملاء (ISS-035..042):** اكليرك/اكليريك، شوكليت/شيكولات، شنطه/شنطة، سره/سرة: نوحّدها؟ حاليًا *_clean ما بيغيّرش ة/ه، و*_normalized بيوحّدهم.
8. **أسماء إنجليزي (ISS-028 و ISS-029 و ISS-046):** جدول مطابقة يدوي إنجليزي -> عربي.
9. **تكلفة أكبر من السعر (ISS-087 للبنود و ISS-088 للمنتجات):** نعلّمها loss_item/review_pricing؟
10. **الكمية 1.001 (ISS-071):** غلط إدخال؟ نعلّمها فقط (الفاتورة هي الحقيقة).
11. **customers.updated_at قبل created_at (ISS-089):** نعيد ضبط updated_at في clean؟ (مفيش أثر مالي).

## 3) طُبّق علامة فقط، والحكم النهائي متروك للمرحلة 4

| ISS | الفحص | ملاحظة |
|-----|-------|--------|
| ISS-055 | negative_values | flag_suspicious (المبلغ ما اتغيّرش) |
| ISS-057 | zero_values | flag_suspicious |
| ISS-060 | sentinel_values | flag_outlier (المبلغ ما اتغيّرش) |
| ISS-091 | treasury_additions_look_like_collections | flag_possible_double_count؛ الحكم للمرحلة 4 (قرار 3) |

- **الخزنة (flag_possible_double_count، 66 صف):** هل التحصيلات دي نفسها اللي في payments؟ لازم مصدر الحقيقة من صاحب المحل.
- **1,000,000 و -250 والأصفار في الخزنة:** معلّمة بس. هل تتستبعد من مجموع الخزنة؟

## 4) افتراضات اتاخدت في المرحلة دي

- "الأرقام الهندية لعربية موحّدة" فهمتها: ٠-٩ تتحوّل لـ 0-9 (الأرقام العربية الشائعة). لو قصدك العكس قولّي.
- `*_clean` بيوحّد أ/إ/آ->ا و ى->ي بس (حسب قرار 6)، وة->ه موجودة في `*_normalized` فقط (مفتاح مطابقة).
- الفواتير ما اتلمسّتش خالص (القرار 3): حتى `product_name` الأصلي في البنود فاضل، والاسم النضيف في `product_name_clean`.
- التصليحات الإضافية البسيطة (email_clean و notes_clean و address_clean و phone_clean للفروع): أعمدة جديدة فقط، والأصل محفوظ.
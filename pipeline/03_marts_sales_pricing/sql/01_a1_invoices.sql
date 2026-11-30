-- =====================================================================
-- mart.a1_invoices | جدول الفواتير الأساسي (صف لكل فاتورة، 409 صف)
-- بيحسب إيه؟  كل فاتورة (ملغاة وغير ملغاة) ومعاها اسم العميل والمندوب والفرع،
--             وعلامة العميل التجريبي، والمبلغ الصافي، والمحصّل الفعلي، والمتبقي.
-- ليه؟        ده الأساس اللي باقي جداول App 1 بتتبني منه، والواجهة بتفلتر منه
--             (is_cancelled / remaining_amount > 0) من غير ما تحسب حاجة.
-- قواعد:
--   * المبيعات الصافية (net_amount) = total (بعد الخصم، الشحن كله صفر).
--   * collected_amount من clean.payments_effective فقط (بدون الدفعات المكررة).
--   * المتبقي بيتحسب للفواتير غير الملغاة بس؛ للملغاة remaining_amount_active = 0.
--   * العميل التجريبي مش بيتستبعد؛ بنعلّمه بس (is_test_customer).
-- =====================================================================
CREATE TABLE mart.a1_invoices AS
WITH collected AS (            -- المحصّل الفعلي لكل فاتورة من payments_effective
    SELECT invoice_id, SUM(amount) AS collected_amount, COUNT(*) AS payments_count
    FROM clean.payments_effective
    GROUP BY invoice_id
),
cust AS (                      -- نوع العميل: عادي / تجريبي / اسم فاضي
    SELECT id,
           COALESCE(name_clean, 'بدون اسم') AS customer_name,
           CASE WHEN name_clean IS NULL          THEN 'blank'
                WHEN name_clean = 'عميل تجريبي'  THEN 'test'
                ELSE 'normal' END               AS customer_type
    FROM clean.customers
)
SELECT
    i.id                                                        AS invoice_id,
    i.number                                                    AS invoice_number,
    (i.created_at AT TIME ZONE 'Africa/Cairo')::date            AS invoice_date,
    date_trunc('month', i.created_at AT TIME ZONE 'Africa/Cairo')::date AS month_start,
    date_trunc('week',  i.created_at AT TIME ZONE 'Africa/Cairo')::date AS week_start,
    i.customer_id,
    c.customer_name,
    c.customer_type,
    (c.customer_type <> 'normal')                               AS is_test_customer,
    i.branch_id,
    b.name                                                      AS branch_name,
    i.sales_person_id                                           AS rep_id,
    sp.name_clean                                               AS rep_name,
    i.status::text                                              AS status,
    (i.status = 'CANCELLED')                                    AS is_cancelled,
    i.payment_status::text                                      AS payment_status,
    i.subtotal                                                  AS gross_amount,
    i.discount_amount,
    i.total                                                     AS net_amount,
    COALESCE(col.collected_amount, 0)                           AS collected_amount,
    COALESCE(col.payments_count, 0)                             AS payments_count,
    CASE WHEN i.status = 'CANCELLED' THEN 0 ELSE i.remaining_amount END AS remaining_amount_active,
    i.remaining_amount                                          AS remaining_amount_raw,
    CASE WHEN i.status = 'CANCELLED' THEN NULL
         ELSE (SELECT MAX((created_at AT TIME ZONE 'Africa/Cairo')::date) FROM clean.invoices)
              - (i.created_at AT TIME ZONE 'Africa/Cairo')::date END AS days_since_invoice,
    i.cancel_reason,
    i.replaced_by_invoice_id
FROM clean.invoices i
JOIN cust c               ON c.id  = i.customer_id
LEFT JOIN clean.branches b      ON b.id  = i.branch_id
LEFT JOIN clean.sales_people sp ON sp.id = i.sales_person_id
LEFT JOIN collected col   ON col.invoice_id = i.id
ORDER BY i.id;

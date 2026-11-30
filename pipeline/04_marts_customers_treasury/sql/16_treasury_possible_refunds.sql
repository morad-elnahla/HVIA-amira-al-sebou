-- =====================================================================
-- mart_s4.treasury_possible_refunds | مرتجعات محتملة (غير مؤكدة): مصروفات سببها "مرتجع/استرجاع"
-- بيحسب إيه؟  المصروفات اللي سببها فيه مرتجع/استرجاع. جدول clean.refunds فاضي (0 صف).
-- ليه؟        إعادة تصنيفها كمرتجعات قرار مفتوح (ISS-090)، فبنعرضها منفصلة ومتعدّلش أي مبلغ.
--             المبالغ دي بالفعل خارجة من الخزنة كمصروفات، فمش بتغيّر Cash Position.
-- =====================================================================
CREATE TABLE mart_s4.treasury_possible_refunds AS
SELECT e.id                                        AS expense_id,
       (e.created_at AT TIME ZONE 'Africa/Cairo')::date AS expense_date,
       e.amount,
       e.reason_clean                              AS reason,
       e.method,
       'possible_refund_unconfirmed'               AS refund_status,
       'مرتجع محتمل - غير مؤكد (قرار إعادة التصنيف مفتوح ISS-090)' AS refund_status_ar,
       (SELECT count(*) FROM clean.refunds)        AS refunds_table_rows
FROM clean.expenses e
WHERE e.reason_clean ~ 'مرتجع|استرجاع|رجيع|ارجاع|مرتجه'
ORDER BY e.created_at;

-- =====================================================================
-- mart_s4.rfm_heatmap | شبكة Recency × Monetary (3×3): عملاء وإيراد لكل خلية
-- بيحسب إيه؟  لكل (نطاق × R × M) عدد العملاء والإيراد (الخلايا الفاضية بصفر).
-- ليه؟        RFM Insight (Heatmap). Frequency مش في الشبكة لأن 90% من العملاء F=1.
-- =====================================================================
CREATE TABLE mart_s4.rfm_heatmap AS
WITH scopes(customer_scope) AS (VALUES ('all'), ('excl_test')),
rs(r_score) AS (VALUES (1), (2), (3)),
ms(m_score) AS (VALUES (1), (2), (3))
SELECT s.customer_scope, rs.r_score, ms.m_score,
       count(r.customer_id)                AS customers,
       COALESCE(sum(r.monetary), 0)        AS revenue
FROM scopes s CROSS JOIN rs CROSS JOIN ms
LEFT JOIN mart_s4.customer_rfm r
       ON r.r_score = rs.r_score AND r.m_score = ms.m_score
      AND (s.customer_scope = 'all' OR NOT r.is_test_or_blank)
GROUP BY s.customer_scope, rs.r_score, ms.m_score
ORDER BY s.customer_scope, rs.r_score DESC, ms.m_score DESC;

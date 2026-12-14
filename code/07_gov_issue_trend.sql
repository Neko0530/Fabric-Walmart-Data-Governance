%%sql
-- STEP 5 - GOVERNANCE: data quality trend by month
-- For each month: how many raw retail rows arrived, and how many had a problem.
-- has_issue = 1 if the row has ANY problem, otherwise 0.
-- Rows with no date cannot go into a month, so they are skipped here.

CREATE OR REPLACE TABLE gov_quality_by_month AS
WITH flagged AS (
    SELECT
        CAST(DATE_TRUNC('MONTH', b.transaction_date) AS DATE) AS month_start,
        CASE
            WHEN b.sales_amount   IS NULL THEN 1
            WHEN b.transaction_id IS NULL THEN 1
            WHEN b.region         IS NULL THEN 1
            WHEN b.payment_method IS NULL THEN 1
            WHEN b.status         IS NULL THEN 1
            WHEN LOWER(TRIM(b.region))         NOT IN ('north','south','east','west','central')    THEN 1
            WHEN LOWER(TRIM(b.payment_method)) NOT IN ('cash','credit card','debit card','e-wallet') THEN 1
            WHEN LOWER(TRIM(b.status))         NOT IN ('completed','cancelled','pending')           THEN 1
            ELSE 0
        END AS has_issue
    FROM bronze_retail_txn AS b
    WHERE b.transaction_date IS NOT NULL
)
SELECT
    f.month_start,
    COUNT(*)                                AS rows_received,
    SUM(f.has_issue)                        AS rows_with_issues,
    ROUND(SUM(f.has_issue) / COUNT(*), 4)   AS issue_rate
FROM flagged AS f
GROUP BY f.month_start
ORDER BY f.month_start;

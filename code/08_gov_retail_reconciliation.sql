%%sql
-- STEP 6 - GOVERNANCE: what did cleaning do to the retail numbers?
-- One row per group, with the number of rows and the sales value in it.
-- The cleaned (silver) table follows the same steps as 03_silver_retail_txn.sql:
--   1. drop rows with no transaction ID, date or amount
--   2. drop repeated transaction IDs (keep the first one)
--   3. keep the rest, bad region / payment method / status becomes 'Unknown'
-- Nothing is filled in with a guessed value.

CREATE OR REPLACE TABLE gov_retail_reconciliation AS
WITH raw AS (
    SELECT
        b.transaction_id,
        CAST(b.transaction_date AS TIMESTAMP) AS transaction_ts,
        b.sales_amount
    FROM bronze_retail_txn AS b
),
complete_rows AS (
    -- rows that have an ID, a date and an amount
    SELECT r.*
    FROM raw AS r
    WHERE r.transaction_id IS NOT NULL
      AND r.transaction_ts IS NOT NULL
      AND r.sales_amount   IS NOT NULL
),
totals AS (
    SELECT
        (SELECT COUNT(*)          FROM raw)                AS raw_rows,
        (SELECT SUM(sales_amount) FROM raw)                AS raw_sales,
        (SELECT COUNT(*)          FROM complete_rows)      AS complete_rows,
        (SELECT SUM(sales_amount) FROM complete_rows)      AS complete_sales,
        (SELECT COUNT(*)          FROM silver_retail_txn)  AS kept_rows,
        (SELECT SUM(sales_amount) FROM silver_retail_txn)  AS kept_sales,
        (SELECT COUNT(*) FROM silver_retail_txn AS s
          WHERE s.region = 'Unknown' OR s.payment_method = 'Unknown' OR s.status = 'Unknown')  AS unknown_rows,
        (SELECT SUM(s.sales_amount) FROM silver_retail_txn AS s
          WHERE s.region = 'Unknown' OR s.payment_method = 'Unknown' OR s.status = 'Unknown')  AS unknown_sales
),
steps AS (
    SELECT 1 AS step_order, 'Raw rows received' AS step, 'Received' AS outcome,
           t.raw_rows AS row_count, t.raw_sales AS sales_value
    FROM totals AS t
    UNION ALL
    SELECT 2, 'Dropped: missing ID, date or amount', 'Dropped',
           t.raw_rows - t.complete_rows, t.raw_sales - t.complete_sales
    FROM totals AS t
    UNION ALL
    SELECT 3, 'Dropped: repeated transaction ID', 'Dropped',
           t.complete_rows - t.kept_rows, t.complete_sales - t.kept_sales
    FROM totals AS t
    UNION ALL
    SELECT 4, 'Kept: some text set to Unknown', 'Kept',
           t.unknown_rows, t.unknown_sales
    FROM totals AS t
    UNION ALL
    SELECT 5, 'Kept: all values valid', 'Kept',
           t.kept_rows - t.unknown_rows, t.kept_sales - t.unknown_sales
    FROM totals AS t
    UNION ALL
    SELECT 6, 'Total kept in silver', 'Kept total',
           t.kept_rows, t.kept_sales
    FROM totals AS t
)
SELECT
    s.step_order,
    s.step,
    s.outcome,
    s.row_count,
    ROUND(s.sales_value, 2)                                         AS sales_value,
    ROUND(s.sales_value / (SELECT t.raw_sales FROM totals AS t), 4) AS share_of_raw_sales
FROM steps AS s;

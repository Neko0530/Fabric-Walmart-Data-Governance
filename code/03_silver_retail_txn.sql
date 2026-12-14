%%sql
-- STEP 2b - SILVER: clean the messy retail transactions
-- Three steps, one CTE each:
--   tidy   : trim spaces, fix capital letters, bad values become 'Unknown'
--   ranked : remove rows with no id, date or amount, then number the copies of each id
--   final  : keep copy number 1 only (this removes duplicates)

CREATE OR REPLACE TABLE silver_retail_txn AS
WITH tidy AS (
    SELECT
        t.transaction_id,
        CAST(t.customer_id AS INT)              AS customer_id,
        CAST(t.transaction_date AS TIMESTAMP)   AS transaction_ts,

        -- region: keep only the 5 real regions
        CASE WHEN LOWER(TRIM(t.region)) IN ('north', 'south', 'east', 'west', 'central')
             THEN INITCAP(TRIM(t.region))
             ELSE 'Unknown'
        END AS region,

        -- payment method: write each one the same way
        CASE LOWER(TRIM(t.payment_method))
             WHEN 'cash'        THEN 'Cash'
             WHEN 'credit card' THEN 'Credit Card'
             WHEN 'debit card'  THEN 'Debit Card'
             WHEN 'e-wallet'    THEN 'E-Wallet'
             ELSE 'Unknown'
        END AS payment_method,

        -- status: keep only the 3 real statuses
        CASE WHEN LOWER(TRIM(t.status)) IN ('completed', 'cancelled', 'pending')
             THEN INITCAP(TRIM(t.status))
             ELSE 'Unknown'
        END AS status,

        t.sales_amount,
        t.discount                 AS discount_pct,
        CAST(t.quantity AS INT)    AS quantity
    FROM bronze_retail_txn AS t
),
ranked AS (
    SELECT
        td.*,
        ROW_NUMBER() OVER (PARTITION BY td.transaction_id ORDER BY td.transaction_ts) AS copy_no
    FROM tidy AS td
    WHERE td.transaction_id IS NOT NULL
      AND td.transaction_ts IS NOT NULL
      AND td.sales_amount   IS NOT NULL
)
SELECT
    r.transaction_id,
    r.customer_id,
    r.transaction_ts,
    CAST(r.transaction_ts AS DATE)   AS transaction_date,
    r.region,
    r.payment_method,
    r.status,
    r.sales_amount,
    r.discount_pct,
    r.quantity
FROM ranked AS r
WHERE r.copy_no = 1;

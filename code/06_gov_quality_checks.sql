%%sql
-- STEP 4 - GOVERNANCE: data quality checks
-- Every check returns ONE row with the same 6 columns:
--   table_name, layer, dimension, check_name, rows_checked, rows_failed
-- rows_failed = how many rows break the rule.
-- All checks are stacked with UNION ALL, then we add pass rate, status and action.
--
-- Bronze = raw data, so problems are expected there (we log them, silver fixes them).
-- Silver and gold checks must pass with 0 failed rows.

CREATE OR REPLACE TABLE gov_dq_checks AS
WITH checks AS (

    ------------------------------------------------------------------
    -- BRONZE: raw retail transactions
    ------------------------------------------------------------------
    -- 1. date is missing
    SELECT 'bronze_retail_txn' AS table_name, 'Bronze' AS layer, 'Completeness' AS dimension,
           'Missing transaction date' AS check_name,
           COUNT(*) AS rows_checked,
           SUM(CASE WHEN b.transaction_date IS NULL THEN 1 ELSE 0 END) AS rows_failed
    FROM bronze_retail_txn AS b

    UNION ALL
    -- 2. amount is missing
    SELECT 'bronze_retail_txn', 'Bronze', 'Completeness', 'Missing sales amount',
           COUNT(*), SUM(CASE WHEN b.sales_amount IS NULL THEN 1 ELSE 0 END)
    FROM bronze_retail_txn AS b

    UNION ALL
    -- 3. an extra index column from the export that is completely empty
    --    This is ONE problem with the file, so we count it once (not once per row).
    SELECT 'bronze_retail_txn', 'Bronze', 'Completeness', 'Empty column unnamed_0 (counted once)',
           1, CASE WHEN COUNT(b.unnamed_0) = 0 THEN 1 ELSE 0 END
    FROM bronze_retail_txn AS b

    UNION ALL
    -- 4. region not one of the 5 real regions
    SELECT 'bronze_retail_txn', 'Bronze', 'Validity', 'Region is invalid or missing',
           COUNT(*), SUM(CASE WHEN LOWER(TRIM(b.region)) IN ('north','south','east','west','central')
                              THEN 0 ELSE 1 END)
    FROM bronze_retail_txn AS b

    UNION ALL
    -- 5. payment method not one of the 4 real methods
    SELECT 'bronze_retail_txn', 'Bronze', 'Validity', 'Payment method is invalid or missing',
           COUNT(*), SUM(CASE WHEN LOWER(TRIM(b.payment_method)) IN ('cash','credit card','debit card','e-wallet')
                              THEN 0 ELSE 1 END)
    FROM bronze_retail_txn AS b

    UNION ALL
    -- 6. status not one of the 3 real statuses
    SELECT 'bronze_retail_txn', 'Bronze', 'Validity', 'Status is invalid or missing',
           COUNT(*), SUM(CASE WHEN LOWER(TRIM(b.status)) IN ('completed','cancelled','pending')
                              THEN 0 ELSE 1 END)
    FROM bronze_retail_txn AS b

    UNION ALL
    -- 7. text written in different ways (' north', 'east')
    SELECT 'bronze_retail_txn', 'Bronze', 'Consistency', 'Text with extra spaces or in lowercase',
           COUNT(*), SUM(CASE WHEN b.region <> TRIM(b.region)                 OR b.region = LOWER(b.region)
                                OR b.status <> TRIM(b.status)                 OR b.status = LOWER(b.status)
                                OR b.payment_method <> TRIM(b.payment_method) OR b.payment_method = LOWER(b.payment_method)
                              THEN 1 ELSE 0 END)
    FROM bronze_retail_txn AS b

    UNION ALL
    -- 8. the same transaction id appears more than once
    SELECT 'bronze_retail_txn', 'Bronze', 'Uniqueness', 'Repeated transaction IDs',
           COUNT(*), COUNT(b.transaction_id) - COUNT(DISTINCT b.transaction_id)
    FROM bronze_retail_txn AS b

    ------------------------------------------------------------------
    -- BRONZE: other raw tables
    ------------------------------------------------------------------
    UNION ALL
    -- 9. repeated row ids in online orders
    SELECT 'bronze_orders', 'Bronze', 'Uniqueness', 'Repeated row IDs',
           COUNT(*), COUNT(*) - COUNT(DISTINCT o.row_id)
    FROM bronze_orders AS o

    UNION ALL
    -- 10. two customers with the same email
    SELECT 'bronze_store_customer', 'Bronze', 'Uniqueness', 'Repeated customer emails',
           COUNT(*), COUNT(*) - COUNT(DISTINCT c.email)
    FROM bronze_store_customer AS c

    UNION ALL
    -- 11. a sale that points to a product that does not exist
    SELECT 'bronze_store_sale', 'Bronze', 'Referential integrity', 'Sales with an unknown product',
           COUNT(*), SUM(CASE WHEN p.product_id IS NULL THEN 1 ELSE 0 END)
    FROM bronze_store_sale AS s
    LEFT JOIN bronze_store_product AS p ON p.product_id = s.product_id

    ------------------------------------------------------------------
    -- SILVER: cleaned tables (must pass)
    ------------------------------------------------------------------
    UNION ALL
    -- 12. duplicates were removed
    SELECT 'silver_retail_txn', 'Silver', 'Uniqueness', 'Repeated transaction IDs',
           COUNT(*), COUNT(*) - COUNT(DISTINCT r.transaction_id)
    FROM silver_retail_txn AS r

    UNION ALL
    -- 13. no empty dates or amounts left
    SELECT 'silver_retail_txn', 'Silver', 'Completeness', 'Missing date or amount',
           COUNT(*), SUM(CASE WHEN r.transaction_ts IS NULL OR r.sales_amount IS NULL THEN 1 ELSE 0 END)
    FROM silver_retail_txn AS r

    UNION ALL
    -- 14. every region is a real one (or 'Unknown')
    SELECT 'silver_retail_txn', 'Silver', 'Validity', 'Region outside the allowed list',
           COUNT(*), SUM(CASE WHEN r.region IN ('North','South','East','West','Central','Unknown')
                              THEN 0 ELSE 1 END)
    FROM silver_retail_txn AS r

    UNION ALL
    -- 15. every text date was converted
    SELECT 'silver_orders', 'Silver', 'Validity', 'Dates that failed to convert',
           COUNT(*), SUM(CASE WHEN o.order_date IS NULL OR o.ship_date IS NULL THEN 1 ELSE 0 END)
    FROM silver_orders AS o

    UNION ALL
    -- 16. ship date is never before order date
    SELECT 'silver_orders', 'Silver', 'Validity', 'Shipped before it was ordered',
           COUNT(*), SUM(CASE WHEN o.days_to_ship < 0 THEN 1 ELSE 0 END)
    FROM silver_orders AS o

    UNION ALL
    -- 17. the joins did not lose any sales
    SELECT 'silver_store_sales', 'Silver', 'Completeness', 'Rows lost in the joins',
           (SELECT COUNT(*) FROM bronze_store_sale),
           (SELECT COUNT(*) FROM bronze_store_sale) - COUNT(*)
    FROM silver_store_sales AS ss

    UNION ALL
    -- 18. every email is masked
    SELECT 'silver_store_customer', 'Silver', 'Privacy', 'Emails not masked',
           COUNT(*), SUM(CASE WHEN c.email_masked NOT LIKE '*****@%' THEN 1 ELSE 0 END)
    FROM silver_store_customer AS c

    ------------------------------------------------------------------
    -- GOLD (must pass)
    ------------------------------------------------------------------
    UNION ALL
    -- 19. no month has negative revenue
    SELECT 'gold_monthly_channel_sales', 'Gold', 'Validity', 'Negative monthly revenue',
           COUNT(*), SUM(CASE WHEN g.revenue < 0 THEN 1 ELSE 0 END)
    FROM gold_monthly_channel_sales AS g
)
SELECT
    ch.*,
    ROUND(1 - ch.rows_failed / ch.rows_checked, 4)              AS pass_rate,
    CASE WHEN ch.rows_failed = 0 THEN 'Pass' ELSE 'Fail' END    AS status,
    CASE WHEN ch.rows_failed = 0  THEN 'No action needed'
         WHEN ch.layer = 'Bronze' THEN 'Fixed in silver'
         ELSE 'Investigate'
    END                                                         AS action
FROM checks AS ch;

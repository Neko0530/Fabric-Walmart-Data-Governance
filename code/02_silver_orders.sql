%%sql
-- STEP 2a - SILVER: clean the online orders
-- What changes:
--   1. order_date and ship_date are text like '10/28/21', so we turn them into real dates
--   2. two new columns: days_to_ship and profit_margin
--   3. customer_name is left out: analysts do not need it (less personal data = safer)

CREATE OR REPLACE TABLE silver_orders AS
WITH dates AS (
    -- convert the text dates once, so we can reuse them below
    SELECT
        o.*,
        TO_DATE(o.order_date, 'M/d/yy') AS order_dt,
        TO_DATE(o.ship_date,  'M/d/yy') AS ship_dt
    FROM bronze_orders AS o
)
SELECT
    d.row_id,
    d.order_id,
    d.order_dt                                AS order_date,
    d.ship_dt                                 AS ship_date,
    DATEDIFF(d.ship_dt, d.order_dt)           AS days_to_ship,
    d.ship_mode,
    d.customer_id,
    d.segment,
    d.city,
    d.state,
    d.region,
    d.product_id,
    d.category,
    d.sub_category,
    d.product_name,
    ROUND(d.sales, 2)                         AS sales,
    d.quantity,
    d.discount,
    ROUND(d.profit, 2)                        AS profit,
    ROUND(d.profit / NULLIF(d.sales, 0), 4)   AS profit_margin   -- NULLIF stops divide-by-zero
FROM dates AS d;

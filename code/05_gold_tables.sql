%%sql
-- STEP 3 - GOLD: small, business-ready tables for Power BI


-- 3a. Monthly revenue for the three sales channels
--   all_sales : put the 3 channels in one list (UNION ALL)
--   monthly   : total per channel per month
--   with_prev : LAG() brings in last month's revenue, so we can work out growth
CREATE OR REPLACE TABLE gold_monthly_channel_sales AS
WITH all_sales AS (
    SELECT 'Online orders' AS channel, o.order_date AS sale_date, o.sales AS revenue, o.order_id AS txn_id
    FROM silver_orders AS o

    UNION ALL

    SELECT 'Retail transactions', r.transaction_date, r.sales_amount, r.transaction_id
    FROM silver_retail_txn AS r
    WHERE r.status = 'Completed'          -- only count finished sales

    UNION ALL

    SELECT 'In-store sales', s.sale_date, s.revenue, s.sale_reference
    FROM silver_store_sales AS s
),
monthly AS (
    SELECT
        a.channel,
        CAST(DATE_TRUNC('MONTH', a.sale_date) AS DATE)   AS month_start,   -- 2024-03-17 -> 2024-03-01
        ROUND(SUM(a.revenue), 2)                          AS revenue,
        COUNT(DISTINCT a.txn_id)                          AS transactions
    FROM all_sales AS a
    GROUP BY 1, 2
),
with_prev AS (
    SELECT
        m.*,
        LAG(m.revenue) OVER (PARTITION BY m.channel ORDER BY m.month_start) AS prev_month_revenue
    FROM monthly AS m
)
SELECT
    w.channel,
    w.month_start,
    w.revenue,
    w.transactions,
    w.prev_month_revenue,
    ROUND(w.revenue / NULLIF(w.prev_month_revenue, 0) - 1, 4)                      AS mom_growth,       -- 0.05 = +5%
    ROUND(SUM(w.revenue) OVER (PARTITION BY w.channel ORDER BY w.month_start), 2)   AS running_revenue  -- total so far
FROM with_prev AS w;


-- 3b. Online orders by category, sub-category and region
CREATE OR REPLACE TABLE gold_category_region AS
SELECT
    o.category,
    o.sub_category,
    o.region,
    COUNT(DISTINCT o.order_id)               AS orders,
    ROUND(SUM(o.sales), 2)                   AS sales,
    ROUND(SUM(o.profit), 2)                  AS profit,
    ROUND(SUM(o.profit) / SUM(o.sales), 4)   AS profit_margin,
    ROUND(AVG(o.days_to_ship), 1)            AS avg_days_to_ship
FROM silver_orders AS o
GROUP BY o.category, o.sub_category, o.region;


-- 3c. Top 5 products in each in-store department
CREATE OR REPLACE TABLE gold_top_products AS
WITH product_sales AS (
    SELECT
        s.department_name,
        s.product_name,
        SUM(s.quantity)            AS units_sold,
        ROUND(SUM(s.revenue), 2)   AS revenue
    FROM silver_store_sales AS s
    GROUP BY s.department_name, s.product_name
),
ranked AS (
    SELECT
        ps.*,
        RANK() OVER (PARTITION BY ps.department_name ORDER BY ps.revenue DESC) AS rank_in_department
    FROM product_sales AS ps
)
SELECT *
FROM ranked
WHERE rank_in_department <= 5;


-- 3d. Revenue per employee and their share of total store revenue
CREATE OR REPLACE TABLE gold_employee_performance AS
WITH per_employee AS (
    SELECT
        s.employee_id,
        s.employee_name,
        COUNT(*)                   AS sales_count,
        ROUND(SUM(s.revenue), 2)   AS revenue
    FROM silver_store_sales AS s
    GROUP BY s.employee_id, s.employee_name
)
SELECT
    pe.*,
    ROUND(pe.revenue / SUM(pe.revenue) OVER (), 4)   AS revenue_share,   -- OVER () = total of all rows
    DENSE_RANK() OVER (ORDER BY pe.revenue DESC)     AS revenue_rank
FROM per_employee AS pe;

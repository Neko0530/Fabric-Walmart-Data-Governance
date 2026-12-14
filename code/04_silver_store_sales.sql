%%sql
-- STEP 2c - SILVER: in-store sales
-- The store data comes in 5 small tables. We join them into one wide table.
-- revenue = quantity x price

CREATE OR REPLACE TABLE silver_store_sales AS
SELECT
    s.sale_id,
    s.sale_reference,
    CAST(s.sale_date AS DATE)        AS sale_date,
    s.quantity,
    p.product_id,
    p.product_name,
    d.department_name,
    p.price                          AS unit_price,
    ROUND(s.quantity * p.price, 2)   AS revenue,
    s.customer_id,
    c.gender                         AS customer_gender,
    s.state,
    s.method_of_payment              AS payment_method,
    e.employee_id,
    e.name                           AS employee_name
FROM bronze_store_sale            AS s
JOIN bronze_store_product         AS p ON p.product_id    = s.product_id      -- every sale has a product
JOIN bronze_store_department      AS d ON d.department_id = p.department_id   -- every product has a department
LEFT JOIN bronze_store_customer   AS c ON c.customer_id   = s.customer_id     -- LEFT JOIN: keep the sale even if
LEFT JOIN bronze_store_employee   AS e ON e.employee_id   = s.employee_id;    -- customer/employee is missing


-- Customer table with personal data hidden (masked).
-- Reports use this table, never the bronze one.
--   'Priya Sharma'      -> 'P*****'
--   'priya@gmail.com'   -> '*****@gmail.com'
CREATE OR REPLACE TABLE silver_store_customer AS
SELECT
    c.customer_id,
    CONCAT(LEFT(c.name, 1), '*****')                      AS customer_name_masked,
    CONCAT('*****@', SUBSTRING_INDEX(c.email, '@', -1))   AS email_masked,
    c.gender,
    c.state
FROM bronze_store_customer AS c;

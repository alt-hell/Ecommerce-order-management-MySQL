-- =============================================================================
-- 04_queries.sql  |  All required queries for the E-Commerce Order Management System
-- Run AFTER 01_schema.sql, 02_seed_data.sql and 03_routines.sql.
--
-- Business rules used throughout:
--   * "Revenue", "spend" and "units sold" EXCLUDE Cancelled orders.
--   * "After 2022" means registration_date >= '2023-01-01'.
-- =============================================================================

USE ecommerce_management;

-- #############################################################################
-- 1. CRUD OPERATIONS
-- #############################################################################

-- 1.1 CREATE ------------------------------------------------------------------
-- New product (idempotent: re-running just refreshes the price/stock)
INSERT INTO products (name, category_id, price, stock_quantity, added_date)
VALUES ('Noise Cancelling Headphones',
        (SELECT category_id FROM categories WHERE category_name = 'Electronics'),
        8999.00, 120, CURRENT_DATE)
ON DUPLICATE KEY UPDATE price = VALUES(price), stock_quantity = VALUES(stock_quantity);

-- New customer (email is UNIQUE, so re-running updates the phone instead of failing)
INSERT INTO customers (name, email, phone_number, address, registration_date)
VALUES ('Demo Customer', 'demo.customer@example.com', '9876543210',
        '12, Demo Street, Indore', CURRENT_DATE)
ON DUPLICATE KEY UPDATE phone_number = VALUES(phone_number);

-- New order. The stored procedure inserts the order, its item and the payment,
-- and DEDUCTS STOCK inside one transaction ("update stock when an order is placed").
SET @customer_id = (SELECT customer_id FROM customers WHERE email = 'demo.customer@example.com');
SET @product_id  = (SELECT product_id  FROM products  WHERE name  = 'Noise Cancelling Headphones');

SELECT stock_quantity AS stock_before FROM products WHERE product_id = @product_id;
CALL sp_place_order(@customer_id, @product_id, 2, 'UPI', @new_order_id);
SELECT @new_order_id AS new_order_id;
SELECT stock_quantity AS stock_after  FROM products WHERE product_id = @product_id;

-- 1.2 UPDATE ------------------------------------------------------------------
-- Manual equivalent of the stock deduction (for reference):
--   UPDATE products SET stock_quantity = stock_quantity - 2 WHERE product_id = @product_id;
-- Move the new order to Shipped (the trigger writes the change to order_status_log).
UPDATE orders SET status = 'Shipped' WHERE order_id = @new_order_id;
SELECT * FROM order_status_log WHERE order_id = @new_order_id;

-- 1.3 DELETE ------------------------------------------------------------------
-- Preview what will be removed, then purge orders cancelled more than 30 days ago.
SELECT COUNT(*) AS old_cancelled_orders_to_delete
FROM   orders
WHERE  status = 'Cancelled' AND order_date < CURRENT_DATE - INTERVAL 30 DAY;

CALL sp_purge_old_cancelled_orders(@deleted_rows);
SELECT @deleted_rows AS cancelled_orders_deleted;
-- (order_items, payments and shipping rows are removed by ON DELETE CASCADE)


-- #############################################################################
-- 2. SQL CLAUSES: WHERE, HAVING, LIMIT
-- #############################################################################

-- 2.1 Orders placed in the last 6 months
SELECT order_id, customer_id, order_date, total_amount, status
FROM   orders
WHERE  order_date >= CURRENT_DATE - INTERVAL 6 MONTH
ORDER BY order_date DESC;

-- 2.2 Top 5 highest-priced products
SELECT product_id, name, price
FROM   products
ORDER BY price DESC
LIMIT 5;

-- 2.3 Customers who have placed more than 3 orders
SELECT c.customer_id, TRIM(c.name) AS customer_name, COUNT(o.order_id) AS orders_placed
FROM   customers c
JOIN   orders    o ON o.customer_id = c.customer_id
GROUP BY c.customer_id, c.name
HAVING COUNT(o.order_id) > 3
ORDER BY orders_placed DESC;


-- #############################################################################
-- 3. SQL OPERATORS: AND, OR, NOT
-- #############################################################################

-- 3.1 Pending orders whose payment is already Paid
SELECT o.order_id, o.order_date, o.status, p.payment_status
FROM   orders   o
JOIN   payments p ON p.order_id = o.order_id
WHERE  o.status = 'Pending' AND p.payment_status = 'Paid';

-- 3.2 Products that are NOT out of stock
SELECT product_id, name, stock_quantity
FROM   products
WHERE  NOT stock_quantity = 0;

-- 3.3 Customers who registered after 2022 OR have purchased above 10,000
SELECT DISTINCT c.customer_id, TRIM(c.name) AS customer_name, c.registration_date
FROM   customers c
WHERE  c.registration_date >= '2023-01-01'
   OR  c.customer_id IN (SELECT customer_id
                         FROM   orders
                         WHERE  status <> 'Cancelled'
                         GROUP BY customer_id
                         HAVING SUM(total_amount) > 10000);


-- #############################################################################
-- 4. SORTING & GROUPING: ORDER BY, GROUP BY
-- #############################################################################

-- 4.1 Products sorted by price (high -> low)
SELECT product_id, name, price
FROM   products
ORDER BY price DESC, name ASC;

-- 4.2 Number of orders placed by each customer
SELECT c.customer_id, TRIM(c.name) AS customer_name, COUNT(o.order_id) AS orders_placed
FROM   customers c
LEFT JOIN orders o ON o.customer_id = c.customer_id
GROUP BY c.customer_id, c.name
ORDER BY orders_placed DESC, customer_name;

-- 4.3 Revenue per category
SELECT cat.category_name, SUM(oi.subtotal) AS revenue
FROM   order_items oi
JOIN   orders      o   ON o.order_id    = oi.order_id AND o.status <> 'Cancelled'
JOIN   products    p   ON p.product_id  = oi.product_id
JOIN   categories  cat ON cat.category_id = p.category_id
GROUP BY cat.category_name
ORDER BY revenue DESC;


-- #############################################################################
-- 5. AGGREGATE FUNCTIONS: COUNT, SUM, AVG, MIN, MAX
-- #############################################################################

-- 5.1 Overall sales summary
SELECT COUNT(*)                    AS total_orders,
       SUM(total_amount)           AS total_revenue,
       ROUND(AVG(total_amount), 2) AS avg_order_value,
       MIN(total_amount)           AS smallest_order,
       MAX(total_amount)           AS largest_order
FROM   orders
WHERE  status <> 'Cancelled';

-- 5.2 Orders and revenue by status
SELECT status, COUNT(*) AS orders_count, SUM(total_amount) AS amount
FROM   orders
GROUP BY status;

-- 5.3 Price statistics per category
SELECT cat.category_name,
       COUNT(*)                AS products,
       MIN(p.price)            AS cheapest,
       ROUND(AVG(p.price), 2)  AS avg_price,
       MAX(p.price)            AS costliest,
       SUM(p.stock_quantity)   AS units_in_stock
FROM   products p
JOIN   categories cat ON cat.category_id = p.category_id
GROUP BY cat.category_name;


-- #############################################################################
-- 6. JOINS
-- #############################################################################

-- 6.1 INNER JOIN - order headline: who bought what
SELECT o.order_id, TRIM(c.name) AS customer, p.name AS product, oi.quantity, oi.subtotal
FROM   orders      o
JOIN   customers   c  ON c.customer_id = o.customer_id
JOIN   order_items oi ON oi.order_id   = o.order_id
JOIN   products    p  ON p.product_id  = oi.product_id
ORDER BY o.order_id DESC
LIMIT 20;

-- 6.2 LEFT JOIN - customers who never placed an order
SELECT c.customer_id, TRIM(c.name) AS customer_name
FROM   customers c
LEFT JOIN orders o ON o.customer_id = c.customer_id
WHERE  o.order_id IS NULL;

-- 6.3 RIGHT JOIN - every category, even those with no products
SELECT cat.category_name, COUNT(p.product_id) AS products
FROM   products p
RIGHT JOIN categories cat ON cat.category_id = p.category_id
GROUP BY cat.category_name;

-- 6.4 FULL OUTER JOIN emulation (MySQL has no FULL JOIN): LEFT UNION RIGHT
SELECT c.customer_id, o.order_id
FROM   customers c LEFT  JOIN orders o ON o.customer_id = c.customer_id
UNION
SELECT c.customer_id, o.order_id
FROM   customers c RIGHT JOIN orders o ON o.customer_id = c.customer_id
LIMIT 10;

-- 6.5 Orders with payment + shipping info (3-way LEFT JOIN, see also vw_order_details)
SELECT o.order_id, o.status, p.payment_method, p.payment_status,
       s.shipping_status, s.shipping_date, s.delivery_date
FROM   orders   o
LEFT JOIN payments p ON p.order_id = o.order_id
LEFT JOIN shipping s ON s.order_id = o.order_id
ORDER BY o.order_id DESC
LIMIT 20;


-- #############################################################################
-- 7. KEY RELATIONSHIPS & DATA-INTEGRITY CHECKS
-- Every query below should return 0 rows on a healthy database.
-- #############################################################################

SELECT 'order without customer' AS problem, o.order_id AS id
FROM   orders o LEFT JOIN customers c ON c.customer_id = o.customer_id
WHERE  c.customer_id IS NULL
UNION ALL
SELECT 'order_item without product', oi.order_item_id
FROM   order_items oi LEFT JOIN products p ON p.product_id = oi.product_id
WHERE  p.product_id IS NULL
UNION ALL
SELECT 'order total <> sum of its items', o.order_id
FROM   orders o
JOIN  (SELECT order_id, SUM(subtotal) AS s FROM order_items GROUP BY order_id) x
       ON x.order_id = o.order_id
WHERE  o.total_amount <> x.s
UNION ALL
SELECT 'delivered order without delivery date', o.order_id
FROM   orders o JOIN shipping s ON s.order_id = o.order_id
WHERE  o.status = 'Delivered' AND s.delivery_date IS NULL;


-- #############################################################################
-- 8. SUBQUERIES
-- #############################################################################

-- 8.1 Products priced above the average price
SELECT name, price
FROM   products
WHERE  price > (SELECT AVG(price) FROM products)
ORDER BY price DESC;

-- 8.2 Orders placed by customers who registered after 2022
SELECT order_id, customer_id, order_date, total_amount
FROM   orders
WHERE  customer_id IN (SELECT customer_id FROM customers
                       WHERE  registration_date >= '2023-01-01')
ORDER BY order_date DESC
LIMIT 20;

-- 8.3 Customer who has spent the most (ties are all returned)
SELECT c.customer_id, TRIM(c.name) AS customer_name, t.total_spent
FROM   customers c
JOIN  (SELECT customer_id, SUM(total_amount) AS total_spent
       FROM   orders WHERE status <> 'Cancelled'
       GROUP BY customer_id) t ON t.customer_id = c.customer_id
WHERE  t.total_spent = (SELECT MAX(s) FROM (SELECT SUM(total_amount) AS s
                                            FROM   orders WHERE status <> 'Cancelled'
                                            GROUP BY customer_id) m);

-- 8.4 Products that have never been ordered (NOT EXISTS)
SELECT p.product_id, p.name, p.stock_quantity
FROM   products p
WHERE  NOT EXISTS (SELECT 1 FROM order_items oi WHERE oi.product_id = p.product_id);

-- 8.5 Correlated subquery: customers who spent more than the average buyer
SELECT customer_id, customer_name, total_spent
FROM  (SELECT c.customer_id,
              TRIM(c.name) AS customer_name,
              (SELECT SUM(o.total_amount)
               FROM   orders o
               WHERE  o.customer_id = c.customer_id
                 AND  o.status <> 'Cancelled') AS total_spent
       FROM   customers c) spend
WHERE  total_spent > (SELECT AVG(s) FROM (SELECT SUM(total_amount) AS s
                                          FROM   orders
                                          WHERE  status <> 'Cancelled'
                                          GROUP BY customer_id) a)
ORDER BY total_spent DESC;


-- #############################################################################
-- 9. DATE & TIME FUNCTIONS
-- #############################################################################

-- 9.1 Orders per month (extract the month)
SELECT YEAR(order_date) AS yr, MONTH(order_date) AS mth, COUNT(*) AS orders_count
FROM   orders
GROUP BY YEAR(order_date), MONTH(order_date)
ORDER BY yr, mth;

-- 9.2 Delivery time in days = delivery_date - shipping_date
SELECT order_id, shipping_date, delivery_date,
       DATEDIFF(delivery_date, shipping_date) AS delivery_days
FROM   shipping
WHERE  delivery_date IS NOT NULL
ORDER BY delivery_days DESC
LIMIT 20;

SELECT ROUND(AVG(DATEDIFF(delivery_date, shipping_date)), 2) AS avg_delivery_days
FROM   shipping
WHERE  delivery_date IS NOT NULL;

-- 9.3 order_date formatted as DD-MM-YYYY
SELECT order_id, order_date, DATE_FORMAT(order_date, '%d-%m-%Y') AS order_date_ddmmyyyy
FROM   orders
ORDER BY order_date DESC
LIMIT 20;


-- #############################################################################
-- 10. STRING FUNCTIONS
-- #############################################################################

-- 10.1 Product names in UPPER case
SELECT product_id, UPPER(name) AS product_name FROM products;

-- 10.2 Trim whitespace from customer names (preview, then clean the data)
SELECT customer_id, CONCAT('[', name, ']') AS before_trim, CONCAT('[', TRIM(name), ']') AS after_trim
FROM   customers
WHERE  name <> TRIM(name);

UPDATE customers SET name = TRIM(name) WHERE name <> TRIM(name);

-- 10.3 Missing e-mails shown as "Not Provided"
-- (done at read time so the column keeps NULL and the UNIQUE constraint keeps working)
SELECT customer_id, TRIM(name) AS customer_name,
       COALESCE(NULLIF(TRIM(email), ''), 'Not Provided') AS email
FROM   customers
ORDER BY (email IS NULL) DESC, customer_id
LIMIT 20;


-- #############################################################################
-- 11. WINDOW FUNCTIONS
-- #############################################################################

-- 11.1 Rank customers by total spending
SELECT customer_id,
       customer_name,
       total_spent,
       RANK()       OVER (ORDER BY total_spent DESC) AS spend_rank,
       DENSE_RANK() OVER (ORDER BY total_spent DESC) AS spend_dense_rank
FROM   vw_customer_spending
WHERE  orders_placed > 0
ORDER BY spend_rank
LIMIT 20;

-- 11.2 Cumulative revenue per month
SELECT order_month,
       revenue,
       SUM(revenue) OVER (ORDER BY order_month) AS cumulative_revenue
FROM   vw_monthly_revenue
ORDER BY order_month;

-- 11.3 Running total of orders placed
SELECT order_id, order_date,
       COUNT(*) OVER (ORDER BY order_date, order_id
                      ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS running_order_count
FROM   orders
ORDER BY order_date, order_id
LIMIT 20;


-- #############################################################################
-- 12. CASE EXPRESSIONS
-- #############################################################################

-- 12.1 Customer loyalty status:  Gold > 50,000 | Silver 20,000-50,000 | Bronze otherwise
SELECT c.customer_id,
       TRIM(c.name)                      AS customer_name,
       COALESCE(SUM(o.total_amount), 0)  AS total_spent,
       CASE
           WHEN COALESCE(SUM(o.total_amount), 0) >  50000                THEN 'Gold'
           WHEN COALESCE(SUM(o.total_amount), 0) BETWEEN 20000 AND 50000 THEN 'Silver'
           ELSE 'Bronze'
       END                               AS Loyalty_Status
FROM   customers c
LEFT JOIN orders o ON o.customer_id = c.customer_id AND o.status <> 'Cancelled'
GROUP BY c.customer_id, c.name
ORDER BY total_spent DESC
LIMIT 20;

-- 12.2 Product sales category: Best Seller > 500 units | Popular 200-500 | Regular
SELECT p.product_id, p.name,
       COALESCE(SUM(oi.quantity), 0) AS units_sold,
       CASE
           WHEN COALESCE(SUM(oi.quantity), 0) >  500               THEN 'Best Seller'
           WHEN COALESCE(SUM(oi.quantity), 0) BETWEEN 200 AND 500  THEN 'Popular'
           ELSE 'Regular'
       END AS sales_category
FROM   products p
LEFT JOIN order_items oi ON oi.product_id = p.product_id
LEFT JOIN orders      o  ON o.order_id = oi.order_id AND o.status <> 'Cancelled'
WHERE  oi.order_item_id IS NULL OR o.order_id IS NOT NULL
GROUP BY p.product_id, p.name
ORDER BY units_sold DESC;


-- #############################################################################
-- 13. ADVANCED ANALYTICS  (CTEs, window functions, views, EXPLAIN)
-- #############################################################################

-- 13.1 Month-over-month revenue growth (CTE + LAG)
WITH monthly AS (
    SELECT order_month, revenue FROM vw_monthly_revenue
)
SELECT order_month,
       revenue,
       LAG(revenue) OVER (ORDER BY order_month) AS previous_month,
       ROUND(100 * (revenue - LAG(revenue) OVER (ORDER BY order_month))
                 / NULLIF(LAG(revenue) OVER (ORDER BY order_month), 0), 2) AS mom_growth_pct
FROM   monthly
ORDER BY order_month DESC
LIMIT 12;

-- 13.2 Best-selling product in every category (ROW_NUMBER per partition)
SELECT category_name, product_name, units_sold, revenue
FROM  (SELECT category_name, product_name, units_sold, revenue,
              ROW_NUMBER() OVER (PARTITION BY category_name ORDER BY units_sold DESC) AS rn
       FROM   vw_product_sales) ranked
WHERE  rn = 1
ORDER BY units_sold DESC;

-- 13.3 Repeat-customer rate (CTE)
WITH orders_per_customer AS (
    SELECT customer_id, COUNT(*) AS n
    FROM   orders WHERE status <> 'Cancelled'
    GROUP BY customer_id
)
SELECT COUNT(*)                                   AS buying_customers,
       SUM(n > 1)                                 AS repeat_customers,
       ROUND(100 * SUM(n > 1) / COUNT(*), 2)      AS repeat_rate_pct
FROM   orders_per_customer;

-- 13.4 Payment-method performance
SELECT payment_method,
       COUNT(*)                                                   AS payments,
       SUM(payment_status = 'Paid')                               AS paid,
       SUM(payment_status = 'Failed')                             AS failed,
       ROUND(100 * SUM(payment_status = 'Failed') / COUNT(*), 2)  AS failure_rate_pct
FROM   payments
GROUP BY payment_method;

-- 13.5 Low-stock alert (stock below 25 units, best sellers first)
SELECT product_name, stock_quantity, units_sold
FROM   vw_product_sales
WHERE  stock_quantity < 25
ORDER BY units_sold DESC;

-- 13.6 Cancel a Pending order - restores stock and writes an audit log row
CALL sp_place_order(@customer_id, @product_id, 1, 'PayPal', @tmp_order_id);
CALL sp_cancel_order(@tmp_order_id);
SELECT order_id, status FROM orders WHERE order_id = @tmp_order_id;
SELECT * FROM order_status_log WHERE order_id = @tmp_order_id;

-- 13.7 Query plan: confirm the (status, order_date) composite index is used
EXPLAIN SELECT order_id FROM orders
        WHERE  status = 'Pending' AND order_date >= CURRENT_DATE - INTERVAL 30 DAY;

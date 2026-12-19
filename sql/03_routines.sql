-- =============================================================================
-- 03_routines.sql  |  Function, views, stored procedures and triggers
-- NOTE: uses DELIMITER, so run with the `mysql` CLI or MySQL Workbench.
-- =============================================================================

USE ecommerce_management;

-- -----------------------------------------------------------------------------
-- FUNCTION: loyalty tier from lifetime spend
--   Gold   : above   50,000
--   Silver : 20,000 - 50,000
--   Bronze : otherwise
-- -----------------------------------------------------------------------------
DROP FUNCTION IF EXISTS fn_loyalty_status;
DELIMITER $$
CREATE FUNCTION fn_loyalty_status(p_total_spent DECIMAL(14,2))
RETURNS VARCHAR(10)
DETERMINISTIC
BEGIN
    RETURN CASE
        WHEN p_total_spent > 50000                THEN 'Gold'
        WHEN p_total_spent BETWEEN 20000 AND 50000 THEN 'Silver'
        ELSE 'Bronze'
    END;
END$$
DELIMITER ;

-- -----------------------------------------------------------------------------
-- VIEWS  (cancelled orders never count towards revenue / spend / units sold)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_order_details AS
SELECT  o.order_id,
        o.order_date,
        o.status                AS order_status,
        c.customer_id,
        TRIM(c.name)            AS customer_name,
        o.total_amount,
        p.payment_method,
        p.payment_status,
        s.shipping_status,
        s.shipping_date,
        s.delivery_date
FROM        orders    o
JOIN        customers c ON c.customer_id = o.customer_id
LEFT JOIN   payments  p ON p.order_id    = o.order_id
LEFT JOIN   shipping  s ON s.order_id    = o.order_id;

CREATE OR REPLACE VIEW vw_customer_spending AS
SELECT  c.customer_id,
        TRIM(c.name)                                   AS customer_name,
        COUNT(o.order_id)                              AS orders_placed,
        COALESCE(SUM(o.total_amount), 0)               AS total_spent,
        fn_loyalty_status(COALESCE(SUM(o.total_amount), 0)) AS loyalty_status
FROM        customers c
LEFT JOIN   orders    o ON o.customer_id = c.customer_id
                       AND o.status <> 'Cancelled'
GROUP BY c.customer_id, c.name;

CREATE OR REPLACE VIEW vw_product_sales AS
SELECT  pr.product_id,
        pr.name                          AS product_name,
        cat.category_name,
        pr.price,
        pr.stock_quantity,
        COALESCE(s.units_sold, 0)        AS units_sold,
        COALESCE(s.revenue, 0)           AS revenue,
        CASE
            WHEN COALESCE(s.units_sold, 0) > 500               THEN 'Best Seller'
            WHEN COALESCE(s.units_sold, 0) BETWEEN 200 AND 500 THEN 'Popular'
            ELSE 'Regular'
        END                              AS sales_category
FROM        products   pr
JOIN        categories cat ON cat.category_id = pr.category_id
LEFT JOIN  (SELECT  oi.product_id,
                    SUM(oi.quantity) AS units_sold,
                    SUM(oi.subtotal) AS revenue
            FROM    order_items oi
            JOIN    orders o ON o.order_id = oi.order_id
            WHERE   o.status <> 'Cancelled'
            GROUP BY oi.product_id) s ON s.product_id = pr.product_id;

CREATE OR REPLACE VIEW vw_monthly_revenue AS
SELECT  DATE_FORMAT(order_date, '%Y-%m') AS order_month,
        COUNT(*)                         AS orders_count,
        SUM(total_amount)                AS revenue
FROM    orders
WHERE   status <> 'Cancelled'
GROUP BY DATE_FORMAT(order_date, '%Y-%m');

-- -----------------------------------------------------------------------------
-- TRIGGERS
-- -----------------------------------------------------------------------------
DELIMITER $$

-- Auto-calculate subtotal when the caller leaves it NULL.
CREATE TRIGGER trg_order_items_bi
BEFORE INSERT ON order_items
FOR EACH ROW
BEGIN
    IF NEW.subtotal IS NULL THEN
        SET NEW.subtotal = NEW.quantity *
            (SELECT price FROM products WHERE product_id = NEW.product_id);
    END IF;
END$$

-- Audit trail for order status changes.
CREATE TRIGGER trg_orders_au
AFTER UPDATE ON orders
FOR EACH ROW
BEGIN
    IF OLD.status <> NEW.status THEN
        INSERT INTO order_status_log (order_id, old_status, new_status)
        VALUES (NEW.order_id, OLD.status, NEW.status);
    END IF;
END$$

DELIMITER ;

-- -----------------------------------------------------------------------------
-- STORED PROCEDURES
-- -----------------------------------------------------------------------------
DELIMITER $$

-- Place an order for ONE product. Checks stock, creates order + item + payment
-- and decrements stock - all in a single transaction.
CREATE PROCEDURE sp_place_order(
    IN  p_customer_id    INT UNSIGNED,
    IN  p_product_id     INT UNSIGNED,
    IN  p_quantity       INT,
    IN  p_payment_method VARCHAR(20),
    OUT p_order_id       INT UNSIGNED
)
BEGIN
    DECLARE v_price DECIMAL(10,2);
    DECLARE v_stock INT;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_quantity IS NULL OR p_quantity <= 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Quantity must be greater than zero';
    END IF;

    START TRANSACTION;

    -- lock the product row so two buyers cannot oversell the same stock
    SELECT price, stock_quantity INTO v_price, v_stock
    FROM   products
    WHERE  product_id = p_product_id
    FOR UPDATE;

    IF v_price IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Product not found';
    END IF;
    IF v_stock < p_quantity THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Insufficient stock';
    END IF;

    INSERT INTO orders (customer_id, order_date, total_amount, status)
    VALUES (p_customer_id, CURRENT_DATE, v_price * p_quantity, 'Pending');
    SET p_order_id = LAST_INSERT_ID();

    INSERT INTO order_items (order_id, product_id, quantity, subtotal)
    VALUES (p_order_id, p_product_id, p_quantity, v_price * p_quantity);

    INSERT INTO payments (order_id, payment_date, payment_method, payment_status)
    VALUES (p_order_id, CURRENT_DATE, p_payment_method, 'Pending');

    UPDATE products
    SET    stock_quantity = stock_quantity - p_quantity
    WHERE  product_id = p_product_id;

    COMMIT;
END$$

-- Cancel an order that has not shipped yet and put the stock back.
CREATE PROCEDURE sp_cancel_order(IN p_order_id INT UNSIGNED)
BEGIN
    DECLARE v_status VARCHAR(20);

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    SELECT status INTO v_status FROM orders WHERE order_id = p_order_id FOR UPDATE;

    IF v_status IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Order not found';
    ELSEIF v_status <> 'Pending' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only Pending orders can be cancelled';
    END IF;

    UPDATE products pr
    JOIN   order_items oi ON oi.product_id = pr.product_id
    SET    pr.stock_quantity = pr.stock_quantity + oi.quantity
    WHERE  oi.order_id = p_order_id;

    UPDATE orders   SET status         = 'Cancelled' WHERE order_id = p_order_id;
    UPDATE payments SET payment_status = 'Failed'
    WHERE  order_id = p_order_id AND payment_status = 'Pending';

    COMMIT;
END$$

-- Housekeeping: delete orders cancelled more than 30 days ago.
-- order_items, payments and shipping rows go with them (ON DELETE CASCADE).
CREATE PROCEDURE sp_purge_old_cancelled_orders(OUT p_deleted INT)
BEGIN
    DELETE FROM orders
    WHERE  status = 'Cancelled'
      AND  order_date < CURRENT_DATE - INTERVAL 30 DAY;
    SET p_deleted = ROW_COUNT();
END$$

DELIMITER ;

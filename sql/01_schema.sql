-- =============================================================================
-- 01_schema.sql  |  E-Commerce Order Management System
-- Creates the database, tables, constraints and indexes.
-- Target: MySQL 8.0+  (tested on MySQL-compatible engines)
-- =============================================================================

DROP DATABASE IF EXISTS ecommerce_management;
CREATE DATABASE ecommerce_management
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_unicode_ci;
USE ecommerce_management;

-- -----------------------------------------------------------------------------
-- 1. Categories
-- -----------------------------------------------------------------------------
CREATE TABLE categories (
    category_id   INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    category_name VARCHAR(100)  NOT NULL,
    PRIMARY KEY (category_id),
    CONSTRAINT uq_categories_name UNIQUE (category_name)
) ENGINE = InnoDB;

-- -----------------------------------------------------------------------------
-- 2. Products
-- -----------------------------------------------------------------------------
CREATE TABLE products (
    product_id     INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    name           VARCHAR(150)  NOT NULL,
    category_id    INT UNSIGNED  NOT NULL,
    price          DECIMAL(10,2) NOT NULL,
    stock_quantity INT           NOT NULL DEFAULT 0,
    added_date     DATE          NOT NULL DEFAULT (CURRENT_DATE),
    PRIMARY KEY (product_id),
    CONSTRAINT fk_products_category
        FOREIGN KEY (category_id) REFERENCES categories (category_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT uq_products_name UNIQUE (name),
    CONSTRAINT chk_products_price CHECK (price >= 0),
    CONSTRAINT chk_products_stock CHECK (stock_quantity >= 0),
    INDEX idx_products_category (category_id),
    INDEX idx_products_price (price)
) ENGINE = InnoDB;

-- -----------------------------------------------------------------------------
-- 3. Customers   (email is optional but unique when present)
-- -----------------------------------------------------------------------------
CREATE TABLE customers (
    customer_id       INT UNSIGNED NOT NULL AUTO_INCREMENT,
    name              VARCHAR(120) NOT NULL,
    email             VARCHAR(150) NULL,
    phone_number      VARCHAR(20)  NULL,
    address           VARCHAR(255) NULL,
    registration_date DATE         NOT NULL DEFAULT (CURRENT_DATE),
    PRIMARY KEY (customer_id),
    CONSTRAINT uq_customers_email UNIQUE (email),
    INDEX idx_customers_registration (registration_date)
) ENGINE = InnoDB;

-- -----------------------------------------------------------------------------
-- 4. Orders
-- -----------------------------------------------------------------------------
CREATE TABLE orders (
    order_id     INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    customer_id  INT UNSIGNED  NOT NULL,
    order_date   DATE          NOT NULL,
    total_amount DECIMAL(12,2) NOT NULL DEFAULT 0.00,
    status       ENUM('Pending','Shipped','Delivered','Cancelled')
                               NOT NULL DEFAULT 'Pending',
    PRIMARY KEY (order_id),
    CONSTRAINT fk_orders_customer
        FOREIGN KEY (customer_id) REFERENCES customers (customer_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT chk_orders_total CHECK (total_amount >= 0),
    INDEX idx_orders_customer (customer_id),
    INDEX idx_orders_date (order_date),
    INDEX idx_orders_status_date (status, order_date)
) ENGINE = InnoDB;

-- -----------------------------------------------------------------------------
-- 5. Order_Items
-- -----------------------------------------------------------------------------
CREATE TABLE order_items (
    order_item_id INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    order_id      INT UNSIGNED  NOT NULL,
    product_id    INT UNSIGNED  NOT NULL,
    quantity      INT           NOT NULL,
    subtotal      DECIMAL(12,2) NULL,          -- auto-filled by trigger when NULL
    PRIMARY KEY (order_item_id),
    CONSTRAINT fk_items_order
        FOREIGN KEY (order_id) REFERENCES orders (order_id)
        ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_items_product
        FOREIGN KEY (product_id) REFERENCES products (product_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT chk_items_qty CHECK (quantity > 0),
    INDEX idx_items_order (order_id),
    INDEX idx_items_product (product_id)
) ENGINE = InnoDB;

-- -----------------------------------------------------------------------------
-- 6. Payments
-- -----------------------------------------------------------------------------
CREATE TABLE payments (
    payment_id     INT UNSIGNED NOT NULL AUTO_INCREMENT,
    order_id       INT UNSIGNED NOT NULL,
    payment_date   DATE         NOT NULL,
    payment_method ENUM('Credit Card','PayPal','UPI') NOT NULL,
    payment_status ENUM('Paid','Pending','Failed')    NOT NULL DEFAULT 'Pending',
    PRIMARY KEY (payment_id),
    CONSTRAINT fk_payments_order
        FOREIGN KEY (order_id) REFERENCES orders (order_id)
        ON UPDATE CASCADE ON DELETE CASCADE,
    INDEX idx_payments_order (order_id),
    INDEX idx_payments_status (payment_status)
) ENGINE = InnoDB;

-- -----------------------------------------------------------------------------
-- 7. Shipping
-- -----------------------------------------------------------------------------
CREATE TABLE shipping (
    shipping_id     INT UNSIGNED NOT NULL AUTO_INCREMENT,
    order_id        INT UNSIGNED NOT NULL,
    shipping_date   DATE         NOT NULL,
    delivery_date   DATE         NULL,
    shipping_status ENUM('Dispatched','In Transit','Delivered')
                                 NOT NULL DEFAULT 'Dispatched',
    PRIMARY KEY (shipping_id),
    CONSTRAINT fk_shipping_order
        FOREIGN KEY (order_id) REFERENCES orders (order_id)
        ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT chk_shipping_dates
        CHECK (delivery_date IS NULL OR delivery_date >= shipping_date),
    INDEX idx_shipping_order (order_id)
) ENGINE = InnoDB;

-- -----------------------------------------------------------------------------
-- Audit table (advanced): every status change on an order is logged here.
-- -----------------------------------------------------------------------------
CREATE TABLE order_status_log (
    log_id     INT UNSIGNED NOT NULL AUTO_INCREMENT,
    order_id   INT UNSIGNED NOT NULL,
    old_status VARCHAR(20)  NOT NULL,
    new_status VARCHAR(20)  NOT NULL,
    changed_at TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (log_id),
    INDEX idx_log_order (order_id)
) ENGINE = InnoDB;

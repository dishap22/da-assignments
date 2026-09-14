-- Snowflake schema DDL, Brazilian e-commerce dataset (DuckDB)
-- Fact grain: one row per order item.
-- Tables are created parent-first so every FOREIGN KEY resolves at creation time.

-- ============================================================
-- GEOGRAPHY HIERARCHY:  zip_code -> city -> state -> region
-- ============================================================
CREATE TABLE dim_region (
    region_id INTEGER PRIMARY KEY,
    region_name VARCHAR NOT NULL
);

CREATE TABLE dim_state (
    state_code VARCHAR(2) PRIMARY KEY,
    state_name VARCHAR,
    region_id INTEGER NOT NULL,
    FOREIGN KEY (region_id) REFERENCES dim_region(region_id)
);

CREATE TABLE dim_city (
    city_id INTEGER PRIMARY KEY,
    city_name VARCHAR NOT NULL,
    state_code VARCHAR(2) NOT NULL,
    FOREIGN KEY (state_code) REFERENCES dim_state(state_code)
);

CREATE TABLE dim_zip_code (
    zip_code_prefix VARCHAR(5) PRIMARY KEY,
    city_id INTEGER NOT NULL,
    FOREIGN KEY (city_id) REFERENCES dim_city(city_id)
);

-- ============================================================
-- PRODUCT HIERARCHY:  product -> category
-- ============================================================
CREATE TABLE dim_category (
    category_id INTEGER PRIMARY KEY,
    product_category_name VARCHAR,
    product_category_name_english VARCHAR
);

CREATE TABLE dim_product (
    product_id VARCHAR PRIMARY KEY,
    product_name_lenght INTEGER,
    product_description_lenght INTEGER,
    product_photos_qty INTEGER,
    product_weight_g INTEGER,
    product_length_cm INTEGER,
    product_height_cm INTEGER,
    product_width_cm INTEGER,
    category_id INTEGER NOT NULL,
    FOREIGN KEY (category_id) REFERENCES dim_category(category_id)
);

-- ============================================================
-- SELLER HIERARCHY:  seller -> acquisition
-- ============================================================
CREATE TABLE dim_acquisition (
    acquisition_id INTEGER PRIMARY KEY,
    business_segment VARCHAR,
    lead_type VARCHAR,
    lead_origin VARCHAR,
    won_date TIMESTAMP
);

-- NOTE: seller stores ONLY zip_code_prefix (not city/state)
--       so that sellers use the SAME geography hierarchy as customers.
CREATE TABLE dim_seller (
    seller_id VARCHAR PRIMARY KEY,
    seller_zip_code_prefix VARCHAR(5) NOT NULL,
    acquisition_id INTEGER,
    FOREIGN KEY (seller_zip_code_prefix) REFERENCES dim_zip_code(zip_code_prefix),
    FOREIGN KEY (acquisition_id) REFERENCES dim_acquisition(acquisition_id)
);

-- ============================================================
-- CUSTOMER  (only zip_code_prefix; geography via join)
-- ============================================================
CREATE TABLE dim_customer (
    customer_id VARCHAR PRIMARY KEY,
    customer_unique_id VARCHAR,
    customer_zip_code_prefix VARCHAR(5) NOT NULL,
    FOREIGN KEY (customer_zip_code_prefix) REFERENCES dim_zip_code(zip_code_prefix)
);

-- ============================================================
-- DATE DIMENSION  (year -> quarter -> month -> day)
-- ============================================================
CREATE TABLE dim_date (
    date_key INTEGER PRIMARY KEY,     -- YYYYMMDD
    full_date DATE NOT NULL,
    year INTEGER NOT NULL,
    quarter INTEGER NOT NULL,
    month INTEGER NOT NULL,
    month_name VARCHAR NOT NULL,
    day INTEGER NOT NULL,
    day_of_week INTEGER NOT NULL,
    day_name VARCHAR NOT NULL
);

-- ============================================================
-- ORDER / PAYMENT / REVIEW  (order-level dimensions)
-- ============================================================
CREATE TABLE dim_order (
    order_id VARCHAR PRIMARY KEY,
    order_status VARCHAR,
    order_purchase_timestamp TIMESTAMP,
    order_approved_at TIMESTAMP,
    order_delivered_carrier_date TIMESTAMP,
    order_delivered_customer_date TIMESTAMP,
    order_estimated_delivery_date TIMESTAMP
);

CREATE TABLE dim_payment (
    payment_id INTEGER PRIMARY KEY,
    order_id VARCHAR NOT NULL,
    payment_sequential INTEGER,
    payment_type VARCHAR,
    payment_installments INTEGER,
    payment_value DECIMAL(10,2),
    FOREIGN KEY (order_id) REFERENCES dim_order(order_id)
);

CREATE TABLE dim_review (
    review_id VARCHAR PRIMARY KEY,
    order_id VARCHAR NOT NULL,
    review_score INTEGER,
    review_comment_title VARCHAR,
    review_comment_message VARCHAR,
    review_creation_date TIMESTAMP,
    review_answer_timestamp TIMESTAMP,
    FOREIGN KEY (order_id) REFERENCES dim_order(order_id)
);

-- ============================================================
-- FACT TABLE  (grain: one row per order item)
-- ============================================================
CREATE TABLE fct_orders (
    order_id VARCHAR NOT NULL,
    order_item_id INTEGER NOT NULL,
    product_id VARCHAR NOT NULL,
    seller_id VARCHAR NOT NULL,
    customer_id VARCHAR NOT NULL,
    payment_id INTEGER,
    review_id VARCHAR,
    date_key INTEGER,
    price DECIMAL(10,2),
    freight_value DECIMAL(10,2),
    total_revenue DECIMAL(12,2),
    PRIMARY KEY (order_id, order_item_id),
    FOREIGN KEY (order_id)    REFERENCES dim_order(order_id),
    FOREIGN KEY (product_id)  REFERENCES dim_product(product_id),
    FOREIGN KEY (seller_id)   REFERENCES dim_seller(seller_id),
    FOREIGN KEY (customer_id) REFERENCES dim_customer(customer_id),
    FOREIGN KEY (payment_id)  REFERENCES dim_payment(payment_id),
    FOREIGN KEY (review_id)   REFERENCES dim_review(review_id),
    FOREIGN KEY (date_key)    REFERENCES dim_date(date_key)
);

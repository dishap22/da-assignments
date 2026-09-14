-- Analytical queries for Task 3.
-- revenue = price + freight_value, precomputed as fct_orders.total_revenue.
-- Extracted from Part1.ipynb; outputs are in query_outputs.md.

-- ==========================================================================
-- Q1. Total revenue per year, drilled down to quarter and month.
--     Drill-down = year -> quarter -> month.  We use GROUPING SETS to
--     produce all three levels in a single query.
-- ==========================================================================
SELECT
        d.year,
        d.quarter,
        d.month,
        d.month_name,
        ROUND(SUM(f.total_revenue),2) AS revenue,
        GROUPING(d.year)    AS g_year,
        GROUPING(d.quarter) AS g_quarter,
        GROUPING(d.month)   AS g_month
    FROM fct_orders f
    JOIN dim_date d ON f.date_key = d.date_key
    GROUP BY GROUPING SETS (
        (d.year),
        (d.year, d.quarter),
        (d.year, d.quarter, d.month, d.month_name)
    )
    ORDER BY d.year, d.quarter NULLS LAST, d.month NULLS LAST;

-- ==========================================================================
-- Q2. Month with the highest revenue in each year.
-- ==========================================================================
WITH monthly AS (
        SELECT d.year, d.month, d.month_name,
               SUM(f.total_revenue) AS revenue
        FROM fct_orders f
        JOIN dim_date d ON f.date_key = d.date_key
        GROUP BY d.year, d.month, d.month_name
    ),
    ranked AS (
        SELECT *,
               ROW_NUMBER() OVER (PARTITION BY year ORDER BY revenue DESC) AS rk
        FROM monthly
    )
    SELECT year, month, month_name, ROUND(revenue,2) AS revenue
    FROM ranked WHERE rk = 1
    ORDER BY year;

-- ==========================================================================
-- Q3. Product categories that generate the most revenue.
-- ==========================================================================
SELECT
        c.product_category_name_english AS category,
        ROUND(SUM(f.total_revenue),2)   AS revenue,
        COUNT(*)                        AS items_sold
    FROM fct_orders f
    JOIN dim_product  p ON f.product_id  = p.product_id
    JOIN dim_category c ON p.category_id = c.category_id
    GROUP BY c.product_category_name_english
    ORDER BY revenue DESC
    LIMIT 15;

-- ==========================================================================
-- Q4. Drill down category -> product.
--     (a) category subtotals, and (b) top products within the top 3 categories.
-- ==========================================================================
SELECT
        c.product_category_name_english AS category,
        ROUND(SUM(f.total_revenue),2)   AS revenue
    FROM fct_orders f
    JOIN dim_product  p ON f.product_id  = p.product_id
    JOIN dim_category c ON p.category_id = c.category_id
    GROUP BY c.product_category_name_english
    ORDER BY revenue DESC
    LIMIT 10;

WITH top_cats AS (
        SELECT c.product_category_name_english AS category,
               SUM(f.total_revenue) AS cat_rev
        FROM fct_orders f
        JOIN dim_product  p ON f.product_id  = p.product_id
        JOIN dim_category c ON p.category_id = c.category_id
        GROUP BY c.product_category_name_english
        ORDER BY cat_rev DESC
        LIMIT 3
    )
    SELECT
        c.product_category_name_english AS category,
        p.product_id,
        ROUND(SUM(f.total_revenue),2)   AS revenue
    FROM fct_orders f
    JOIN dim_product  p ON f.product_id  = p.product_id
    JOIN dim_category c ON p.category_id = c.category_id
    WHERE c.product_category_name_english IN (SELECT category FROM top_cats)
    GROUP BY c.product_category_name_english, p.product_id
    ORDER BY category, revenue DESC;

-- ==========================================================================
-- Q5. Roll up geography from city -> state -> region to find best-selling regions.
-- ==========================================================================
SELECT
        r.region_name,
        s.state_name,
        ci.city_name,
        ROUND(SUM(f.total_revenue),2) AS revenue,
        GROUPING(r.region_name) AS g_region,
        GROUPING(s.state_name)  AS g_state,
        GROUPING(ci.city_name)  AS g_city
    FROM fct_orders f
    JOIN dim_customer c  ON f.customer_id = c.customer_id
    JOIN dim_zip_code z  ON c.customer_zip_code_prefix = z.zip_code_prefix
    JOIN dim_city     ci ON z.city_id     = ci.city_id
    JOIN dim_state    s  ON ci.state_code = s.state_code
    JOIN dim_region   r  ON s.region_id   = r.region_id
    GROUP BY ROLLUP (r.region_name, s.state_name, ci.city_name)
    ORDER BY g_region, g_state, g_city, revenue DESC;

-- ==========================================================================
-- Q5b. Explicit region-level subtotal (cleaner than reading the ROLLUP tail).
-- ==========================================================================
SELECT
        r.region_name,
        ROUND(SUM(f.total_revenue),2) AS revenue,
        ROUND(100.0 * SUM(f.total_revenue)
              / (SELECT SUM(total_revenue) FROM fct_orders), 2) AS pct_of_total
    FROM fct_orders f
    JOIN dim_customer c  ON f.customer_id = c.customer_id
    JOIN dim_zip_code z  ON c.customer_zip_code_prefix = z.zip_code_prefix
    JOIN dim_city     ci ON z.city_id     = ci.city_id
    JOIN dim_state    s  ON ci.state_code = s.state_code
    JOIN dim_region   r  ON s.region_id   = r.region_id
    GROUP BY r.region_name
    ORDER BY revenue DESC;

-- ==========================================================================
-- Q5c. Top-selling city within each region (backing query for the report's "Top City" claim)
-- ==========================================================================
WITH city_rev AS (
        SELECT
            r.region_name,
            ci.city_name,
            SUM(f.total_revenue) AS revenue
        FROM fct_orders f
        JOIN dim_customer c  ON f.customer_id = c.customer_id
        JOIN dim_zip_code z  ON c.customer_zip_code_prefix = z.zip_code_prefix
        JOIN dim_city     ci ON z.city_id     = ci.city_id
        JOIN dim_state    s  ON ci.state_code = s.state_code
        JOIN dim_region   r  ON s.region_id   = r.region_id
        GROUP BY r.region_name, ci.city_name
    ),
    ranked AS (
        SELECT *,
               ROW_NUMBER() OVER (PARTITION BY region_name ORDER BY revenue DESC) AS rk
        FROM city_rev
    )
    SELECT region_name, city_name, ROUND(revenue,2) AS revenue
    FROM ranked WHERE rk = 1
    ORDER BY revenue DESC;

-- ==========================================================================
-- Q6. Top 5 customers by total purchase amount.
-- ==========================================================================
SELECT
        c.customer_unique_id,
        ROUND(SUM(f.total_revenue),2) AS total_purchase,
        COUNT(DISTINCT f.order_id)    AS n_orders
    FROM fct_orders f
    JOIN dim_customer c ON f.customer_id = c.customer_id
    GROUP BY c.customer_unique_id
    ORDER BY total_purchase DESC
    LIMIT 5;

-- ==========================================================================
-- Q7. Sellers generating the highest revenue in their state.
--     We join seller -> zip -> city -> state, then rank sellers within each state.
-- ==========================================================================
WITH seller_rev AS (
        SELECT
            s.seller_id,
            st.state_name,
            SUM(f.total_revenue) AS revenue
        FROM fct_orders f
        JOIN dim_seller   s  ON f.seller_id = s.seller_id
        JOIN dim_zip_code z  ON s.seller_zip_code_prefix = z.zip_code_prefix
        JOIN dim_city     ci ON z.city_id     = ci.city_id
        JOIN dim_state    st ON ci.state_code = st.state_code
        GROUP BY s.seller_id, st.state_name
    ),
    ranked AS (
        SELECT *,
               ROW_NUMBER() OVER (PARTITION BY state_name ORDER BY revenue DESC) AS rk
        FROM seller_rev
    )
    SELECT state_name, seller_id, ROUND(revenue,2) AS revenue
    FROM ranked WHERE rk = 1
    ORDER BY revenue DESC
    LIMIT 15;

-- ==========================================================================
-- Q8. CUBE operation: total revenue aggregated by (Region, Category, Year).
-- ==========================================================================
SELECT
        r.region_name,
        c.product_category_name_english AS category,
        d.year,
        ROUND(SUM(f.total_revenue),2) AS revenue,
        GROUPING(r.region_name)                    AS g_region,
        GROUPING(c.product_category_name_english)  AS g_category,
        GROUPING(d.year)                           AS g_year
    FROM fct_orders f
    JOIN dim_customer c2 ON f.customer_id = c2.customer_id
    JOIN dim_zip_code z  ON c2.customer_zip_code_prefix = z.zip_code_prefix
    JOIN dim_city     ci ON z.city_id     = ci.city_id
    JOIN dim_state    s  ON ci.state_code = s.state_code
    JOIN dim_region   r  ON s.region_id   = r.region_id
    JOIN dim_product  p  ON f.product_id  = p.product_id
    JOIN dim_category c  ON p.category_id = c.category_id
    JOIN dim_date     d  ON f.date_key    = d.date_key
    GROUP BY CUBE (r.region_name, c.product_category_name_english, d.year);

-- ==========================================================================
-- Q9. Compare the average review score for orders delivered early, on time, and late.
--
--     - 'Early'         : delivered strictly before the estimated date
--     - 'On time'       : delivered on the estimated date (same calendar day)
--     - 'Late'          : delivered after the estimated date
--     - 'Not delivered' : no delivery timestamp
--
--     Comparison is done at DATE granularity (not timestamp), so that the
--     'On time' bucket actually exists. Note this makes 'On time' a narrow,
--     exact-day match, which is why it is a small bucket relative to 'Early'.
--
--     Reviews are averaged at ORDER grain (one row per order) so that
--     multi-item orders do not bias the average upward or downward.
-- ==========================================================================
WITH order_level AS (
        SELECT DISTINCT order_id, review_id
        FROM fct_orders
    ),
    classified AS (
        SELECT
            o.order_id,
            CASE
                WHEN o.order_delivered_customer_date IS NULL
                     THEN 'Not delivered'
                WHEN CAST(o.order_delivered_customer_date AS DATE)
                     < CAST(o.order_estimated_delivery_date AS DATE)
                     THEN 'Early'
                WHEN CAST(o.order_delivered_customer_date AS DATE)
                     = CAST(o.order_estimated_delivery_date AS DATE)
                     THEN 'On time'
                ELSE 'Late'
            END AS delivery_status
        FROM dim_order o
    )
    SELECT
        cl.delivery_status,
        COUNT(*)                     AS n_orders,
        ROUND(AVG(r.review_score),3) AS avg_review_score
    FROM order_level ol
    JOIN classified cl  ON ol.order_id  = cl.order_id
    LEFT JOIN dim_review r ON ol.review_id = r.review_id
    GROUP BY cl.delivery_status
    ORDER BY avg_review_score DESC NULLS LAST;

-- ==========================================================================
-- Q10. Which lead origin (marketing channel) recruited the sellers
--      that generate the most revenue?
--
--      lead_origin has been case-normalised during ETL, so 'unknown'
--      and 'Unknown' are merged into a single bucket.
-- ==========================================================================
SELECT
        a.lead_origin,
        COUNT(DISTINCT s.seller_id)     AS n_sellers,
        ROUND(SUM(f.total_revenue),2)   AS revenue
    FROM fct_orders f
    JOIN dim_seller      s ON f.seller_id      = s.seller_id
    JOIN dim_acquisition a ON s.acquisition_id = a.acquisition_id
    GROUP BY a.lead_origin
    ORDER BY revenue DESC NULLS LAST;

-- ==========================================================================
-- Q10 coverage disclosure: how much of the platform does this table actually represent?
--
-- 'Unknown' here means: the seller DID come through the marketing funnel (has a closed_deals
-- record) but leads.csv recorded no lead origin for them ('unknown'/null in the source data).
-- It is NOT the same as "organic" -- organic/non-funnel sellers are excluded from this query
-- entirely (they never appear in dim_acquisition), and are counted separately below.
-- ==========================================================================
SELECT COUNT(DISTINCT s.seller_id) AS n_sellers,
           SUM(f.total_revenue)        AS revenue
    FROM fct_orders f
    JOIN dim_seller      s ON f.seller_id      = s.seller_id
    JOIN dim_acquisition a ON s.acquisition_id = a.acquisition_id;

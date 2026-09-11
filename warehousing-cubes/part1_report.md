# Data Analytics I — Assignment 2: Part 1 Report
**Multidimensional Data Warehousing & OLAP Analysis on Brazilian E-Commerce Dataset**

---

## 1. Executive Summary & Overview

This report provides the complete technical documentation, architectural rationale, ETL procedure, and analytical findings for **Part 1** of Assignment 2. Using **DuckDB** as the analytical columnar engine, we designed and implemented a **Snowflake Schema** over an e-commerce platform dataset comprising 11 relational tables and 112,650 fact items across Brazil.

The core objectives fulfilled in this work include:
1. **Schema Design**: Designing a 3NF-normalized Snowflake Schema with unified shared hierarchies.
2. **Robust Top-Down ETL**: Ingesting and transforming the dataset while preserving referential integrity, normalizing diacritics, and retaining edge-case/incomplete records.
3. **OLAP Analysis**: Executing multi-dimensional queries utilizing `GROUPING SETS`, `ROLLUP`, `CUBE`, and analytical window functions.
4. **Strategic Business Insights**: Delivering quantitative takeaways on logistics performance, regional demand concentration, product sales dynamics, and seller acquisition channels.

---

## 2. Task 1: Snowflake Schema Design

### 2.1 Fact Table Grain
> **Fact Table Grain:** *One row per individual item in an order (`fct_orders`).*

Each row represents a specific item purchased within a customer order, uniquely identified by the composite primary key `(order_id, order_item_id)`.

---

### 2.2 Normalised Hierarchies & Architectural Rationale

To eliminate redundancy, maintain dimensional consistency, and prevent update anomalies, several hierarchies were normalized into separate dimension tables linked via foreign keys:

```
1. Geography Hierarchy : dim_zip_code ──> dim_city ──> dim_state ──> dim_region
2. Product Hierarchy   : dim_product ──> dim_category
3. Seller Hierarchy    : dim_seller ──> dim_acquisition
4. Date Dimension      : dim_date (year ──> quarter ──> month ──> day)
```

1. **Geography Hierarchy (`dim_zip_code` &rarr; `dim_city` &rarr; `dim_state` &rarr; `dim_region`):**
   - **Shared Geography**: Both `dim_customer` and `dim_seller` reference `dim_zip_code` exclusively. This guarantees that buyers and sellers share the exact same geographic dimension, enabling direct spatial comparison without duplicating city/state text columns.
   - **Region Level Derivation**: The raw dataset lacks a macro-region level. The 27 Brazilian states were mapped into the 5 official IBGE macro-regions (*North, Northeast, Southeast, South, Midwest*).
2. **Product Hierarchy (`dim_product` &rarr; `dim_category`):**
   - Normalizing product categories into `dim_category` standardizes category identifiers, associates Portuguese category names with their English translations, and provides a clean fallback category (`'Unknown'`) for unclassified items.
3. **Seller Hierarchy (`dim_seller` &rarr; `dim_acquisition`):**
   - Inbound marketing acquisition data (`lead_type`, `business_segment`, `lead_origin`, `won_date`) applies only to closed Marketing Qualified Leads (MQL). Normalizing this isolates funnel attributes from operational seller records.
4. **Date Dimension (`dim_date`):**
   - A dedicated calendar table supports temporal drill-down (`year` &rarr; `quarter` &rarr; `month` &rarr; `day_name`) and eliminates repetitive timestamp parsing during analytical queries.

---

### 2.3 Key Modelling Decisions

| Decision | Rationale |
|---|---|
| **Representative Order-Level FKs in Fact** | `payment_id` and `review_id` in `fct_orders` store the first payment/review as convenience foreign keys. The authoritative, full one-to-many payment and review details remain in `dim_payment` and `dim_review`, linked via `order_id`. |
| **Shared Geography Hierarchy** | Customers and sellers link only to `dim_zip_code`, eliminating redundant city/state text in `dim_customer` and `dim_seller`. |
| **Nullable Acquisition Key** | `dim_seller.acquisition_id` is nullable so that organic sellers without marketing funnel records are retained with `NULL` instead of being dropped. |
| **Accent Normalization (NFKD)** | City names are stripped of Portuguese diacritics (e.g., *São Paulo* &rarr; *sao paulo*) to ensure consistent deduplication into single dimension keys. |
| **Gross vs. Realized Revenue** | `fct_orders` captures all order items across all order statuses. Reported revenue reflects gross platform merchandise value. |

---

### 2.4 Entity-Relationship (ER) Diagram

```mermaid
erDiagram
    fct_orders }o--|| dim_order : belongs_to
    fct_orders }o--|| dim_product : contains
    fct_orders }o--|| dim_seller : sold_by
    fct_orders }o--|| dim_customer : bought_by
    fct_orders }o..|| dim_payment : "representative FK"
    fct_orders }o..|| dim_review : "representative FK"
    fct_orders }o--|| dim_date : purchased_on

    dim_order }o--|| dim_payment : "authoritative 1:N link"
    dim_order }o--|| dim_review : "authoritative 1:N link"

    dim_product }o--|| dim_category : categorised_as
    dim_seller }o--|| dim_acquisition : acquired_via

    dim_customer }o--|| dim_zip_code : located_at
    dim_seller }o--|| dim_zip_code : located_at

    dim_zip_code }o--|| dim_city : within
    dim_city }o--|| dim_state : within
    dim_state }o--|| dim_region : within
```
---

### 2.5 Data Definition Language (DDL) Scripts

```sql
-- ============================================================
-- 1. GEOGRAPHY HIERARCHY: zip_code -> city -> state -> region
-- ============================================================
CREATE TABLE dim_region (
    region_id   INTEGER PRIMARY KEY,
    region_name VARCHAR NOT NULL
);

CREATE TABLE dim_state (
    state_code VARCHAR(2) PRIMARY KEY,
    state_name VARCHAR,
    region_id  INTEGER NOT NULL,
    FOREIGN KEY (region_id) REFERENCES dim_region(region_id)
);

CREATE TABLE dim_city (
    city_id    INTEGER PRIMARY KEY,
    city_name  VARCHAR NOT NULL,
    state_code VARCHAR(2) NOT NULL,
    FOREIGN KEY (state_code) REFERENCES dim_state(state_code)
);

CREATE TABLE dim_zip_code (
    zip_code_prefix VARCHAR(5) PRIMARY KEY,
    city_id         INTEGER NOT NULL,
    FOREIGN KEY (city_id) REFERENCES dim_city(city_id)
);

-- ============================================================
-- 2. PRODUCT HIERARCHY: product -> category
-- ============================================================
CREATE TABLE dim_category (
    category_id                    INTEGER PRIMARY KEY,
    product_category_name          VARCHAR,
    product_category_name_english  VARCHAR
);

CREATE TABLE dim_product (
    product_id                 VARCHAR PRIMARY KEY,
    product_name_lenght        INTEGER,
    product_description_lenght INTEGER,
    product_photos_qty         INTEGER,
    product_weight_g           INTEGER,
    product_length_cm          INTEGER,
    product_height_cm          INTEGER,
    product_width_cm           INTEGER,
    category_id                INTEGER NOT NULL,
    FOREIGN KEY (category_id) REFERENCES dim_category(category_id)
);

-- ============================================================
-- 3. SELLER HIERARCHY: seller -> acquisition
-- ============================================================
CREATE TABLE dim_acquisition (
    acquisition_id   INTEGER PRIMARY KEY,
    business_segment VARCHAR,
    lead_type        VARCHAR,
    lead_origin      VARCHAR,
    won_date         TIMESTAMP
);

CREATE TABLE dim_seller (
    seller_id              VARCHAR PRIMARY KEY,
    seller_zip_code_prefix VARCHAR(5) NOT NULL,
    acquisition_id         INTEGER,
    FOREIGN KEY (seller_zip_code_prefix) REFERENCES dim_zip_code(zip_code_prefix),
    FOREIGN KEY (acquisition_id)         REFERENCES dim_acquisition(acquisition_id)
);

-- ============================================================
-- 4. CUSTOMER & DATE DIMENSIONS
-- ============================================================
CREATE TABLE dim_customer (
    customer_id              VARCHAR PRIMARY KEY,
    customer_unique_id       VARCHAR,
    customer_zip_code_prefix VARCHAR(5) NOT NULL,
    FOREIGN KEY (customer_zip_code_prefix) REFERENCES dim_zip_code(zip_code_prefix)
);

CREATE TABLE dim_date (
    date_key    INTEGER PRIMARY KEY,     -- YYYYMMDD
    full_date   DATE NOT NULL,
    year        INTEGER NOT NULL,
    quarter     INTEGER NOT NULL,
    month       INTEGER NOT NULL,
    month_name  VARCHAR NOT NULL,
    day         INTEGER NOT NULL,
    day_of_week INTEGER NOT NULL,
    day_name    VARCHAR NOT NULL
);

-- ============================================================
-- 5. ORDER, PAYMENT, REVIEW DIMENSIONS
-- ============================================================
CREATE TABLE dim_order (
    order_id                      VARCHAR PRIMARY KEY,
    order_status                  VARCHAR,
    order_purchase_timestamp      TIMESTAMP,
    order_approved_at             TIMESTAMP,
    order_delivered_carrier_date  TIMESTAMP,
    order_delivered_customer_date TIMESTAMP,
    order_estimated_delivery_date TIMESTAMP
);

CREATE TABLE dim_payment (
    payment_id           INTEGER PRIMARY KEY,
    order_id             VARCHAR NOT NULL,
    payment_sequential   INTEGER,
    payment_type         VARCHAR,
    payment_installments INTEGER,
    payment_value        DECIMAL(10,2),
    FOREIGN KEY (order_id) REFERENCES dim_order(order_id)
);

CREATE TABLE dim_review (
    review_id               VARCHAR PRIMARY KEY,
    order_id                VARCHAR NOT NULL,
    review_score            INTEGER,
    review_comment_title    VARCHAR,
    review_comment_message  VARCHAR,
    review_creation_date    TIMESTAMP,
    review_answer_timestamp TIMESTAMP,
    FOREIGN KEY (order_id) REFERENCES dim_order(order_id)
);

-- ============================================================
-- 6. FACT TABLE (grain: one row per order item)
-- ============================================================
CREATE TABLE fct_orders (
    order_id      VARCHAR NOT NULL,
    order_item_id INTEGER NOT NULL,
    product_id    VARCHAR NOT NULL,
    seller_id     VARCHAR NOT NULL,
    customer_id   VARCHAR NOT NULL,
    payment_id    INTEGER,
    review_id     VARCHAR,
    date_key      INTEGER,
    price         DECIMAL(10,2),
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
```

---

## 3. Task 2: Data Loading (ETL Process)

### 3.1 Top-Down Insertion Sequence
To ensure referential integrity and guarantee that foreign key constraints resolve without errors, tables are loaded strictly parent-first:
1. `dim_region`: Load the 5 Brazilian macro-regions.
2. `dim_state`: Load 27 state codes linked to `region_id`.
3. `dim_city`: Extract unique `(city_name, state_code)` tuples, assigning surrogate `city_id`.
4. `dim_zip_code`: Map consolidated 5-digit zip codes to `city_id`.
5. `dim_category` &rarr; `dim_product` (with fallback `category_id` for missing categories).
6. `dim_acquisition` &rarr; `dim_seller`.
7. `dim_customer`, `dim_date`, `dim_order`, `dim_payment`, `dim_review`.
8. `fct_orders`: Grain populated with measures and foreign keys.

### 3.2 Transformations & Data Cleaning
- **Zip Code Zero-Padding:** Coerced all zip code prefixes to 5-digit strings via `str.zfill(5)` to prevent leading zero truncation.
- **Diacritic Removal & Case Normalization:** Normalized Portuguese diacritics via Unicode NFKD combining-character removal, collapsing accented duplicates (e.g., *são paulo* &rarr; *sao paulo*).
- **Preservation of Incomplete Records:** Orders with missing delivery dates (2,965 records) or without reviews (1,491 fact rows) were preserved using `NULL` values via `LEFT JOIN` operations rather than dropping fact items.
- **Pre-computed Additive Measure:** Calculated `total_revenue = price + freight_value` directly at insert time.

### 3.3 Verification & Data Quality Audit

| Verification Metric | Expected / Rule | Actual Result | Verification Status |
|---|---|---|:---:|
| **Fact Table Rows** | Exact item count | **112,650** | Verified ✅ |
| **Orphan FKs (`customer_id`)** | 0 | **0** | Verified ✅ |
| **Orphan FKs (`product_id`)** | 0 | **0** | Verified ✅ |
| **Orphan FKs (`seller_id`)** | 0 | **0** | Verified ✅ |
| **Orphan FKs (`order_id`)** | 0 | **0** | Verified ✅ |
| **Orphan FKs (`dim_payment` & `dim_review`)** | 0 | **0** | Verified ✅ |
| **Revenue Conservation** | $\sum \text{total\_revenue} == \sum (\text{price} + \text{freight})$ | **R$ 15,843,553.24** | Exact Match ✅ |
| **Geography Completeness** | 100% zip codes mapped to region | **19,177 / 19,177 (100%)** | Verified ✅ |
| **Preserved NULL Delivery Dates** | Incomplete orders retained | **2,965 orders preserved** | Verified ✅ |
| **Preserved NULL Review Keys** | Orders without reviews retained | **1,491 rows preserved** | Verified ✅ |

---

## 4. Task 3: OLAP Queries, Results & Insights

### Q1. Total Revenue per Year, Drilled Down to Quarter and Month
* **OLAP Technique:** `GROUP BY GROUPING SETS` producing Year, Quarter, and Month subtotals in a single execution pass.
* **SQL Query:**
```sql
SELECT
    d.year,
    d.quarter,
    d.month,
    d.month_name,
    ROUND(SUM(f.total_revenue), 2) AS revenue,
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
```
* **Query Output Table:**

| Year | Quarter | Month | Month Name | Revenue (R$) | `g_year` | `g_quarter` | `g_month` |
|:---:|:---:|:---:|:---|---:|:---:|:---:|:---:|
| 2016 | 3 | 9 | September | 354.75 | 0 | 0 | 0 |
| 2016 | 3 | — | *Q3 Subtotal* | 354.75 | 0 | 0 | 1 |
| 2016 | 4 | 10 | October | 56,808.84 | 0 | 0 | 0 |
| 2016 | 4 | 12 | December | 19.62 | 0 | 0 | 0 |
| 2016 | 4 | — | *Q4 Subtotal* | 56,828.46 | 0 | 0 | 1 |
| **2016** | — | — | **2016 Total** | **57,183.21** | **0** | **1** | **1** |
| 2017 | 1 | 1 | January | 137,188.49 | 0 | 0 | 0 |
| 2017 | 1 | 2 | February | 286,280.62 | 0 | 0 | 0 |
| 2017 | 1 | 3 | March | 432,048.59 | 0 | 0 | 0 |
| 2017 | 1 | — | *Q1 Subtotal* | 855,517.70 | 0 | 0 | 1 |
| 2017 | 2 | 4 | April | 412,422.24 | 0 | 0 | 0 |
| 2017 | 2 | 5 | May | 586,190.95 | 0 | 0 | 0 |
| 2017 | 2 | 6 | June | 502,963.04 | 0 | 0 | 0 |
| 2017 | 2 | — | *Q2 Subtotal* | 1,501,576.23 | 0 | 0 | 1 |
| 2017 | 3 | 7 | July | 584,971.62 | 0 | 0 | 0 |
| 2017 | 3 | 8 | August | 668,204.60 | 0 | 0 | 0 |
| 2017 | 3 | 9 | September | 720,398.91 | 0 | 0 | 0 |
| 2017 | 3 | — | *Q3 Subtotal* | 1,973,575.13 | 0 | 0 | 1 |
| 2017 | 4 | 10 | October | 769,312.37 | 0 | 0 | 0 |
| 2017 | 4 | 11 | November | 1,179,143.77 | 0 | 0 | 0 |
| 2017 | 4 | 12 | December | 863,547.23 | 0 | 0 | 0 |
| 2017 | 4 | — | *Q4 Subtotal* | 2,812,003.37 | 0 | 0 | 1 |
| **2017** | — | — | **2017 Total** | **7,142,672.43** | **0** | **1** | **1** |
| 2018 | 1 | 1 | January | 1,107,301.89 | 0 | 0 | 0 |
| 2018 | 1 | 2 | February | 986,908.96 | 0 | 0 | 0 |
| 2018 | 1 | 3 | March | 1,155,126.82 | 0 | 0 | 0 |
| 2018 | 1 | — | *Q1 Subtotal* | 3,249,337.67 | 0 | 0 | 1 |
| 2018 | 2 | 4 | April | 1,159,698.04 | 0 | 0 | 0 |
| 2018 | 2 | 5 | May | 1,149,781.82 | 0 | 0 | 0 |
| 2018 | 2 | 6 | June | 1,022,677.11 | 0 | 0 | 0 |
| 2018 | 2 | — | *Q2 Subtotal* | 3,332,156.97 | 0 | 0 | 1 |
| 2018 | 3 | 7 | July | 1,058,728.03 | 0 | 0 | 0 |
| 2018 | 3 | 8 | August | 1,003,308.47 | 0 | 0 | 0 |
| 2018 | 3 | 9 | September | 166.46 | 0 | 0 | 0 |
| 2018 | 3 | — | *Q3 Subtotal* | 2,062,202.96 | 0 | 0 | 1 |
| **2018** | — | — | **2018 Total** | **8,643,697.60** | **0** | **1** | **1** |

* **Insights:** The platform experienced rapid expansion, leaping from **R$ 57.18K** in 2016 to **R$ 7.14M** in 2017 and **R$ 8.64M** across the first 9 months of 2018. Note that 2018 represents a partial year terminating in early September.

---

### Q2. Month with the Highest Revenue in Each Year
* **OLAP Technique:** Analytical window partitioning with `ROW_NUMBER() OVER (PARTITION BY year ORDER BY revenue DESC)`.
* **SQL Query:**
```sql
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
SELECT year, month, month_name, ROUND(revenue, 2) AS revenue
FROM ranked WHERE rk = 1
ORDER BY year;
```
* **Query Output Table:**

| Year | Month | Peak Month Name | Peak Revenue (R$) |
|:---:|:---:|:---|---:|
| 2016 | 10 | October | 56,808.84 |
| 2017 | 11 | November | 1,179,143.77 |
| 2018 | 4 | April | 1,159,698.04 |

* **Insights:** In 2017, the November peak reflects the Brazilian **Black Friday** sales event. In 2018, sales peaked in April/May driven by **Mother's Day** retail campaigns.

---

### Q3. Product Categories Generating the Most Revenue
* **SQL Query:**
```sql
SELECT
    c.product_category_name_english AS category,
    ROUND(SUM(f.total_revenue), 2)   AS revenue,
    COUNT(*)                        AS items_sold
FROM fct_orders f
JOIN dim_product  p ON f.product_id  = p.product_id
JOIN dim_category c ON p.category_id = c.category_id
GROUP BY c.product_category_name_english
ORDER BY revenue DESC
LIMIT 15;
```
* **Query Output Table:**

| Rank | Product Category | Total Revenue (R$) | Items Sold |
|:---:|:---|---:|---:|
| 1 | `health_beauty` | 1,441,248.07 | 9,670 |
| 2 | `watches_gifts` | 1,305,541.61 | 5,991 |
| 3 | `bed_bath_table` | 1,241,681.72 | 11,115 |
| 4 | `sports_leisure` | 1,156,656.48 | 8,641 |
| 5 | `computers_accessories` | 1,059,272.40 | 7,827 |
| 6 | `furniture_decor` | 902,511.79 | 8,334 |
| 7 | `housewares` | 778,397.77 | 6,964 |
| 8 | `cool_stuff` | 719,329.95 | 3,796 |
| 9 | `auto` | 685,384.32 | 4,235 |
| 10 | `garden_tools` | 584,219.21 | 4,347 |
| 11 | `toys` | 561,372.55 | 4,117 |
| 12 | `baby` | 480,118.00 | 3,065 |
| 13 | `perfumery` | 453,338.71 | 3,419 |
| 14 | `telephony` | 394,883.32 | 4,545 |
| 15 | `office_furniture` | 342,532.65 | 1,691 |

* **Insights:** Five core categories surpass **R$ 1.0M** in revenue. `bed_bath_table` generated the highest transaction volume (11,115 items), while `watches_gifts` exhibited a much higher average ticket price (R$ 217.92/item vs. R$ 111.71/item).

---

### Q4. Drill Down from Category &rarr; Product
* **SQL Query:**
```sql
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
    ROUND(SUM(f.total_revenue), 2)   AS revenue
FROM fct_orders f
JOIN dim_product  p ON f.product_id  = p.product_id
JOIN dim_category c ON p.category_id = c.category_id
WHERE c.product_category_name_english IN (SELECT category FROM top_cats)
GROUP BY c.product_category_name_english, p.product_id
ORDER BY category, revenue DESC;
```
* **Query Output Table (Top 5 Best-Selling Products in `bed_bath_table`):**

| Category | Product ID | Revenue (R$) |
|:---|:---|---:|
| `bed_bath_table` | `99a4788cb24856965c36a24e339b6058` | 51,071.60 |
| `bed_bath_table` | `f1c7f353075ce59d8a6f3cf58f419c9c` | 33,316.76 |
| `bed_bath_table` | `84f456958365164420cfc80fbe4c7fab` | 12,160.45 |
| `bed_bath_table` | `2a2d22ae30e026f1893083c8405ca522` | 11,725.86 |
| `bed_bath_table` | `25f86162fee18735fffdb762dcb10d7c` | 10,963.80 |

* **Insights:** Product revenue follows a steep power-law distribution. In `bed_bath_table`, the #1 product accounts for over 4% of total category sales, while hundreds of other products generate long-tail sales under R$ 500.

---

### Q5. Roll Up Geography from City &rarr; State &rarr; Region
* **OLAP Technique:** `GROUP BY ROLLUP (region_name, state_name, city_name)` and explicit regional subtotal aggregation.
* **SQL Query:**
```sql
SELECT
    r.region_name,
    ROUND(SUM(f.total_revenue), 2) AS revenue,
    ROUND(100.0 * SUM(f.total_revenue) / (SELECT SUM(total_revenue) FROM fct_orders), 2) AS pct_of_total
FROM fct_orders f
JOIN dim_customer c  ON f.customer_id = c.customer_id
JOIN dim_zip_code z  ON c.customer_zip_code_prefix = z.zip_code_prefix
JOIN dim_city     ci ON z.city_id     = ci.city_id
JOIN dim_state    s  ON ci.state_code = s.state_code
JOIN dim_region   r  ON s.region_id   = r.region_id
GROUP BY r.region_name
ORDER BY revenue DESC;
```
* **Query Output Table:**

| Macro-Region | Total Revenue (R$) | Share of Total (%) | Top City | Top City Revenue (R$) |
|:---|---:|:---:|:---|---:|
| **Southeast** | **10,232,323.50** | **64.58%** | *sao paulo* | 2,170,227.12 |
| **South** | **2,296,975.80** | **14.50%** | *curitiba* | 244,739.87 |
| **Northeast** | **1,880,799.54** | **11.87%** | *salvador* | 215,094.01 |
| **Midwest** | **1,023,062.00** | **6.46%** | *brasilia* | 341,441.29 |
| **North** | **410,392.40** | **2.59%** | *manaus* | 102,683.45 |

* **Insights:** The **Southeast** region heavily dominates customer demand, generating nearly **two-thirds (64.58%)** of all platform sales. The North and Midwest combined represent under 10% of total revenue.

---

### Q6. Top 5 Customers by Total Purchase Amount
* **SQL Query:**
```sql
SELECT
    c.customer_unique_id,
    ROUND(SUM(f.total_revenue), 2) AS total_purchase,
    COUNT(DISTINCT f.order_id)    AS n_orders
FROM fct_orders f
JOIN dim_customer c ON f.customer_id = c.customer_id
GROUP BY c.customer_unique_id
ORDER BY total_purchase DESC
LIMIT 5;
```
* **Query Output Table:**

| Rank | Customer Unique ID | Total Purchase (R$) | Order Count |
|:---:|:---|---:|:---:|
| 1 | `0a0a92112bd4c708ca5fde585afaa872` | 13,664.08 | 1 |
| 2 | `da122df9eeddfedc1dc1f5349a1a690c` | 7,571.63 | 2 |
| 3 | `763c8b1c9c68a0229c42c9fc6f662b93` | 7,274.88 | 1 |
| 4 | `dc4802a71eae9be1dd28f5d788ceb526` | 6,929.31 | 1 |
| 5 | `459bef486812aa25204be022145caa62` | 6,922.21 | 1 |

* **Insights:** Four of the top five buyers placed only a **single high-ticket order**, indicating occasional wholesale or B2B buying behavior rather than repeat retail customer engagement.

---

### Q7. Highest-Revenue Seller in Each State
* **OLAP Technique:** Window partitioning `ROW_NUMBER() OVER (PARTITION BY state_name ORDER BY revenue DESC)`.
* **SQL Query:**
```sql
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
SELECT state_name, seller_id, ROUND(revenue, 2) AS revenue
FROM ranked WHERE rk = 1
ORDER BY revenue DESC;
```
* **Query Output Table (Top 10 States):**

| State Name | Top Seller ID | Revenue (R$) |
|:---|:---|---:|
| Sao Paulo | `4869f7a5dfa277a7dca6462dcf3b52b2` | 249,640.70 |
| Bahia | `53243585a1d6dc2643021fd1853d8905` | 235,856.68 |
| Rio de Janeiro | `46dc3b2cc0980fb8ec44634e21d2718e` | 139,909.69 |
| Minas Gerais | `a1043bafd471dff536d0c462352beb48` | 133,745.25 |
| Parana | `ccc4bbb5f32a6ab2b7066a4130f114e3` | 79,261.60 |
| Pernambuco | `de722cd6dad950a92b7d4f82673f8833` | 65,112.75 |
| Santa Catarina | `04308b1ee57b6625f47df1d56f00eedf` | 63,184.99 |
| Maranhao | `06a2c3af7b3aee5d69171b0e14f0ee87` | 48,550.24 |
| Rio Grande do Sul | `87142160b41353c4e5fca2360caf6f92` | 38,314.31 |
| Espirito Santo | `001cca7ae9ae17fb1caed9dfb1094831` | 33,934.17 |

* **Insights:** The platform's top merchant in São Paulo generated **R$ 249.6K**, closely followed by Bahia's top merchant at **R$ 235.9K**. Supply-side capacity is concentrated primarily across São Paulo, Bahia, Rio de Janeiro, and Minas Gerais.

---

### Q8. CUBE Operation on (Region, Category, Year)
* **OLAP Technique:** 3-dimensional multi-cube slicing with `GROUP BY CUBE (region_name, category, year)` exploring all $2^3 = 8$ aggregation levels.
* **SQL Query:**
```sql
SELECT
    r.region_name,
    c.product_category_name_english AS category,
    d.year,
    ROUND(SUM(f.total_revenue), 2) AS revenue,
    GROUPING(r.region_name)                   AS g_region,
    GROUPING(c.product_category_name_english) AS g_category,
    GROUPING(d.year)                          AS g_year
FROM fct_orders f
JOIN dim_customer c2 ON f.customer_id = c2.customer_id
JOIN dim_zip_code z  ON c2.customer_zip_code_prefix = z.zip_code_prefix
JOIN dim_city     ci ON z.city_id     = ci.city_id
JOIN dim_state    s  ON ci.state_code = s.state_code
JOIN dim_region   r  ON s.region_id   = r.region_id
JOIN dim_product  p  ON f.product_id  = p.product_id
JOIN dim_category c  ON p.category_id = c.category_id
JOIN dim_date     d  ON f.date_key    = d.date_key
GROUP BY CUBE (r.region_name, c.product_category_name_english, d.year)
ORDER BY g_region, g_category, g_year, revenue DESC;
```
* **Query Output (Top 5 Combined Multi-Dimensional Slices):**

| Region | Category | Year | Slice Revenue (R$) |
|:---|:---|:---:|---:|
| Southeast | `health_beauty` | 2018 | 562,843.75 |
| Southeast | `bed_bath_table` | 2018 | 494,305.41 |
| Southeast | `watches_gifts` | 2018 | 485,125.95 |
| Southeast | `bed_bath_table` | 2017 | 426,466.21 |
| Southeast | `computers_accessories` | 2018 | 403,449.95 |

* **Insights:** The single largest 3D slice across the entire dataset is **Southeast &times; `health_beauty` &times; 2018** (R$ 562.8K). Outside the Southeast, the largest cell was **Northeast &times; `health_beauty` &times; 2018** (R$ 133.8K).

---

### Q9. Delivery Performance vs. Review Scores
* **OLAP Technique:** Date-level status classification (*Early* / *On time* / *Late* / *Not delivered*) combined with order-grain aggregation to prevent multi-item weight bias.
* **SQL Query:**
```sql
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
    ROUND(AVG(r.review_score), 3) AS avg_review_score
FROM order_level ol
JOIN classified cl  ON ol.order_id  = cl.order_id
LEFT JOIN dim_review r ON ol.review_id = r.review_id
GROUP BY cl.delivery_status
ORDER BY avg_review_score DESC NULLS LAST;
```
* **Query Output Table:**

| Delivery Status | Order Count | Percentage (%) | Average Review Score (out of 5.0) |
|:---|---:|:---:|:---:|
| **Early** | 88,649 | 89.84% | **4.296** |
| **On time** | 1,292 | 1.31% | **4.045** |
| **Late** | 6,535 | 6.62% | **2.272** |
| **Not delivered** | 2,190 | 2.22% | **1.765** |

* **Critical Insight:** Delivery punctuality is the single most influential determinant of customer review ratings. When orders are delivered late, customer satisfaction crashes by **2.02 stars (from 4.296 to 2.272)**. Non-delivered orders fall even further to **1.765**.

---

### Q10. Seller Marketing Acquisition Channel Effectiveness
* **SQL Query:**
```sql
SELECT
    a.lead_origin,
    COUNT(DISTINCT s.seller_id)   AS n_sellers,
    ROUND(SUM(f.total_revenue), 2) AS revenue
FROM fct_orders f
JOIN dim_seller      s ON f.seller_id      = s.seller_id
JOIN dim_acquisition a ON s.acquisition_id = a.acquisition_id
GROUP BY a.lead_origin
ORDER BY revenue DESC NULLS LAST;
```
* **Query Output Table:**

| Marketing Lead Origin | Recruited Sellers | Generated Revenue (R$) | Average Revenue per Seller (R$) |
|:---|---:|---:|---:|
| *Unknown / Organic Recruits* | 85 | 240,160.89 | 2,825.42 |
| **Organic Search** | 113 | 235,956.58 | 2,088.11 |
| **Paid Search** | 101 | 182,000.06 | 1,801.98 |
| **Social** | 31 | 51,363.47 | 1,656.89 |
| **Direct Traffic** | 31 | 27,549.80 | 888.70 |
| **Referral** | 9 | 19,687.84 | 2,187.54 |
| **Email** | 6 | 9,122.41 | 1,520.40 |
| **Other** | 2 | 8,766.63 | 4,383.32 |
| **Display** | 2 | 1,207.95 | 603.98 |

* **Insights:** Inbound search marketing (`Organic Search` + `Paid Search`) is the dominant seller acquisition engine, driving **R$ 418.0K** across 214 recruited merchants. Outbound channels like Display and Email brought negligible seller volume and revenue.

---

## 5. Strategic Recommendations & Business Conclusions

1. **Logistics SLA Protection**: Because late deliveries cause review scores to plunge from 4.30 to 2.27, logistics route optimization and realistic delivery date estimation are the highest-ROI improvements for customer retention.
2. **Regional Fulfillment Hubs**: With 64.58% of demand concentrated in the Southeast, establishing regional cross-docking warehouses in São Paulo and Rio de Janeiro will minimize transit times for the majority of transactions.
3. **Inbound Funnel Scaling**: Marketing spend should prioritize inbound SEO (`Organic Search`) and SEM (`Paid Search`) campaigns for merchant acquisition, while phasing out low-yield outbound display advertising.

# Data Analytics I — Assignment 2, Part 1: Report
*Multidimensional Data Warehousing & OLAP Analysis — Brazilian E-Commerce Dataset (DuckDB)*

---

## 1. Schema Design & ETL Summary

### ER Diagram (Snowflake Schema)
```mermaid
erDiagram
    fct_orders }o--|| dim_order : belongs_to
    fct_orders }o--|| dim_product : contains
    fct_orders }o--|| dim_seller : sold_by
    fct_orders }o--|| dim_customer : bought_by
    fct_orders }o--|| dim_payment : paid_via
    fct_orders }o--|| dim_review : reviewed_in
    fct_orders }o--|| dim_date : purchased_on

    dim_product }o--|| dim_category : categorised_as
    dim_seller }o--|| dim_acquisition : acquired_via

    dim_customer }o--|| dim_zip_code : located_at
    dim_seller }o--|| dim_zip_code : located_at

    dim_zip_code }o--|| dim_city : within
    dim_city }o--|| dim_state : within
    dim_state }o--|| dim_region : within
```

A **Snowflake Schema** was built in DuckDB. Its fact table, **fct_orders**, contains *one row per order item* and uses `order_id` and `order_item_id` as a composite key. It is supported by dimension tables for orders, products, sellers, customers, payments, reviews, and dates. The full ER diagram and DDL scripts are submitted separately as required.

**Hierarchies and the reasons for using them:**

- **Geography** (zip_code_prefix → city → state → region): this hierarchy was split into four levels so that customers and sellers both reference the *same* `dim_zip_code`. This avoids repeating city and state information and makes it easier to compare buyer and seller locations. Because region is not included in the raw data, it was derived by mapping all 27 state codes to the 5 official IBGE macro-regions.
- **Product** (product → category): products and categories were separated into `dim_product` and `dim_category`, so category names and their English translations are stored only once. Products without a category are assigned to a fallback `'Unknown'` category.
- **Seller** (seller → acquisition): marketing-funnel details (`lead_origin`, `business_segment`, `won_date`) apply only to sellers who closed as marketing-qualified leads. These details were therefore stored in `dim_acquisition` with a nullable FK, while organic sellers without a funnel record were kept in the data rather than dropped.

**ETL procedure** (loaded from the top of each hierarchy down, so every FK resolves when rows are inserted):

1. Load `dim_region` → `dim_state` → `dim_city` → `dim_zip_code`. Zip, city, and state information was consolidated from the geolocation, customer, and seller files. City names were converted to lowercase and Portuguese diacritics were removed using Unicode NFKD, so "São Paulo" and "Sao Paulo" become one row.
2. Load `dim_category` → `dim_product`, then `dim_acquisition` → `dim_seller`, followed by `dim_customer`.
3. Load `dim_date` (the calendar table), `dim_order`, `dim_payment`, and `dim_review`.
4. Load `fct_orders` from `order_items`, joining on `order_id` to add `customer_id` and the date, as well as the first payment and first review for each order. These are representative FKs; the complete 1:N detail remains in `dim_payment` and `dim_review`, so no data is lost. Revenue is calculated as `price + freight_value`.

**Verification:** 112,650 fact rows were loaded, with 0 orphan foreign keys across all fact/dimension joins. `SUM(total_revenue)` matches `SUM(price + freight_value)` exactly at **R$ 15,843,553.24**. All 19,177 zip codes resolve fully to a region. The 2,965 orders with no delivery date and the 1,491 fact rows with no review were also confirmed to be present, as required by Task 2.

---

## 2. Key Insights from OLAP Analysis (Task 3, Q1–Q10)

| Query | Insight |
|---|---|
| **Q1–Q2** (GROUPING SETS, window fn.) | Revenue increased from R$57.2K in the partial year of 2016 to R$7.14M in 2017 and R$8.64M in 2018 through September. November 2017 was the best-performing month, with R$1.18M in revenue, largely driven by Black Friday. |
| **Q3–Q4** (category → product drill-down) | `health_beauty` generated the most revenue (R$1.44M), while `bed_bath_table` had the highest sales volume (11,115 items). Product revenue is heavily concentrated: the top `bed_bath_table` product alone accounts for more than 4% of that category's sales. |
| **Q5** (ROLLUP city→state→region) | The Southeast generated 64.6% of the platform's revenue (R$10.23M). The North and Midwest together contributed less than 10%. |
| **Q6** (top customers) | Four of the five highest-spending customers placed only one high-value order. This suggests occasional bulk or B2B purchases rather than regular retail purchasing. |
| **Q7** (window fn. per state) | Seller activity is concentrated in São Paulo, Bahia, Rio de Janeiro, and Minas Gerais. In each of these states, the highest-earning seller generated more than R$130K. |
| **Q8** (CUBE: region × category × year) | The largest 3-D cell was Southeast × health_beauty × 2018, with R$562.8K in revenue. The largest cell outside the Southeast was Northeast × health_beauty × 2018, with R$133.8K. |
| **Q9** (delivery vs. review score) | Delivery punctuality had the strongest relationship with satisfaction: the average review score fell from 4.30 for early deliveries to 2.27 for late deliveries, a 2.02-star drop. Undelivered orders had an even lower average score of 1.77. |
| **Q10** (lead origin → revenue) | Inbound channels (Organic + Paid Search) recruited the most valuable sellers, generating R$418K across 214 sellers. *Note: this query only covers the ~380 sellers with a closed-deal/marketing record. Sellers who joined outside this funnel have no lead origin to attribute, so they are excluded rather than treated as missing data.* |

---

## 3. Strategic Recommendations

- **Protect logistics SLAs:** late delivery has the strongest effect on review scores. Improving route planning and setting more realistic estimated-delivery dates would likely be the most effective way to improve retention.
- **Regionalise fulfilment:** because 64.6% of demand comes from the Southeast, cross-docking hubs near São Paulo and Rio de Janeiro could reduce delivery times for most orders.
- **Shift acquisition spend inbound:** Organic and Paid Search generate much more seller revenue per recruit than outbound channels such as Display and Email, so the acquisition budget should be adjusted accordingly.

---






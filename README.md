# Data Quality Audit and Sales Analysis: Online Retail II (MySQL & Power BI)

A data-quality audit and sales analysis of a raw, 1+ million-row e-commerce transaction dataset: import, audit, non-destructive cleaning with quality flags, query optimization with indexes, SQL reporting views, and an interactive two-page Power BI dashboard.

**Tools:** MySQL 8.x (CTEs, window functions, `REGEXP`, `STR_TO_DATE`, `EXPLAIN`, composite indexes, views), MySQL Workbench, Power BI Desktop (star schema, DAX).

**Data source:** Chen, D. (2012). *Online Retail II* \[Dataset]. UCI Machine Learning Repository. https://doi.org/10.24432/C5CG6D. Licensed under CC BY 4.0. Data was cleaned and processed by the author of this project.

---

## Business questions this project answers

The figures come from the audit and reports in `sql/`. The suggested actions are my recommendations based on this dataset, not proven causes.

| Business question | What the data shows | Suggested business action |
|---|---|---|
| **Can we trust the raw numbers?** | 22,202 rows overlap between the two yearly exports (GBP 376,266.82, ~2% of net revenue) and 12,133 rows are repeated inside single sheets (GBP 55,450.05). Without auditing, revenue would be overstated. | Enforce non-overlapping date cut-offs in the data exports and add duplicate checks before reporting. |
| **How much did the company sell and how much was returned?** | Gross revenue: **GBP 19,643,861.62**, returns: **GBP -716,462.57** (3.65%), net revenue: **GBP 18,927,399.05** (1 Dec 2009 – 9 Dec 2011). A seasonal peak is visible (e.g. Nov 2010: GBP 1.43M gross); Dec 2011 is a partial month (cut-off on 9 Dec). | Use full-month series for seasonal forecasting and exclude partial months from year-over-year comparisons. |
| **Which customers and products drive revenue?** | Top customer: ID `18102` (**GBP 578,408.64** net). Top product: `22423` (*REGENCY CAKESTAND 3 TIER*, **GBP 314,045.02** net). | Review terms and service for key accounts (like `18102`) to protect them, and standardize SKU naming in the source system. |
| **How much revenue comes from purchases without a customer ID (`guest = 1`)?** | 22.77% of all rows lack a `customer_id`. Clean guest line items (227,089 rows) generate **GBP 2,568,806.36** net (**13.57%** of revenue), with a lower average line value (GBP 11.31 vs GBP 20.60). | Investigate why IDs are missing (e.g. guest checkout) and encourage customer tagging where possible, while balancing data tracking against checkout friction. |
| **Which markets have the highest return rates?** *(sales ≥ GBP 10k)* | Main market **UK: 3.76%** (GBP 632.1k on GBP 16.80M). Highest: **Spain (13.25%)**, **Japan (7.62%)**, **UAE (6.28%)**. Lowest: **Netherlands (0.67%)**, **Singapore (0.00%)**. Spain has only GBP 97.8k in sales, so a few large invoices may drive the rate. | Review individual credit notes in high-return markets (starting with Spain) to check whether a few large invoices explain the rate before drawing broader conclusions. |
| **Can returns be traced back to an earlier sale?** | **88.52%** of clean cancellations (15,859 of 17,915) match an earlier sale; **11.48%** (2,056) have no match. The match is approximate (rule-based), not a direct invoice link. | Add an `original_invoice_id` field to credit notes in the source system so returns can be matched to the original sale automatically. |
| **Are non-product entries mixed with physical goods?** | **5,913 rows** (postage, fees, discounts, manual entries, vouchers; net **GBP -96,374.46**) sit in `stock_code` alongside regular products. | Add a dedicated transaction-type field in the source system so non-product entries can be filtered without relying on code-pattern rules. |

## 1. Scale and approach: non-destructive cleaning

The dataset contains **1,067,371 rows** (two sheets, `2009-2010` and `2010-2011`) covering **1 Dec 2009 – 9 Dec 2011**. Prices are in GBP, according to the dataset documentation.

I did not delete any record. The raw table `retail_raw` stays untouched, and the cleaned table `retail_clean` keeps 100% of the rows and adds **8 flags** (`TINYINT`, `0` = no issue, `1` = issue found). This keeps a full audit trail and lets each analysis decide which flags to apply.

**Baseline filter** for clean product sales:

```sql
WHERE dupli = 0 AND overlap = 0 AND badprice = 0 AND badqty = 0 AND nonprod = 0
```

* **1,021,255 rows (95.68%)** pass the baseline filter.
* **46,116 rows (4.32%)** are excluded by it.

|Flag|Rows|% of data|What it marks|Treatment in analysis|
|-|-:|-:|-|-|
|`guest`|243,007|22.77%|No `customer_id`|Included in revenue; excluded from the customer ranking|
|`overlap`|22,202|2.08%|Identical rows repeated across the two sheets (export windows overlap on 1–9 Dec 2010)|Excluded (GBP 376,266.82 exposure)|
|`cancel`|19,494|1.83%|Cancellation invoices (prefix `C`)|Included in net revenue; analysed separately as returns|
|`dupli`|12,133|1.14%|Identical rows repeated within the same sheet|Excluded (GBP 55,450.05 exposure)|
|`badprice`|6,225|0.58%|Price ≤ 0|Excluded|
|`nonprod`|5,913|0.55%|Non-product codes (postage, fees, discounts, manual entries, samples, tests, vouchers)|Excluded (net GBP -96,374.46)|
|`badqty`|3,457|0.32%|Quantity ≤ 0 on regular (non-`C`) invoices|Excluded|
|`matched`|15,859|n/a|Clean cancellation with an earlier matching sale|Used to measure how many returns can be traced|

Flags can overlap, so the rows add up to more than 46,116. Full definitions and the reasoning behind every decision are in [`docs/Cleaning.md`](docs/Cleaning.md).

---

## 2. Key findings from the audit

The UCI documentation describes a simplified format (6-digit invoice numbers, 5-digit product codes). The audit of the raw table showed several differences:

* **Overlap between sheets:** the two exports overlap on **1–9 Dec 2010**, which produced **22,202** repeated rows, in addition to **12,133** duplicates inside single sheets (`dupli`). Both types are flagged separately.
* **Product codes that are not 5 digits:** **134,986 rows**. Most are 6- or 7-character product variants (e.g. `85123A`). The rest are operational codes (`POST`, `DOT`, `BANK CHARGES`, `AMAZONFEE`, `M`, `D`, `B`, and others). After excluding regular products with letter prefixes (`DCGS...`, `PADS`, `SP1002`), **5,913** rows are flagged as non-product (`nonprod`).
* **Non-standard invoices:** besides 19,494 cancellations (prefix `C`), there are **6 invoices with prefix `A`** ("Adjust bad debt", `stock_code = 'B'`). One cancellation has a positive quantity (`C496350`, a manual entry with code `M`); it is flagged `nonprod`.
* **Missing customer ID:** **243,007 rows (22.77%)**. They were stored as empty strings, not `NULL`, so I converted them with `NULLIF`. Only 750 of them are cancellations.
* **Whitespace and empty descriptions:** **213,035** descriptions had leading or trailing spaces (fixed with `TRIM`). All **4,382** empty descriptions also have `price = 0`, so they are caught by `badprice` and none reaches the analysis.

---

## 3. Matching cancellations and index optimization (`04_reconciliation.sql`)

To see how many returns trace back to an earlier sale, I built an approximate match with EXISTS for the **17,915** clean product cancellations (flag `matched`). The rule: same customer, same product, earlier date, and a sold quantity at least equal to the cancelled quantity.

* **Result:** **15,859** cancellations matched (**88.52%** of all clean cancellations, **90.17%** of those with a customer ID). **2,056** (**11.48%**) have no match: 1,728 with a customer ID and 328 without one.
* **Effect of indexes (`EXPLAIN`):** adding `PRIMARY KEY (id)` and a composite index `idx_cust_stock_date (customer_id, stock_code, invoice_date)` changed the plan from a full table scan (`type = ALL`, ~1M rows, about 2 s) to an index lookup (`type = ref`, `rows = 2`, **0.687 s**). That is roughly 3x faster with an identical result (15,859).

---

## 4. Business results

All revenue reports reconcile with each other (for example, the monthly totals equal the guest/registered split).

* **Total sales (1 Dec 2009 – 9 Dec 2011):**

  * Gross revenue: **GBP 19,643,861.62**
  * Returns: **GBP -716,462.57** (about 3.65% of gross revenue)
  * Net revenue: **GBP 18,927,399.05**
  * *Seasonality:* a clear peak is visible, e.g. November 2010 reached GBP 1.43M gross. **December 2011 is a partial month** (data ends on 9 Dec 2011), so the drop in the last month comes from the cut-off, not from lower sales.
* **Share of purchases without a customer ID (`guest = 1`):** **227,089** clean line items (about 22.24% of volume) generate **GBP 2,568,806.36** net, which is **13.57%** of revenue. These rows are kept in revenue, product and country reports and excluded only from the Top 10 customers ranking. Their average line value is lower (about GBP 11.31 vs GBP 20.60 for registered customers).
* **Top customers and products:** the top customer is ID `18102` (**GBP 578,408.64** net). The top product is `22423` (*REGENCY CAKESTAND 3 TIER*, **GBP 314,045.02** net). Products are grouped by `stock_code` only, with `MAX(description)` as the label, so that a product with changing descriptions is not split into several rows (e.g. SKU `85099B` gained GBP 34.5k and moved to 3rd place).
* **Return rate by country (markets with gross sales of at least GBP 10,000):**

  * Main market (**United Kingdom**): **3.76%** (GBP 632.1k returns on GBP 16.80M sales).
  * Highest: **Spain (13.25%)**, **Japan (7.62%)**, **United Arab Emirates (6.28%)**.
  * *Caution:* Spain has only GBP 97.8k in sales, so a few large returns can drive this result. It should not be read as a stable market trend without checking individual invoices.
  * Lowest: **Netherlands (0.67%** on GBP 549.8k sales) and **Singapore (0.00%** on GBP 13.2k).

---

## 5. Assumptions and limitations

- **Currency:** prices are treated as GBP, following the UCI documentation.
- **Within-sheet duplicates (`dupli`):** I assumed that identical rows inside one sheet are system duplicates, although some may be genuine repeated order lines. The exposure is small (GBP 55,450.05, about 0.29% of net revenue).
- **Cancellation matching (`matched`) is approximate, not exact:**
  - 11.48% of clean cancellations have no match (e.g. purchases before 1 Dec 2009, returns covering several earlier invoices, no customer ID).
  - Each return is checked independently with `EXISTS`: the query does not track remaining quantities from earlier sales (so the same sale can match more than one return), and it does not check if the unit price matches the original sale.
- **Returns by month:** returns are booked in the month of the cancellation, not the month of the original sale.

---

## 6. Repository structure

* `sql/01_create_and_load.sql` creates the raw table `retail_raw` and loads the CSV files.
* `sql/02_audit.sql` runs the data-quality audit: dates, duplicates, whitespace, code formats, missing values, exceptions.
* `sql/03_cleaning.sql` creates `retail_clean` (type conversion, `TRIM`, `NULLIF`, 7 flags, sanity checks).
* `sql/04_reconciliation.sql` adds the primary key and composite index, measures `EXPLAIN`, and matches cancellations (flag `matched`).
* `sql/05_monthly_revenue.sql` returns gross revenue, returns and net revenue by month (`ROLLUP`, `CASE WHEN`).
* `sql/06_top_customers_products.sql` returns the Top 10 customers (`guest = 0`) and Top 10 products (`GROUP BY stock_code`).
* `sql/07_guest_revenue_share.sql` calculates the revenue share of purchases without a customer ID (CTE + `SUM() OVER ()`).
* `sql/08_country_return_rate.sql` calculates the return rate per country (CTE + `HAVING` + `LEFT JOIN` + `COALESCE`).
* `sql/09_powerbi_views.sql` — reporting layer (`VIEW` definitions) prepared for Power BI: fact table with `in_base` filter flag, deduplicated product dimension, and audit flag summary.
* `docs/Cleaning.md` contains the cleaning rules and flag definitions.
* `docs/Dziennik.md` is the project log with check results and measurements (written in Polish).
* `powerbi/retail_audit_dashboard.pbix` — two-page interactive Power BI report (sales overview and data quality audit).

---

## 7. How to reproduce

The data file is not included in this repository (it is too large). To run the project:

1. Download *Online Retail II* from the [UCI repository](https://archive.ics.uci.edu/dataset/502/online+retail+ii).
2. Export both sheets to CSV (comma separator, `\r\n` line endings, dates as `dd/mm/yyyy`) and name them `retail_2009_2010.csv` and `retail_2010_2011.csv`.
3. Use MySQL 8 with `local_infile` enabled: run `SET GLOBAL local_infile = 1;` on the server and add `OPT_LOCAL_INFILE=1` in the Workbench connection settings (Advanced, "Others" field).
4. Create the database before running the scripts:

```sql
   CREATE DATABASE IF NOT EXISTS retail_audit;
   USE retail_audit;
   ```

5. In `sql/01_create_and_load.sql`, replace the local file paths with your own.
6. Run the scripts in order, from `01` to `09`.

The scripts are not designed to be re-run on top of existing tables. To start over, drop `retail_raw` and `retail_clean` first.

---

## 8. How I used AI in this project

I used AI assistants as a tutor and reviewer to work faster, not to replace my own judgment. The dataset is public, so no confidential data was shared. AI helped me set up the project structure, write and refine SQL queries, understand concepts I was learning (EXISTS, EXPLAIN, composite indexes), and edit and translate the documentation into English.

* **Where AI helped and where it was wrong:** AI caught that `GROUP BY stock_code, description` splits revenue for products with changing names (I fixed this using `GROUP BY stock_code` and `MAX(description)`). On the other hand, one AI review stated that about 20% of cancellations had no match. I checked in MySQL and the real number is 11.48%.
* **What I checked myself:** Every figure in this README is based on query results I ran locally in MySQL, and the results are logged in `docs/Dziennik.md`. For example, I confirmed that all 4,382 empty descriptions have `price = 0`, found the single cancellation with a positive quantity (`C496350`), and confirmed that `SP1002` is the only `SP%` product code.
* **What I decided:** I decided which rows count as revenue (purchases without a customer ID stay in revenue but are excluded from the customer ranking) and which assumptions to accept (identical rows inside one sheet are duplicates). I focused on issues with real financial impact, such as GBP 376.3k of revenue that would be counted twice where the two sheets overlap. Ideas I left out of scope are listed in Section 5 (Assumptions and limitations).

---

## 9. Power BI Dashboard

The interactive report (`powerbi/retail_audit_dashboard.pbix`) brings the SQL audit and sales analysis into two pages:

* **Page 1 — Sales & Returns Overview:** Headline KPIs, monthly net revenue and return rate trend (with partial Dec 2011 noted), Top 10 products and customers, return rate by country (`≥ GBP 10k`), and year/country slicers with a reset button.
* **Page 2 — Data Quality & Audit:** Reconciliation from raw net revenue (`GBP 19.29M`) to cleaned net revenue (`GBP 18.93M`), audit flag summary table and impact charts (`Included` vs. `Excluded`), and methodology notes.

![Sales & Returns Overview](images/page1_sales_overview.png)

![Data Quality & Audit](images/page2_data_quality.png)

### Power BI data model (`09_powerbi_views.sql`)

Instead of connecting Power BI directly to the raw table, the report reads from three SQL views structured as a simple star schema:

* **`v_fact_sales`** — transaction-level fact view with `DATE(invoice_date)`, pre-calculated `line_amount`, individual audit flags, and a single `in_base` flag mirroring the SQL baseline filter. Keeping all rows allows side-by-side comparison of raw vs. cleaned figures.
* **`v_dim_product`** — product dimension built from baseline-filtered rows with unique `stock_code` keys and a single standardized label (`MAX(description)`), supporting a clean `1:*` relationship without pulling warehouse notes from flagged rows or splitting revenue across name variations.
* **`v_flag_summary`** — row-level summary of the 7 audit flags (`Included` vs. `Excluded`) for the data-quality overview.

---

## License and attribution

Dataset: Chen, D. (2012). *Online Retail II*. UCI Machine Learning Repository. https://doi.org/10.24432/C5CG6D. Licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). The data was cleaned and processed by the author of this project.


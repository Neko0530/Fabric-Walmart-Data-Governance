# Walmart Data Governance on Microsoft Fabric

An end-to-end Fabric project: raw Walmart sales files go into a lakehouse, get cleaned with SQL, are checked for data quality and personal data, and end up in a 4-page Power BI governance dashboard.

![Catalog Overview](screenshots/01_catalog_overview.png)

## What it does

- Loads 7 raw CSV files (online orders, retail transactions, in-store sales) into a lakehouse using a bronze, silver and gold layout.
- Cleans the messy retail data in SQL: trims text, fixes spelling and capital letters, removes rows with no id, date or amount, and removes duplicate transactions. 15,200 raw rows become 14,404 clean ones.
- Runs 19 data quality checks covering completeness, validity, uniqueness, consistency, referential integrity and privacy. Bronze problems are logged (4,635 issues in the raw data). The 8 silver and gold checks all pass.
- Reconciles the cleaning: for the retail file it shows how many rows and how much sales value were dropped, relabelled or kept (see below).
- Builds a small data catalog listing each table's owner, layer, row count and the columns that hold personal data. 7 PII columns are found and their 5 tables are labelled Confidential.
- Masks customer names and emails in the silver layer and keeps them out of the reporting tables.
- Adds a row-level security role (`West Region Manager`) so a regional manager only sees West data.

## Dashboard

| Page | Shows |
|---|---|
| Catalog Overview | Tables, columns, rows and PII columns; tables by layer; monthly transactions; raw rows with issues per month |
| Data Quality | Check results with pass rate and the action taken; catalog with owner and sensitivity |
| Reconciliation | Rows and sales value dropped, relabelled and kept when cleaning the retail file |
| Sales Overview | Revenue ($18.7M), transactions (29K), average order ($645), online profit margin (24.6%), revenue by channel, top products, staff |

![Data Quality](screenshots/02_data_quality.png)
![Sales Overview](screenshots/03_sales_overview.png)
![Reconciliation](screenshots/04_reconciliation.png)

## What cleaning did to the retail numbers

All rows removed during cleaning come from the raw retail transactions file. The other two sources keep every row.

| Group | Rows | Sales value | Share of raw sales |
|---|---:|---:|---:|
| Raw rows received | 15,200 | $3,790,372 | 100% |
| Dropped: missing ID, date or amount | 603 | $82,983 | 2.2% |
| Dropped: repeated transaction ID | 193 | $51,502 | 1.4% |
| Kept: some text set to Unknown | 2,127 | $541,895 | 14.3% |
| Kept: all values valid | 12,277 | $3,113,993 | 82.2% |
| Total kept in silver | 14,404 | $3,655,888 | 96.5% |

No values are filled in with guesses. Rows with a bad region, payment method or status are kept and labelled `Unknown`.

**Correction:** an earlier version reported 19,834 raw issues. 15,200 of those came from one empty export column (`unnamed_0`) counted once per row. It is now counted once, which gives 4,635.

## SQL used

The project sticks to intermediate SQL, with a comment on every step:

- CTEs to break each query into small steps
- `CASE WHEN` to clean values and to count failed rows
- `ROW_NUMBER()` to remove duplicates
- `LAG()` for month-on-month growth and `SUM() OVER` for running totals
- `RANK()` / `DENSE_RANK()` for top products and staff
- `UNION ALL` to combine the three sales channels and the 19 checks
- `LEFT JOIN` to find sales that point to missing products

## Files

```
code/        the 9 notebook steps as separate files (Python + Spark SQL)
notebook/    the same steps as one Fabric notebook
powerbi/     semantic model (TMDL, measures and RLS role) and the report theme
screenshots/ the dashboard pages
```

| Step | File | Output tables |
|---|---|---|
| 1 Bronze | `01_bronze_load.py` | 7 `bronze_*` tables |
| 2 Silver | `02`, `03`, `04` | `silver_orders`, `silver_retail_txn`, `silver_store_sales`, `silver_store_customer` |
| 3 Gold | `05_gold_tables.sql` | monthly channel sales, category by region, top products, employee performance |
| 4 Quality | `06_gov_quality_checks.sql` | `gov_dq_checks` |
| 5 Trend | `07_gov_issue_trend.sql` | `gov_quality_by_month` |
| 6 Reconciliation | `08_gov_retail_reconciliation.sql` | `gov_retail_reconciliation` |
| 7 Catalog | `09_gov_data_catalog.py` | `gov_data_catalog`, `gov_column_catalog` |

## How to run it

1. Create a Fabric workspace and a lakehouse.
2. Upload the 7 CSV files to `Files/raw` in the lakehouse.
3. Import `notebook/nb_walmart_governance.ipynb`, attach the lakehouse and run all cells.
4. Create a Direct Lake semantic model on the `gold_*` and `gov_*` tables and add the measures from `powerbi/semantic_model.tmdl`.
5. Build the report and import `powerbi/walmart_governance_theme.json` as the theme.

The raw data files are not in this repo because they contain customer names and emails.

## Tools

Microsoft Fabric (Lakehouse, Spark notebooks, Delta tables), Spark SQL, PySpark, Power BI (Direct Lake, DAX, row-level security).

# STEP 1 - BRONZE
# Load each raw CSV file into its own table, without changing the data.
# The only change is the column names: Delta tables do not allow spaces,
# so "Order Date" becomes "order_date".


def clean_name(name):
    """Make a column name lowercase and replace spaces and dashes with _"""
    name = name.strip().lower()
    name = name.replace(" ", "_").replace("-", "_").replace(":", "")
    return name


# table name  ->  CSV file in the lakehouse
raw_files = {
    "bronze_orders":           "Files/raw/walmart_orders.csv",
    "bronze_retail_txn":       "Files/raw/retail_transactions_raw.csv",
    "bronze_store_sale":       "Files/raw/store_sale.csv",
    "bronze_store_customer":   "Files/raw/store_customer.csv",
    "bronze_store_product":    "Files/raw/store_product.csv",
    "bronze_store_employee":   "Files/raw/store_employee.csv",
    "bronze_store_department": "Files/raw/store_department.csv",
}

for table_name, path in raw_files.items():
    # escape='"' is needed because some product names contain quote marks
    df = spark.read.csv(path, header=True, inferSchema=True, escape='"')

    # rename every column
    new_names = [clean_name(c) for c in df.columns]
    df = df.toDF(*new_names)

    # save as a Delta table (overwrite if it already exists)
    df.write.mode("overwrite").option("overwriteSchema", "true").saveAsTable(table_name)
    print(table_name, "->", df.count(), "rows")

# STEP 6 - GOVERNANCE: a simple data catalog
# For every table we write down:
#   layer, business area (domain), owner, rows, columns,
#   how many columns hold personal data (PII), and a sensitivity label.
# Output tables:
#   gov_data_catalog   -> one row per table
#   gov_column_catalog -> one row per column

from datetime import datetime

# 1. Columns that hold personal data (PII).
#    A table with any PII gets the label "Confidential".
pii_columns = {
    "bronze_orders":             ["customer_name"],
    "bronze_store_customer":     ["name", "email"],
    "bronze_store_employee":     ["name", "email"],
    "silver_store_sales":        ["employee_name"],
    "gold_employee_performance": ["employee_name"],
}

# 2. Who looks after each layer
owners = {
    "Bronze":     "Data Engineering",
    "Silver":     "Data Engineering",
    "Gold":       "Sales Analytics",
    "Governance": "Data Governance",
}


def get_layer(table_name):
    """bronze_orders -> Bronze, gov_dq_checks -> Governance"""
    if table_name.startswith("gov_"):
        return "Governance"
    return table_name.split("_")[0].capitalize()


def get_domain(table_name):
    """Which part of the business the table belongs to"""
    if "orders" in table_name or "category" in table_name:
        return "Online orders"
    if "retail" in table_name:
        return "Retail transactions"
    if "store" in table_name or "employee" in table_name or "product" in table_name:
        return "In-store sales"
    if table_name.startswith("gov_"):
        return "Governance"
    return "All channels"


# 3. Look at every table and collect the details
table_rows = []
column_rows = []
now = datetime.now()

for t in spark.catalog.listTables():
    name = t.name

    # skip tables that are not part of this project, and the catalog itself
    if not name.startswith(("bronze_", "silver_", "gold_", "gov_")):
        continue
    if name in ("gov_data_catalog", "gov_column_catalog"):
        continue

    df = spark.table(name)
    layer = get_layer(name)
    pii = pii_columns.get(name, [])          # empty list if the table has no PII

    if len(pii) > 0:
        sensitivity = "Confidential"
    else:
        sensitivity = "Internal"

    table_rows.append((name, layer, get_domain(name), owners[layer],
                       df.count(), len(df.columns), len(pii), sensitivity, now))

    for col_name, col_type in df.dtypes:
        column_rows.append((name, layer, col_name, col_type, col_name in pii))

# 4. Turn the lists into tables and save them
catalog = spark.createDataFrame(table_rows, ["table_name", "layer", "domain", "owner", "row_count",
                                             "column_count", "pii_column_count", "sensitivity",
                                             "catalogued_at"])
columns = spark.createDataFrame(column_rows, ["table_name", "layer", "column_name", "data_type", "is_pii"])

catalog.write.mode("overwrite").option("overwriteSchema", "true").saveAsTable("gov_data_catalog")
columns.write.mode("overwrite").option("overwriteSchema", "true").saveAsTable("gov_column_catalog")

display(catalog.orderBy("layer", "table_name"))

#!/usr/bin/env python3
"""
generate_seed_data.py
---------------------
Generates sql/02_seed_data.sql with realistic, internally consistent sample data
for the E-Commerce Order Management System.

* Deterministic: the same SEED always produces the same file.
* Standard library only (Python 3.8+).

Usage:
    python scripts/generate_seed_data.py
"""
import random
from datetime import date, timedelta
from pathlib import Path

SEED = 42
TODAY = date(2026, 12, 19)          # reference "today" used to shape order history
N_CUSTOMERS = 80
N_ORDERS = 700
OUT_FILE = Path(__file__).resolve().parent.parent / "sql" / "02_seed_data.sql"

random.seed(SEED)

CATEGORIES = ["Electronics", "Mobiles & Accessories", "Fashion", "Home & Kitchen",
              "Books", "Sports & Fitness", "Beauty & Personal Care", "Toys & Games"]

# (name, category_index (0-based), price in INR)
PRODUCTS = [
    ("Wireless Earbuds Pro", 0, 2999), ("Bluetooth Speaker Mini", 0, 1499),
    ("Smart Watch Series 5", 0, 6999), ("Gaming Laptop 15-inch", 0, 79999),
    ("Ultrabook 14-inch", 0, 64999), ("4K Smart TV 43-inch", 0, 32999),
    ("Mechanical Keyboard", 0, 3499), ("Wireless Mouse", 0, 799),
    ("Smartphone X12 128GB", 1, 18999), ("Smartphone Z9 256GB", 1, 27999),
    ("Fast Charger 65W", 1, 1299), ("Phone Case Armor", 1, 399),
    ("Power Bank 20000mAh", 1, 1799), ("Screen Guard Tempered", 1, 199),
    ("Men's Cotton T-Shirt", 2, 599), ("Women's Kurti Set", 2, 1299),
    ("Denim Jeans Slim Fit", 2, 1799), ("Running Shoes Pro", 2, 3299),
    ("Leather Wallet", 2, 899), ("Winter Jacket", 2, 3999),
    ("Non-Stick Cookware Set", 3, 2499), ("Air Fryer 4L", 3, 5999),
    ("Mixer Grinder 750W", 3, 3299), ("Bedsheet Double King", 3, 999),
    ("Water Bottle Steel 1L", 3, 449), ("LED Desk Lamp", 3, 1199),
    ("Python Programming Guide", 4, 599), ("Data Science Handbook", 4, 899),
    ("SQL Mastery Workbook", 4, 499), ("Fiction Bestseller Pack", 4, 1199),
    ("Yoga Mat Premium", 5, 999), ("Adjustable Dumbbell Set", 5, 7499),
    ("Cricket Bat Willow", 5, 2799), ("Badminton Racket Pair", 5, 1899),
    ("Vitamin C Face Serum", 6, 499), ("Herbal Shampoo 500ml", 6, 349),
    ("Electric Trimmer", 6, 1599), ("Building Blocks 500pc", 7, 1299),
    ("Remote Control Car", 7, 1899), ("Board Game Classic", 7, 799),
]

# Popularity weights: a few "hero" products sell a lot -> Best Seller / Popular / Regular
POP = [random.random() ** 2.2 + 0.05 for _ in PRODUCTS]
for hero in (7, 11, 13, 14, 24, 28, 35, 10):   # cheap / everyday items
    POP[hero] += 4.0
for dead in (19, 39):                            # products that never get ordered
    POP[dead] = 0.0
OUT_OF_STOCK = {3, 13, 22, 32}                   # deterministic out-of-stock products

FIRST = ["Aarav", "Vivaan", "Aditya", "Vihaan", "Arjun", "Sai", "Reyansh", "Krishna", "Ishaan", "Rohan",
         "Ananya", "Diya", "Saanvi", "Aadhya", "Kavya", "Myra", "Priya", "Neha", "Riya", "Pooja",
         "Sohail", "Imran", "Farhan", "Zoya", "Ayesha", "Karan", "Rahul", "Sneha", "Meera", "Tanvi"]
LAST = ["Sharma", "Verma", "Patel", "Gupta", "Ansari", "Khan", "Mehta", "Joshi", "Singh", "Yadav",
        "Reddy", "Nair", "Iyer", "Shah", "Jain", "Chauhan", "Mishra", "Pandey", "Desai", "Kapoor"]
CITIES = ["Indore", "Surat", "Mumbai", "Pune", "Delhi", "Bengaluru", "Hyderabad", "Ahmedabad",
          "Jaipur", "Bhopal", "Chennai", "Kolkata", "Lucknow", "Nagpur"]


def q(value):
    """SQL literal."""
    if value is None:
        return "NULL"
    if isinstance(value, (int, float)):
        return str(value)
    if isinstance(value, date):
        return f"'{value.isoformat()}'"
    return "'" + str(value).replace("\\", "\\\\").replace("'", "''") + "'"


def batch_insert(table, cols, rows, size=100):
    out = []
    for i in range(0, len(rows), size):
        chunk = rows[i:i + size]
        values = ",\n    ".join("(" + ", ".join(q(v) for v in r) + ")" for r in chunk)
        out.append(f"INSERT INTO {table} ({', '.join(cols)}) VALUES\n    {values};\n")
    return "\n".join(out)


def rand_date(start, end):
    return start + timedelta(days=random.randint(0, (end - start).days))


# ---------------------------------------------------------------- categories
cat_rows = [(c,) for c in CATEGORIES]

# ------------------------------------------------------------------ products
prod_rows = []
for name, cat, price in PRODUCTS:
    stock = random.randint(15, 400)
    if len(prod_rows) in OUT_OF_STOCK:
        stock = 0
    prod_rows.append((name, cat + 1, price, stock, rand_date(date(2022, 1, 1), date(2026, 6, 30))))

# ----------------------------------------------------------------- customers
cust_rows, used_emails = [], set()
for i in range(N_CUSTOMERS):
    first, last = random.choice(FIRST), random.choice(LAST)
    name = f"{first} {last}"
    if random.random() < 0.12:                      # dirty data for the TRIM() task
        name = random.choice(["  ", " ", ""]) + name + random.choice(["  ", " "])
    email = f"{first}.{last}{i}@example.com".lower()
    if random.random() < 0.10:                      # missing e-mails for the COALESCE task
        email = None
    phone = "9" + "".join(random.choice("0123456789") for _ in range(9))
    addr = f"{random.randint(1, 250)}, {random.choice(['MG Road', 'Park Street', 'Station Road', 'Lake View', 'Green Avenue'])}, {random.choice(CITIES)}"
    reg = rand_date(date(2021, 1, 1), date(2026, 10, 31))
    cust_rows.append((name, email, phone, addr, reg))

# ------------------------------------------------------------------- orders
# heavy-tailed customer activity -> a spread of Gold / Silver / Bronze customers
cust_w = [random.paretovariate(1.6) for _ in range(N_CUSTOMERS)]

orders, items, payments, shipping = [], [], [], []
raw_orders = []
for _ in range(N_ORDERS):
    cid = random.choices(range(1, N_CUSTOMERS + 1), weights=cust_w)[0]
    reg = cust_rows[cid - 1][4]
    start = max(reg, date(2023, 1, 1))
    if start > TODAY - timedelta(days=1):
        start = TODAY - timedelta(days=30)
    odate = rand_date(start, TODAY - timedelta(days=1))
    raw_orders.append((odate, cid))
raw_orders.sort()                                   # chronological order ids

for oid, (odate, cid) in enumerate(raw_orders, start=1):
    age = (TODAY - odate).days
    # ---- status
    if age > 45:
        status = random.choices(["Delivered", "Cancelled"], [90, 10])[0]
    elif age > 14:
        status = random.choices(["Delivered", "Shipped", "Cancelled", "Pending"], [60, 15, 15, 10])[0]
    else:
        status = random.choices(["Delivered", "Shipped", "Cancelled", "Pending"], [10, 30, 10, 50])[0]
    if status == "Delivered" and age < 8:
        status = "Shipped"

    # ---- items (1-4 distinct products)
    n_items = random.choices([1, 2, 3, 4], [40, 30, 20, 10])[0]
    chosen = set()
    while len(chosen) < n_items:
        chosen.add(random.choices(range(len(PRODUCTS)), weights=POP)[0])
    total = 0
    for p in sorted(chosen):
        price = PRODUCTS[p][2]
        if price >= 20000:
            qty = random.choices([1, 2], [90, 10])[0]
        elif price >= 3000:
            qty = random.choices([1, 2, 3], [70, 20, 10])[0]
        elif price >= 800:
            qty = random.choices([1, 2, 3, 4, 5], [40, 25, 15, 10, 10])[0]
        else:
            qty = random.choices([1, 2, 4, 6, 8, 10, 12], [10, 10, 15, 20, 20, 15, 10])[0]
        sub = qty * price
        total += sub
        items.append((oid, p + 1, qty, sub))
    orders.append((cid, odate, total, status))

    # ---- payment
    if status in ("Shipped", "Delivered"):
        pstat = "Paid"
    elif status == "Pending":
        pstat = random.choices(["Pending", "Paid"], [60, 40])[0]
    else:
        pstat = random.choices(["Failed", "Pending"], [60, 40])[0]
    pdate = odate + timedelta(days=random.randint(0, 1))
    payments.append((oid, min(pdate, TODAY), random.choice(["Credit Card", "PayPal", "UPI"]), pstat))

    # ---- shipping
    if status in ("Shipped", "Delivered"):
        sdate = min(odate + timedelta(days=random.randint(1, 3)), TODAY)
        if status == "Delivered":
            ddate = sdate + timedelta(days=random.randint(2, 9))
            ddate = min(ddate, TODAY)
            shipping.append((oid, sdate, ddate, "Delivered"))
        else:
            sstat = random.choice(["Dispatched", "In Transit"])
            shipping.append((oid, sdate, None, sstat))

# ------------------------------------------------------------------- output
parts = [
    "-- =============================================================================\n"
    "-- 02_seed_data.sql  |  Sample data (AUTO-GENERATED by scripts/generate_seed_data.py)\n"
    f"-- Seed = {SEED}  |  {len(PRODUCTS)} products, {N_CUSTOMERS} customers, {N_ORDERS} orders\n"
    "-- Do not edit by hand - re-run the generator instead.\n"
    "-- =============================================================================\n\n"
    "USE ecommerce_management;\n\nSET FOREIGN_KEY_CHECKS = 0;\nSET autocommit = 0;\n",
    "-- Categories\n" + batch_insert("categories", ["category_name"], cat_rows),
    "-- Products\n" + batch_insert("products", ["name", "category_id", "price", "stock_quantity", "added_date"], prod_rows),
    "-- Customers\n" + batch_insert("customers", ["name", "email", "phone_number", "address", "registration_date"], cust_rows),
    "-- Orders\n" + batch_insert("orders", ["customer_id", "order_date", "total_amount", "status"], orders),
    "-- Order items\n" + batch_insert("order_items", ["order_id", "product_id", "quantity", "subtotal"], items, 200),
    "-- Payments\n" + batch_insert("payments", ["order_id", "payment_date", "payment_method", "payment_status"], payments),
    "-- Shipping\n" + batch_insert("shipping", ["order_id", "shipping_date", "delivery_date", "shipping_status"], shipping),
    "COMMIT;\nSET FOREIGN_KEY_CHECKS = 1;\nSET autocommit = 1;\n",
]
OUT_FILE.write_text("\n".join(parts), encoding="utf-8")
print(f"Wrote {OUT_FILE}  ({len(orders)} orders, {len(items)} items, {len(shipping)} shipments)")

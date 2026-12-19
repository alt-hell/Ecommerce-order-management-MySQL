# Entity-Relationship Diagram

GitHub renders the Mermaid diagram below automatically.

```mermaid
erDiagram
    CATEGORIES ||--o{ PRODUCTS    : "classifies"
    CUSTOMERS  ||--o{ ORDERS      : "places"
    ORDERS     ||--|{ ORDER_ITEMS : "contains"
    PRODUCTS   ||--o{ ORDER_ITEMS : "is sold as"
    ORDERS     ||--o{ PAYMENTS    : "is paid by"
    ORDERS     ||--o| SHIPPING    : "is shipped via"
    ORDERS     ||--o{ ORDER_STATUS_LOG : "is audited in"

    CATEGORIES {
        int category_id PK
        varchar category_name UK
    }
    PRODUCTS {
        int product_id PK
        varchar name UK
        int category_id FK
        decimal price
        int stock_quantity
        date added_date
    }
    CUSTOMERS {
        int customer_id PK
        varchar name
        varchar email UK "nullable"
        varchar phone_number
        varchar address
        date registration_date
    }
    ORDERS {
        int order_id PK
        int customer_id FK
        date order_date
        decimal total_amount
        enum status "Pending|Shipped|Delivered|Cancelled"
    }
    ORDER_ITEMS {
        int order_item_id PK
        int order_id FK
        int product_id FK
        int quantity
        decimal subtotal
    }
    PAYMENTS {
        int payment_id PK
        int order_id FK
        date payment_date
        enum payment_method "Credit Card|PayPal|UPI"
        enum payment_status "Paid|Pending|Failed"
    }
    SHIPPING {
        int shipping_id PK
        int order_id FK
        date shipping_date
        date delivery_date "nullable"
        enum shipping_status "Dispatched|In Transit|Delivered"
    }
    ORDER_STATUS_LOG {
        int log_id PK
        int order_id
        varchar old_status
        varchar new_status
        timestamp changed_at
    }
```

## Delete behaviour

| Parent -> Child | Rule | Why |
|---|---|---|
| categories -> products | `RESTRICT` | Never silently lose a product catalogue |
| customers -> orders | `RESTRICT` | Order history must survive; delete orders explicitly first |
| products -> order_items | `RESTRICT` | Sold products can't be deleted |
| orders -> order_items / payments / shipping | `CASCADE` | Child rows have no meaning without their order |

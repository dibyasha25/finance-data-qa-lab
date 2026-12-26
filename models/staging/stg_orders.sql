-- One row per order. Each order is a booking; order_date = booking date.
select
    cast(order_key as integer)    as order_key,
    cast(customer_key as integer) as customer_key,
    cast(store_key as integer)    as store_key,
    cast(order_date as date)      as order_date,
    cast(delivery_date as date)   as delivery_date,
    currency_code                 as billing_currency
from {{ source('contoso', 'orders') }}
{% if var('inject_faults') %}
union all
select
    cast(order_key as integer), cast(customer_key as integer), cast(store_key as integer),
    cast(order_date as date), cast(delivery_date as date), billing_currency
from {{ ref('fault_orders') }}
{% endif %}

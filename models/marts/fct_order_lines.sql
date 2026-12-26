-- Grain: one row per order line (order_key + line_number).
--
-- Finance mapping:
--   booking_date              = order_date    -> counts toward bookings
--   revenue_recognition_date  = delivery_date -> counts toward recognised revenue
--   net_amount_usd            = the booked / recognised value of the line
-- All *_usd columns are USD. net_amount_billing_ccy is the same value in the
-- customer's billing currency, at the USD rate on the order date.
with lines as (
    select * from {{ ref('stg_order_lines') }}
),

orders as (
    select * from {{ ref('stg_orders') }}
),

fx as (
    select * from {{ ref('stg_fx_usd') }}
)

select
    cast(l.order_key as varchar) || '-' || cast(l.line_number as varchar) as order_line_id,
    l.order_key,
    l.line_number,
    o.customer_key,
    o.store_key,
    l.product_key,

    o.order_date                                    as booking_date,
    o.delivery_date                                 as revenue_recognition_date,
    datediff('day', o.order_date, o.delivery_date)  as days_to_deliver,

    o.billing_currency,
    fx.usd_to_currency_rate,

    l.quantity,
    l.list_price_usd,
    l.net_price_usd,
    l.unit_cost_usd,

    l.list_price_usd * l.quantity                          as gross_amount_usd,
    (l.list_price_usd - l.net_price_usd) * l.quantity      as discount_usd,
    l.net_price_usd * l.quantity                           as net_amount_usd,
    l.unit_cost_usd * l.quantity                           as cogs_usd,
    (l.net_price_usd - l.unit_cost_usd) * l.quantity       as gross_margin_usd,
    l.net_price_usd * l.quantity * fx.usd_to_currency_rate as net_amount_billing_ccy

from lines l
join orders o
  on l.order_key = o.order_key
left join fx
  on fx.rate_date = o.order_date
 and fx.currency  = o.billing_currency

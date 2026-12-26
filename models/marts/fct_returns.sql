-- Grain: one row per return. Value = quantity returned × the price actually charged (USD).
select
    r.return_id,
    r.order_line_id,
    r.return_date,
    r.quantity_returned,
    l.quantity                               as quantity_sold,
    l.net_price_usd,
    r.quantity_returned * l.net_price_usd    as return_amount_usd,
    r.reason
from {{ ref('stg_returns') }} r
join {{ ref('fct_order_lines') }} l
  on r.order_line_id = l.order_line_id

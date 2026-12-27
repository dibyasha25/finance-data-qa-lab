-- Verifiability: monthly net sales recomputed straight from RAW (orders x order lines),
-- next to the same figure from the mart. diff_usd = mart - source; 0 means the mart
-- still reconciles to the source. Net amount = quantity x net price, as in fct_order_lines.
with source_side as (
    select
        cast(date_trunc('month', cast(o.order_date as date)) as date) as month,
        sum(l.quantity * l.net_price)                                 as source_net_usd
    from {{ source('contoso', 'orders') }} o
    join {{ source('contoso', 'orderrows') }} l
      on o.order_key = l.order_key
    group by 1
),

mart_side as (
    select
        cast(date_trunc('month', booking_date) as date) as month,
        sum(net_amount_usd)                             as mart_net_usd
    from {{ ref('fct_order_lines') }}
    group by 1
)

select
    coalesce(s.month, m.month)                                  as month,
    s.source_net_usd,
    m.mart_net_usd,
    coalesce(m.mart_net_usd, 0) - coalesce(s.source_net_usd, 0) as diff_usd
from source_side s
full outer join mart_side m
  on s.month = m.month

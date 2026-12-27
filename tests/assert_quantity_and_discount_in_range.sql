-- Consistency (valid values): quantity 1-100 and discount 0-50% of list price.
select order_line_id, quantity, list_price_usd, net_price_usd,
       (list_price_usd - net_price_usd) / nullif(list_price_usd, 0) as discount_share
from {{ ref('fct_order_lines') }}
where quantity not between 1 and 100
   or (list_price_usd - net_price_usd) / nullif(list_price_usd, 0) not between 0 and 0.5

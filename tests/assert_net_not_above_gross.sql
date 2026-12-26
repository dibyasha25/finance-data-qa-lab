-- Accuracy: the price charged can never be higher than the list price.
select order_line_id, list_price_usd, net_price_usd
from {{ ref('fct_order_lines') }}
where net_price_usd > list_price_usd

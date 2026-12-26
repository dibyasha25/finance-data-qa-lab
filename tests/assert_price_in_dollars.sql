-- Consistency (units): a line's list price should be close to the product's catalogue
-- price. Real data sits between 0.9x and 1.5x (prices change over time); anything outside
-- 0.5x-2x means a unit mix-up, e.g. cents instead of dollars.
select l.order_line_id, l.list_price_usd, p.catalogue_price_usd,
       l.list_price_usd / nullif(p.catalogue_price_usd, 0) as price_ratio
from {{ ref('fct_order_lines') }} l
join {{ ref('dim_product') }} p on l.product_key = p.product_key
where l.list_price_usd / nullif(p.catalogue_price_usd, 0) not between 0.5 and 2

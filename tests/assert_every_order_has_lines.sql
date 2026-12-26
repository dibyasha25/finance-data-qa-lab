-- Completeness: every order must have at least one line. Orders without lines never
-- reach fct_order_lines, so no other test would notice them.
select o.order_key
from {{ ref('stg_orders') }} o
left join {{ ref('stg_order_lines') }} l on o.order_key = l.order_key
where l.order_key is null

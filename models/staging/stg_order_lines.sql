-- One row per order line. Prices are USD per unit.
select
    cast(order_key as integer)   as order_key,
    cast(line_number as integer) as line_number,
    cast(product_key as integer) as product_key,
    cast(quantity as integer)    as quantity,
    unit_price                   as list_price_usd,
    net_price                    as net_price_usd,
    unit_cost                    as unit_cost_usd
from {{ source('contoso', 'orderrows') }}
{% if var('inject_faults') %}
union all
select
    cast(order_key as integer), cast(line_number as integer), cast(product_key as integer),
    cast(quantity as integer), list_price_usd, net_price_usd, unit_cost_usd
from {{ ref('fault_order_lines') }}
{% endif %}

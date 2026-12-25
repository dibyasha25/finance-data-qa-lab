select
    cast(product_key as integer) as product_key,
    product_code,
    product_name,
    manufacturer,
    brand,
    category_name                as category,
    sub_category_name            as subcategory,
    price                        as catalogue_price_usd,
    cost                         as catalogue_cost_usd
from {{ source('contoso', 'product') }}

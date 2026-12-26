-- One row per return. Contoso has no returns, so these 8 are planted on real order lines
-- to test that revenue is reported net of returns.
select
    return_id,
    cast(order_key as integer)                              as order_key,
    cast(line_number as integer)                            as line_number,
    cast(order_key as varchar) || '-' || cast(line_number as varchar) as order_line_id,
    cast(return_date as date)                               as return_date,
    cast(quantity_returned as integer)                      as quantity_returned,
    reason
from {{ ref('returns') }}

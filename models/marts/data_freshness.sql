-- Timeliness: how old is the latest booking compared with the as-of date?
-- as_of_date var defaults to today; pass --vars "{as_of_date: 'YYYY-MM-DD'}" to check a past date.
select
    max(booking_date) as latest_booking_date,
    {% if var('as_of_date') %}cast('{{ var("as_of_date") }}' as date){% else %}current_date{% endif %} as as_of_date,
    datediff('day', max(booking_date), as_of_date) as days_stale,
    days_stale > 1 as is_stale
from {{ ref('fct_order_lines') }}

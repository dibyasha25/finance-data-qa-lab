-- Daily rate from USD to each currency. The raw table holds every currency
-- pair; keeping only from_currency = 'USD' stops joins fanning out 5x.
select
    cast(date as date) as rate_date,
    to_currency        as currency,
    exchange           as usd_to_currency_rate
from {{ source('contoso', 'fx') }}
where from_currency = 'USD'

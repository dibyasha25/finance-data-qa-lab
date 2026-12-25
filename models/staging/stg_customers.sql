select
    cast(customer_key as integer) as customer_key,
    continent,
    country_full                  as country,
    state_full                    as state,
    city,
    gender,
    cast(age as integer)          as age,
    occupation,
    company
from {{ source('contoso', 'customer') }}

-- store_key 999999 is the online channel, not a physical store.
select
    cast(store_key as integer)  as store_key,
    cast(store_code as integer) as store_code,
    case when store_key = 999999 then 'Online' else 'Physical' end as channel,
    country_code,
    country_name                as country,
    state,
    cast(open_date as date)     as open_date,
    cast(close_date as date)    as close_date,
    coalesce(nullif(trim(status), ''), 'Trading') as status
from {{ source('contoso', 'store') }}

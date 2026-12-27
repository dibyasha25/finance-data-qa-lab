-- Reliability: what's in Snowflake matches the recorded file loads.
-- 1) RAW row counts equal the audited file row counts.
-- 2) Staging models that keep every row (1:1 with RAW) have the same count.
--    stg_fx_usd is filtered to USD on purpose, so only its RAW count is checked.
with actual as (
    select 'calendar' as table_name, (select count(*) from {{ source('contoso', 'calendar') }}) as raw_rows, (select count(*) from {{ ref('stg_calendar') }}) as staging_rows
    union all select 'customer', (select count(*) from {{ source('contoso', 'customer') }}), (select count(*) from {{ ref('stg_customers') }})
    union all select 'fx', (select count(*) from {{ source('contoso', 'fx') }}), null
    union all select 'orderrows', (select count(*) from {{ source('contoso', 'orderrows') }}), (select count(*) from {{ ref('stg_order_lines') }})
    union all select 'orders', (select count(*) from {{ source('contoso', 'orders') }}), (select count(*) from {{ ref('stg_orders') }})
    union all select 'product', (select count(*) from {{ source('contoso', 'product') }}), (select count(*) from {{ ref('stg_products') }})
    union all select 'store', (select count(*) from {{ source('contoso', 'store') }}), (select count(*) from {{ ref('stg_stores') }})
)
select a.table_name, l.row_count as audited_rows, a.raw_rows, a.staging_rows
from actual a
left join {{ ref('load_audit') }} l on a.table_name = l.table_name
where l.row_count is null
   or a.raw_rows != l.row_count
   or (a.staging_rows is not null and a.staging_rows != l.row_count)

-- One row per customer.
select * from {{ ref('stg_customers') }}

-- One row per store; store_key 999999 is the online channel.
select * from {{ ref('stg_stores') }}

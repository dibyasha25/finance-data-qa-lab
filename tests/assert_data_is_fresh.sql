{{ config(severity='warn') }}
-- Timeliness: warn (not fail) when the latest booking is more than 1 day before the as-of date.
-- Expected to WARN on this snapshot: the data ends 2024-04-20.
select * from {{ ref('data_freshness') }} where is_stale

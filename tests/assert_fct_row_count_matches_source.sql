-- The fact table must have exactly one row per source order line:
-- no lines dropped by the joins, none duplicated by the fx join.
-- A singular test passes when it returns 0 rows.
select src.n as source_lines, fct.n as fact_lines
from (select count(*) as n from {{ source('contoso', 'orderrows') }}) src
cross join (select count(*) as n from {{ ref('fct_order_lines') }}) fct
where src.n <> fct.n

-- Completeness: every return must match a real order line. fct_returns uses an inner
-- join, so an unmatched return would silently disappear; this catches it.
select r.return_id
from {{ ref('stg_returns') }} r
left join {{ ref('fct_returns') }} f on r.return_id = f.return_id
where f.return_id is null

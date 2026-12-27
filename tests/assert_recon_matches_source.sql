-- Verifiability: monthly net sales in the mart must equal the source, unless the difference
-- is documented in the known_gaps seed.
select r.month, r.source_net_usd, r.mart_net_usd, r.diff_usd, g.expected_diff_usd
from {{ ref('recon_monthly_net') }} r
left join {{ ref('known_gaps') }} g on r.month = g.month
where abs(r.diff_usd - coalesce(g.expected_diff_usd, 0)) > 0.01

-- QUALIFY filters on a window function after it is computed (WHERE runs before window functions).
select fiscal_year, country, store_key, net_revenue_usd
from {{ ref('fin_store_rankings') }}
where channel = 'Physical'
qualify rank() over (partition by fiscal_year, country order by net_revenue_usd desc) <= 3
order by fiscal_year, country, net_revenue_usd desc

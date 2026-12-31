-- Verifiability: store totals per fiscal year must equal the monthly totals.
with s as (
    select fiscal_year, sum(net_revenue_usd) as store_total
    from {{ ref('fin_store_rankings') }} group by 1
),
m as (
    select fiscal_year, sum(net_revenue_usd) as monthly_total
    from {{ ref('fin_monthly_revenue') }} group by 1
)
select coalesce(s.fiscal_year, m.fiscal_year) as fiscal_year, s.store_total, m.monthly_total
from s full outer join m on s.fiscal_year = m.fiscal_year
where s.store_total is null or m.monthly_total is null
   or abs(s.store_total - m.monthly_total) > 0.01

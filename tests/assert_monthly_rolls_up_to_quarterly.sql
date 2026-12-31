-- Verifiability: the months of each quarter must add up to the quarterly summary.
with m as (
    select fiscal_quarter_label, sum(net_revenue_usd) as monthly_total
    from {{ ref('fin_monthly_revenue') }}
    group by 1
)
select q.fiscal_quarter_label, q.net_revenue_after_returns_usd, m.monthly_total
from {{ ref('fin_quarterly_summary') }} q
full outer join m on q.fiscal_quarter_label = m.fiscal_quarter_label
where m.monthly_total is null
   or q.net_revenue_after_returns_usd is null
   or abs(q.net_revenue_after_returns_usd - m.monthly_total) > 0.01

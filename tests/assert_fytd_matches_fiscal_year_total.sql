-- The FYTD running total in each fiscal year's last month must equal that year's total.
with last_month as (
    select fiscal_year, fytd_net_revenue_usd,
           row_number() over (partition by fiscal_year order by month desc) as rn
    from {{ ref('fin_monthly_revenue') }}
),
totals as (
    select fiscal_year, sum(net_revenue_usd) as year_total
    from {{ ref('fin_monthly_revenue') }}
    group by 1
)
select l.fiscal_year, l.fytd_net_revenue_usd, t.year_total
from last_month l
join totals t on l.fiscal_year = t.fiscal_year
where l.rn = 1 and abs(l.fytd_net_revenue_usd - t.year_total) > 0.01

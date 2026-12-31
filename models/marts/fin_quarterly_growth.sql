-- Quarter-on-quarter (QoQ) and year-on-year (YoY) growth of net revenue after returns.
-- Rule (Comparability): growth is NULL when this quarter or the quarter it is compared
-- with is partial. A 75-day quarter compared with a 92-day one would show fake growth.

with quarters as (
    select
        fiscal_quarter_label,
        net_revenue_after_returns_usd as net_revenue_usd,
        is_partial_period
    from {{ ref('fin_quarterly_summary') }}
),

with_lags as (
    select
        fiscal_quarter_label,
        net_revenue_usd,
        is_partial_period,

        -- previous quarter (1 row back)
        lag(net_revenue_usd, 1)   over (order by fiscal_quarter_label) as prev_quarter_net_usd,
        lag(is_partial_period, 1) over (order by fiscal_quarter_label) as prev_quarter_is_partial,

        -- same quarter last year (4 rows back)
        lag(net_revenue_usd, 4)   over (order by fiscal_quarter_label) as same_quarter_last_year_net_usd,
        lag(is_partial_period, 4) over (order by fiscal_quarter_label) as same_quarter_last_year_is_partial
    from quarters
)

select
    fiscal_quarter_label,
    net_revenue_usd,
    is_partial_period,
    prev_quarter_net_usd,
    same_quarter_last_year_net_usd,

    case
        when prev_quarter_net_usd is null then null                   -- no earlier quarter
        when is_partial_period or prev_quarter_is_partial then null   -- not comparable
        else round((net_revenue_usd - prev_quarter_net_usd)
                   / nullif(prev_quarter_net_usd, 0) * 100, 2)
    end as qoq_growth_pct,

    case
        when same_quarter_last_year_net_usd is null then null
        when is_partial_period or same_quarter_last_year_is_partial then null
        else round((net_revenue_usd - same_quarter_last_year_net_usd)
                   / nullif(same_quarter_last_year_net_usd, 0) * 100, 2)
    end as yoy_growth_pct

from with_lags

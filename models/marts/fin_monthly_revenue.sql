-- Monthly net revenue after returns, with a fiscal-year-to-date (FYTD) running total
-- and a 3-month moving average. Fiscal year runs May-April.
-- Revenue is recognised on the delivery date; returns count in the month they happen
-- (same rules as fin_quarterly_summary, so the months add up to the quarters).

with revenue as (
    select
        date_trunc('month', revenue_recognition_date) as month,
        sum(net_amount_usd)                           as recognised_revenue_usd
    from {{ ref('fct_order_lines') }}
    group by 1
),

returns as (
    select
        date_trunc('month', return_date) as month,
        sum(return_amount_usd)           as returns_usd
    from {{ ref('fct_returns') }}
    group by 1
),

booking_range as (
    select min(booking_date) as first_booking, max(booking_date) as last_booking
    from {{ ref('fct_order_lines') }}
),

monthly as (
    select
        coalesce(r.month, x.month)                                         as month,
        d.fiscal_year,
        d.fiscal_quarter_label,
        coalesce(r.recognised_revenue_usd, 0)                              as recognised_revenue_usd,
        coalesce(x.returns_usd, 0)                                         as returns_usd,
        coalesce(r.recognised_revenue_usd, 0) - coalesce(x.returns_usd, 0) as net_revenue_usd,
        (coalesce(r.month, x.month) < b.first_booking
            or last_day(coalesce(r.month, x.month)) > b.last_booking)      as is_partial_month
    from revenue r
    full outer join returns x on r.month = x.month
    join {{ ref('dim_date') }} d on d.date_day = coalesce(r.month, x.month)
    cross join booking_range b
)

select
    month,
    fiscal_year,
    fiscal_quarter_label,
    recognised_revenue_usd,
    returns_usd,
    net_revenue_usd,
    is_partial_month,

    -- running total that restarts every fiscal year
    sum(net_revenue_usd) over (
        partition by fiscal_year
        order by month
        rows between unbounded preceding and current row
    ) as fytd_net_revenue_usd,

    -- 3-month moving average; NULL until 3 months exist or if any of them is partial
    case
        when count(*) over (order by month rows between 2 preceding and current row) < 3 then null
        when max(iff(is_partial_month, 1, 0)) over (order by month rows between 2 preceding and current row) = 1 then null
        else round(avg(net_revenue_usd) over (order by month rows between 2 preceding and current row), 2)
    end as moving_avg_3m_usd

from monthly
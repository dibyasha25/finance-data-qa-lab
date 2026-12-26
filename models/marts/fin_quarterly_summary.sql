-- Grain: one row per fiscal quarter that overlaps the data.
--   bookings_usd                   net value of lines ordered in the quarter
--   recognised_revenue_usd         net value of lines delivered in the quarter
--   backlog_usd_at_quarter_end     ordered on or before quarter end, delivered after it
--   returns_usd                    value of goods returned in the quarter (by return date)
--   net_revenue_after_returns_usd  recognised revenue minus returns
with quarters as (
    select fiscal_year, fiscal_quarter, fiscal_quarter_label,
           min(date_day) as quarter_start, max(date_day) as quarter_end
    from {{ ref('dim_date') }}
    group by 1, 2, 3
),

lines as (
    select booking_date, revenue_recognition_date, net_amount_usd
    from {{ ref('fct_order_lines') }}
),

data_range as (
    select min(booking_date) as first_day, max(revenue_recognition_date) as last_day
    from lines
),

base as (
    select
        q.fiscal_year, q.fiscal_quarter, q.fiscal_quarter_label, q.quarter_start, q.quarter_end,
        sum(case when l.booking_date between q.quarter_start and q.quarter_end
                 then l.net_amount_usd else 0 end)                       as bookings_usd,
        sum(case when l.revenue_recognition_date between q.quarter_start and q.quarter_end
                 then l.net_amount_usd else 0 end)                       as recognised_revenue_usd,
        sum(case when l.booking_date <= q.quarter_end
                  and l.revenue_recognition_date > q.quarter_end
                 then l.net_amount_usd else 0 end)                       as backlog_usd_at_quarter_end
    from quarters q
    cross join data_range d
    cross join lines l
    where q.quarter_end >= d.first_day
      and q.quarter_start <= d.last_day
    group by 1, 2, 3, 4, 5
),

returns_by_quarter as (
    select q.fiscal_quarter_label, sum(r.return_amount_usd) as returns_usd
    from quarters q
    join {{ ref('fct_returns') }} r
      on r.return_date between q.quarter_start and q.quarter_end
    group by 1
)

select
    b.*,
    coalesce(r.returns_usd, 0)                            as returns_usd,
    b.recognised_revenue_usd - coalesce(r.returns_usd, 0) as net_revenue_after_returns_usd
from base b
left join returns_by_quarter r
  on b.fiscal_quarter_label = r.fiscal_quarter_label

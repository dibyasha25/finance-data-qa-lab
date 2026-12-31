-- Each quarter starts the day after the previous one ends (no gaps or overlaps).
with q as (
    select fiscal_quarter_label, period_start,
           lag(period_end) over (order by period_end) as prev_end
    from {{ ref('sec_revenue_quarterly') }}
)
select fiscal_quarter_label, period_start, prev_end
from q
where prev_end is not null and period_start != dateadd('day', 1, prev_end)

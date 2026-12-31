-- Catches mixing up quarter and year-to-date values: every quarter is about 3 months long and
-- positive, and a derived Q4 stays within 0.8x-1.5x of the same year's Q3.
with q as (select * from {{ ref('sec_revenue_quarterly') }})
select fiscal_quarter_label, 'bad quarter length or value' as problem
from q
where revenue_usd <= 0 or datediff('day', period_start, period_end) + 1 not between 80 and 100
union all
select q4.fiscal_quarter_label, 'derived Q4 out of range vs Q3'
from q q4
join q q3 on q3.fiscal_year = q4.fiscal_year and q3.fiscal_quarter = 3
where q4.is_derived and q4.revenue_usd not between 0.8 * q3.revenue_usd and 1.5 * q3.revenue_usd

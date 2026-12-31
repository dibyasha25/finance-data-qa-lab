-- Salesforce quarterly revenue from SEC filings (latest filing per period). Quarters come from
-- 10-Qs, or from the quarterly note in older 10-Ks (FY2018-FY2020). Where no Q4 figure is filed,
-- Q4 is derived as the 10-K annual total minus Q1-Q3.
-- Units: full US dollars. Year-to-date periods (6 and 9 months) are excluded.

with periods as (
    select * from {{ ref('stg_sec_revenue') }}
    where period_type in ('quarter', 'year')
),

quarters as (
    select fiscal_year, fiscal_quarter, period_start, period_end, revenue_usd, form, accn, filed, was_restated
    from periods
    where period_type = 'quarter'
),

years as (
    select fiscal_year, period_start, period_end, revenue_usd as annual_revenue_usd,
           accn as annual_accn, filed as annual_filed
    from periods
    where period_type = 'year'
),

q1_to_q3 as (
    select fiscal_year, sum(revenue_usd) as q1_q3_usd, count(*) as quarters_found
    from quarters
    where fiscal_quarter in (1, 2, 3)
    group by 1
),

derived_q4 as (
    select
        y.fiscal_year,
        4                                     as fiscal_quarter,
        dateadd('month', 9, y.period_start)   as period_start,
        y.period_end,
        y.annual_revenue_usd - q.q1_q3_usd    as revenue_usd,
        '10-K minus Q1-Q3'                    as form,
        y.annual_accn                         as accn,
        y.annual_filed                        as filed,
        false                                 as was_restated
    from years y
    join q1_to_q3 q on y.fiscal_year = q.fiscal_year and q.quarters_found = 3
    where not exists (
        select 1 from quarters x where x.fiscal_year = y.fiscal_year and x.fiscal_quarter = 4
    )
),

all_quarters as (
    select *, false as is_derived from quarters
    union all
    select fiscal_year, fiscal_quarter, period_start, period_end, revenue_usd, form, accn, filed,
           was_restated, true as is_derived
    from derived_q4
)

select
    'FY' || a.fiscal_year || ' Q' || a.fiscal_quarter     as fiscal_quarter_label,
    a.fiscal_year,
    a.fiscal_quarter,
    a.period_start,
    a.period_end,
    a.revenue_usd,
    a.is_derived,
    a.was_restated,
    a.form,
    a.accn,
    a.filed,
    y.annual_revenue_usd,
    count(*) over (partition by a.fiscal_year) = 4        as is_complete_fiscal_year
from all_quarters a
left join years y on a.fiscal_year = y.fiscal_year

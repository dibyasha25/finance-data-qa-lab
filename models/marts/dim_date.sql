-- One row per day, with calendar and fiscal attributes.
-- Fiscal year starts in var('fiscal_year_start_month') (5 = May) and is named
-- after the calendar year it ends in: May 2023 to April 2024 = FY2024.
{% set fy_start = var('fiscal_year_start_month') %}

with days as (
    select
        date_day,
        cast(extract(year from date_day) as integer)  as calendar_year,
        cast(extract(month from date_day) as integer) as calendar_month
    from {{ ref('stg_calendar') }}
),

fiscal as (
    select
        *,
        -- May = fiscal month 1 ... April = fiscal month 12
        mod(calendar_month - {{ fy_start }} + 12, 12) + 1 as fiscal_month,
        -- months from May onwards belong to the NEXT fiscal year
        calendar_year
          + case when {{ fy_start }} > 1 and calendar_month >= {{ fy_start }} then 1 else 0 end
                                                         as fiscal_year
    from days
)

select
    date_day,
    calendar_year,
    calendar_month,
    cast(floor((calendar_month - 1) / 3) + 1 as integer) as calendar_quarter,
    cast(date_trunc('month', date_day) as date)           as month_start,
    fiscal_year,
    fiscal_month,
    cast(floor((fiscal_month - 1) / 3) + 1 as integer)   as fiscal_quarter,
    'FY' || cast(fiscal_year as varchar)
      || ' Q' || cast(cast(floor((fiscal_month - 1) / 3) + 1 as integer) as varchar)
                                                          as fiscal_quarter_label
from fiscal

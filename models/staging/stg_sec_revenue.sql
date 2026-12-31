-- SEC revenue facts for Salesforce (us-gaap RevenueFromContractWithCustomerExcludingAssessedTax).
-- One row per reported period, keeping the latest filing when a period was reported more than once.
-- Fiscal year ends 31 January and is named for the year it ends in (FY2025 = Feb 2024 - Jan 2025).
-- The fy/fp fields in SEC data describe the FILING, not the period (a 10-Q also shows last year's
-- quarter), so fiscal year and quarter are derived from period_end.

with facts as (
    select
        period_start,
        period_end,
        value_usd,
        form,
        filed,
        accn,
        datediff('day', period_start, period_end) + 1 as duration_days
    from {{ ref('salesforce_revenue_facts') }}
    -- one revenue definition only (ASC 606); other tags must not mix into the same periods
    where concept = 'RevenueFromContractWithCustomerExcludingAssessedTax'
),

ranked as (
    select
        *,
        row_number() over (partition by period_start, period_end order by filed desc, accn desc) as rn,
        min(value_usd) over (partition by period_start, period_end) as min_value_reported,
        max(value_usd) over (partition by period_start, period_end) as max_value_reported
    from facts
)

select
    period_start,
    period_end,
    duration_days,
    case
        when duration_days between 80 and 100  then 'quarter'
        when duration_days between 360 and 370 then 'year'
        else 'year_to_date'
    end as period_type,
    case when month(period_end) = 1 then year(period_end) else year(period_end) + 1 end as fiscal_year,
    case month(period_end) when 4 then 1 when 7 then 2 when 10 then 3 when 1 then 4 end as fiscal_quarter,
    value_usd as revenue_usd,
    form,
    filed,
    accn,
    min_value_reported != max_value_reported as was_restated
from ranked
where rn = 1

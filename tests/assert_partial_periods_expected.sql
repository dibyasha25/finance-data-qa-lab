-- Comparability: only the first and last quarters are partial (orders run 2021-05-18 to 2024-04-20).
-- Fails if a different set of quarters is flagged, or a quarter has impossible day counts.
with actual as (
    select fiscal_quarter_label from {{ ref('fin_quarterly_summary') }} where is_partial_period
),
expected as (
    select 'FY2022 Q1' as fiscal_quarter_label union all select 'FY2024 Q4'
),
set_diff as (
    select coalesce(a.fiscal_quarter_label, e.fiscal_quarter_label) as fiscal_quarter_label,
           case when a.fiscal_quarter_label is null then 'expected partial, not flagged'
                else 'flagged partial, not expected' end as problem
    from actual a
    full outer join expected e on a.fiscal_quarter_label = e.fiscal_quarter_label
    where a.fiscal_quarter_label is null or e.fiscal_quarter_label is null
),
bad_days as (
    select fiscal_quarter_label, 'impossible day counts' as problem
    from {{ ref('fin_quarterly_summary') }}
    where days_in_quarter not between 89 and 92
       or days_with_data not between 1 and days_in_quarter
)
select * from set_diff
union all
select * from bad_days

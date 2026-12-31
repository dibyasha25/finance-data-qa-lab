-- Comparability: growth must never be computed against a partial quarter, and the number
-- of growth values must match the 12 quarters with 2 partial ones (9 QoQ, 6 YoY).
with g as (
    select *,
        lag(is_partial_period, 1) over (order by fiscal_quarter_label) as prev_partial,
        lag(is_partial_period, 4) over (order by fiscal_quarter_label) as ly_partial
    from {{ ref('fin_quarterly_growth') }}
),
bad_rows as (
    select fiscal_quarter_label, 'growth on a partial quarter' as problem
    from g
    where (qoq_growth_pct is not null and (is_partial_period or prev_partial))
       or (yoy_growth_pct is not null and (is_partial_period or ly_partial))
),
bad_counts as (
    select 'wrong number of growth values' as fiscal_quarter_label,
           'qoq=' || count(qoq_growth_pct) || ', yoy=' || count(yoy_growth_pct) as problem
    from g
    having count(qoq_growth_pct) != 9 or count(yoy_growth_pct) != 6
)
select * from bad_rows
union all
select * from bad_counts

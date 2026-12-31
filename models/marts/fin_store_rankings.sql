-- Net revenue (after returns) per store per fiscal year, with rankings.
-- Physical stores are ranked within their country and overall. The online store is a
-- channel, not a shop, so it isn't ranked against shops (its ranks are NULL).
-- Revenue counts on the delivery date and returns on the return date (same rules as
-- fin_monthly_revenue), so store totals add up to each fiscal year's total.

with revenue as (
    select l.store_key, d.fiscal_year, sum(l.net_amount_usd) as recognised_revenue_usd
    from {{ ref('fct_order_lines') }} l
    join {{ ref('dim_date') }} d on d.date_day = l.revenue_recognition_date
    group by 1, 2
),

returns as (
    select l.store_key, d.fiscal_year, sum(r.return_amount_usd) as returns_usd
    from {{ ref('fct_returns') }} r
    join {{ ref('fct_order_lines') }} l on r.order_line_id = l.order_line_id
    join {{ ref('dim_date') }} d on d.date_day = r.return_date
    group by 1, 2
),

store_year as (
    select
        coalesce(rv.store_key, rt.store_key)     as store_key,
        coalesce(rv.fiscal_year, rt.fiscal_year) as fiscal_year,
        coalesce(rv.recognised_revenue_usd, 0) - coalesce(rt.returns_usd, 0) as net_revenue_usd
    from revenue rv
    full outer join returns rt
        on rv.store_key = rt.store_key and rv.fiscal_year = rt.fiscal_year
)

select
    sy.fiscal_year || '-' || sy.store_key as store_year_id,
    sy.fiscal_year,
    sy.store_key,
    s.country,
    s.channel,
    s.status,
    sy.net_revenue_usd,

    case when s.channel = 'Physical' then
        rank() over (partition by sy.fiscal_year, s.channel, s.country
                     order by sy.net_revenue_usd desc)
    end as rank_in_country,

    case when s.channel = 'Physical' then
        rank() over (partition by sy.fiscal_year, s.channel
                     order by sy.net_revenue_usd desc)
    end as rank_overall,

    round(100 * sy.net_revenue_usd
          / nullif(sum(sy.net_revenue_usd) over (partition by sy.fiscal_year, s.channel, s.country), 0), 2)
        as share_of_country_pct

from store_year sy
join {{ ref('dim_store') }} s on sy.store_key = s.store_key
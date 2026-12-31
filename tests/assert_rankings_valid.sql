-- Every country league table starts at rank 1 and never ranks past its store count;
-- the online store is never ranked against shops.
select fiscal_year, country, 'bad country ranks' as problem
from {{ ref('fin_store_rankings') }}
where channel = 'Physical'
group by fiscal_year, country
having min(rank_in_country) != 1 or max(rank_in_country) > count(*)
union all
select fiscal_year, country, 'online store was ranked'
from {{ ref('fin_store_rankings') }}
where channel = 'Online' and (rank_in_country is not null or rank_overall is not null)

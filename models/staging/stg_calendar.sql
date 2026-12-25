select cast(date as date) as date_day
from {{ source('contoso', 'calendar') }}

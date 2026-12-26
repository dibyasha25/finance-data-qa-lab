-- Accuracy: a return can't be bigger than the quantity sold on that line.
select return_id, quantity_returned, quantity_sold
from {{ ref('fct_returns') }}
where quantity_returned > quantity_sold

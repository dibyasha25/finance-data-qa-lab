# finance-data-qa-lab

> Testing an AI finance assistant against financial data quality checks.
> dbt + Snowflake star schema on Contoso sales data (bookings, revenue, backlog,
> margin, multi-currency), with a golden-question evaluation that flags hallucinations.

**Stack:** Snowflake · dbt · SQL · Python · LLM API

## Why this project
Finance teams are starting to ask AI assistants for numbers like revenue,
bookings and growth. A wrong answer that sounds confident is worse than no
answer. This project builds finance-style data, tests it against the qualities
financial data must have, then scores an AI assistant on the same checks.

## Data
Contoso sales data (synthetic, from the SQLBI Contoso Data Generator V2),
mapped to finance terms:

| Finance term | In this data |
| --- | --- |
| Booking | A customer order, counted on the order date |
| Recognised revenue | An order line, counted on the delivery date |
| Backlog | Booked but not yet delivered at period end |
| Gross margin | Net amount minus cost of goods sold |
| Multi-currency | Customers billed in AUD, CAD, EUR, GBP or USD (amounts stored in USD) |

What the raw tables look like: [docs/data_preview.md](docs/data_preview.md)

## Progress
- [ ] Phase 1: data model (Snowflake load, dbt star schema, tests)
- [ ] Phase 2: data quality checks with planted defects
- [ ] Phase 3: finance metrics (YoY, running totals, rankings)
- [ ] Phase 4: AI assistant + golden-question evaluation

## Topics
dbt · snowflake · analytics-engineering · data-quality · financial-data · llm-evaluation · sql · star-schema

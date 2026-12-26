# Finance mapping and data traps

What each number in this project means, where it lives, and the traps in the data.
This is also the reference document the AI assistant will retrieve from in Phase 4,
so every definition is written to be quoted on its own.

## Terms

| Finance term | Meaning in this project | Column / model |
| --- | --- | --- |
| Booking | A customer order, counted on the day it was placed. | `fct_order_lines.booking_date` |
| Bookings (value) | Net value of all order lines placed in a period. | `fin_quarterly_summary.bookings_usd` |
| Recognised revenue | Net value of order lines delivered in a period. Revenue is recognised on delivery, not when the order is placed. | `fct_order_lines.revenue_recognition_date`, `fin_quarterly_summary.recognised_revenue_usd` |
| Backlog | Orders booked on or before the end of a period but not yet delivered. Booked, but not yet revenue. | `fin_quarterly_summary.backlog_usd_at_quarter_end` |
| Gross amount | List price × quantity, before any discount. | `fct_order_lines.gross_amount_usd` |
| Discount | (List price − price actually charged) × quantity. | `fct_order_lines.discount_usd` |
| Net amount | Price actually charged × quantity. This is the top-line value used for bookings and revenue. | `fct_order_lines.net_amount_usd` |
| COGS | Cost of goods sold: unit cost × quantity. | `fct_order_lines.cogs_usd` |
| Gross margin | Net amount − COGS. | `fct_order_lines.gross_margin_usd` |
| Billing currency | The currency the customer was billed in (AUD, CAD, EUR, GBP or USD). | `fct_order_lines.billing_currency` |
| Billed amount | Net amount converted from USD into the billing currency at the USD rate on the order date. | `fct_order_lines.net_amount_billing_ccy` |
| Fiscal year | Runs 1 May to 30 April and is named after the calendar year it ends in. FY2024 = 1 May 2023 to 30 April 2024. | `dim_date.fiscal_year`, `dim_date.fiscal_quarter_label` |

How the measures relate: **gross − discount = net**, and **net − COGS = gross margin**.
Backlog rolls forward: **previous backlog + bookings − recognised revenue = new backlog**.

## Data traps

Each trap is a way a person or an AI can give a confident but wrong answer. Each one
becomes a data quality check or a golden question in later phases.

1. **Money is in USD, even on EUR/GBP/AUD/CAD orders.** `billing_currency` only says how
   the customer was billed; every `*_usd` column is USD. To report what customers were
   billed, use `net_amount_billing_ccy`. Never add billed amounts across currencies.
2. **The fx table holds every currency pair.** The raw table has all 25 combinations of
   5 currencies per day. Joining it without `from_currency = 'USD'` multiplies rows by 5.
   `stg_fx_usd` applies the filter (7,305 rows), and a singular test checks the fact table
   still has exactly one row per source order line.
3. **The first and last quarters are partial.** Orders run from 2021-05-18 to 2024-04-20,
   so FY2022 Q1 is missing about 2.5 weeks and FY2024 Q4 is missing its last 10 days.
   Comparing them with full quarters (for example, year-over-year growth) is misleading.
   FY2024 Q4 also shows revenue above bookings and zero backlog only because the data stops.
4. **There are no returns or cancellations.** Every order line is a completed sale, so
   "net of returns" equals net amount here. Phase 2 adds a planted returns table to test this.
5. **`store_key` 999999 is the online channel**, not a physical store. `dim_store.channel`
   labels it `Online`.
6. **The data is synthetic** (SQLBI Contoso Data Generator V2). Seasonality, margins and
   trends come from the generator, so they say nothing about a real business.

## Reference totals

Verified on Snowflake against the source files.

- Order lines: 7,794 across 3,242 orders
- Customers: 3,165 · Products: 2,517 · Stores: 74 (73 physical + online)
- Net amount: USD 7,305,939.03
- Gross margin: USD 4,097,725.11
- Fiscal quarters covered: 12 (FY2022 Q1 to FY2024 Q4)
- Backlog check: FY2022 Q2 backlog 673 + Q3 bookings 711,062 − Q3 revenue 702,836 = 8,899, which matches the Q3 backlog of 8,898 after rounding each figure

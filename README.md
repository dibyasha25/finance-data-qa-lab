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

## Data quality checks
Each of the 8 qualities of financial data (accuracy, completeness, consistency,
comparability, timeliness, verifiability, reliability, relevance) gets an automated
check. Each check is proven by a defect planted on purpose: the dbt var
`inject_faults` (default `false`) mixes known-bad rows from `seeds/faults/` into staging.

| Fault | Quality | Planted defect |
| --- | --- | --- |
| F1 | Accuracy | Net price above list price |
| F2 | Completeness | Duplicate order line |
| F3 | Completeness | Order for an unknown customer |
| F4 | Consistency | Price in cents, not dollars |
| F5 | Completeness | Order with no lines |

Current result: the clean build passes every test (PASS=96, plus 1 expected
warning that the data is stale). With faults on, exactly 9 tests fail and every
planted fault is caught. Full table and test names are in
[docs/quality_checks.md](docs/quality_checks.md).

How to run:

```
dbt seed
dbt build                                  # clean: PASS=96, WARN=1 (stale-data warning)
dbt run --vars "{inject_faults: true}"
dbt test --vars "{inject_faults: true}"    # faults: PASS=59, WARN=1, ERROR=9 (all expected)
dbt build                                  # back to clean tables
dbt parse; python scripts/check_relevance.py   # relevance: 13 marts, 0 missing
```

`dbt build` is not used for the fault run, because a failing staging test makes it skip
the marts: correct in production, but the fault report needs every test to run.

## Finance metrics (Phase 3)
Four marts built with window functions on top of the checked data. They follow the Phase 2
rules: a partial period never produces a growth figure, and every total reconciles to another model.

| Model | Answers | Key SQL technique |
| --- | --- | --- |
| `fin_quarterly_growth` | How fast is net revenue growing, compared with the previous quarter (QoQ) and the same quarter last year (YoY)? | `LAG(x, 1)` and `LAG(x, 4)`; NULL when either quarter is partial |
| `fin_monthly_revenue` | What is net revenue so far this fiscal year, and what is the 3-month trend? | `SUM() OVER (PARTITION BY fiscal_year ...)` running total; `ROWS BETWEEN 2 PRECEDING AND CURRENT ROW` moving average; a full outer join keeps a month that has only returns |
| `fin_store_rankings` | Which shops earn the most in their country and overall, each fiscal year? | `RANK() OVER (PARTITION BY fiscal_year, channel, country ...)`; the online store is not ranked; `QUALIFY` in `analyses/top3_stores_per_country.sql` |
| `sec_revenue_quarterly` | What quarterly revenue did a real company (Salesforce) file with the SEC, as a benchmark? | `ROW_NUMBER()` keeps the latest filing per period (in `stg_sec_revenue`); Q4 = annual total minus Q1-Q3 where no Q4 is filed |

The rules behind each metric (what counts as partial, how fiscal years are named) are in
[docs/finance_mapping.md](docs/finance_mapping.md).

How to refresh the SEC seed (the SEC requires a User-Agent that says who is asking):

```
$env:SEC_USER_AGENT = "<app name> <contact email>"
python scripts/fetch_sec_revenue.py --discover
python scripts/fetch_sec_revenue.py --concepts RevenueFromContractWithCustomerExcludingAssessedTax --out seeds/sec/salesforce_revenue_facts.csv
```

`--discover` lists the revenue tags in the filings. The download is cached in `_reference/sec/`
(git-ignored), so add `--refresh` to pick up a new filing, then run `dbt build`.

## Progress
- [x] **Phase 1: data model** (v0.1-phase1)
  - Snowflake: warehouse, stage, file format and 7 raw tables loaded with `COPY INTO` + `INFER_SCHEMA`
  - Security: dedicated dbt service user with key-pair auth and a least-privilege role
  - dbt: 7 staging views, a fiscal date dimension (May–April), a star schema
    (`fct_order_lines` + customer, product, store and date dimensions) and a quarterly
    bookings / recognised revenue / backlog summary
  - Quality: 27 dbt tests (unique, not_null, relationships, accepted_values, row-count
    reconciliation), all passing; totals reconcile to source to the cent
- [x] **Phase 2: data quality checks** (v0.2-phase2)
  - All 8 qualities checked: accuracy, completeness, consistency, comparability, timeliness,
    verifiability, reliability, relevance
  - Fault injection: the `inject_faults` var mixes 5 planted defects (F1-F5) into staging; with it
    on, exactly 9 tests fail and every defect is caught
  - Clean build at v0.2: PASS=65 with 1 expected stale-data warning (the data ends 2024-04-20)
  - Relevance: every mart states its owner, the decision it serves and its grain, enforced by
    `scripts/check_relevance.py`
- [x] **Phase 3: finance metrics** (v0.3-phase3)
  - Growth (QoQ/YoY), fiscal-year-to-date and moving average, store rankings, Salesforce quarterly revenue from SEC filings
- [ ] Phase 4: AI assistant + golden-question evaluation (not started)
- [ ] Phase 5: ARR / churn metrics, CI (not started)

## Project structure
- `scripts/load_snowflake.sql`: Snowflake setup and load
- `scripts/check_relevance.py`: fails if a mart lacks a description, owner, decision or grain
- `scripts/fetch_sec_revenue.py`: downloads Salesforce revenue facts from the SEC and writes the seed
- `models/staging/`: one cleaned view per raw table, plus `stg_returns` and `stg_sec_revenue`
  (SEC revenue facts: latest filing per period, fiscal year and quarter from the period end)
- `models/marts/`: star schema (`fct_order_lines`, `fct_returns` and the dimensions), the
  finance summary, and the `data_freshness` and `recon_monthly_net` checks; the Phase 3 metrics
  `fin_quarterly_growth`, `fin_monthly_revenue`, `fin_store_rankings` and `sec_revenue_quarterly`;
  tests and owner / decision / grain meta in `_marts.yml`
- `analyses/`: `top3_stores_per_country.sql`, a `QUALIFY` example (compiled by dbt, not built)
- `seeds/faults/`: planted fault rows, mixed into staging only when `inject_faults` is true
- `seeds/returns.csv`: planted returns (the source data has none)
- `seeds/audit/`: recorded file loads (`load_audit`) and documented reconciliation differences (`known_gaps`)
- `seeds/sec/`: Salesforce revenue facts exported from the SEC (`salesforce_revenue_facts.csv`)
- `tests/`: singular tests for accuracy, completeness, consistency, comparability, timeliness,
  verifiability and reliability, plus checks on the Phase 3 metrics (growth, running totals,
  rankings, SEC quarters)
- `docs/quality_checks.md`: final quality report, each planted fault and the test that catches it, how to run the fault check
- `docs/finance_mapping.md`: finance terms, data traps, Phase 3 metric rules, reference totals
- `docs/learning_notes.md`: concepts used in each step
- [`docs/local_setup.md`](docs/local_setup.md): per-terminal PowerShell setup (venv, profiles folder, key passphrase) and common connection errors

## Topics
dbt · snowflake · analytics-engineering · data-quality · financial-data · llm-evaluation · sql · star-schema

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

Current result: the clean build passes every test (PASS=65, plus 1 expected
warning that the data is stale). With faults on, exactly 9 tests fail and every
planted fault is caught. Full table and test names are in
[docs/quality_checks.md](docs/quality_checks.md).

How to run:

```
dbt seed
dbt build                                  # clean: PASS=65, WARN=1 (stale-data warning)
dbt run --vars "{inject_faults: true}"
dbt test --vars "{inject_faults: true}"    # faults: PASS=34, WARN=1, ERROR=9 (all expected)
dbt build                                  # back to clean tables
dbt parse; python scripts/check_relevance.py   # relevance: 9 marts, 0 missing
```

`dbt build` is not used for the fault run, because a failing staging test makes it skip
the marts: correct in production, but the fault report needs every test to run.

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
  - Clean build: PASS=65 with 1 expected stale-data warning (the data ends 2024-04-20)
  - Relevance: every mart states its owner, the decision it serves and its grain, enforced by
    `scripts/check_relevance.py`
- [ ] Phase 3: finance metrics (YoY, running totals, rankings) + SEC revenue track (not started)
- [ ] Phase 4: AI assistant + golden-question evaluation (not started)
- [ ] Phase 5: ARR / churn metrics, CI (not started)

## Project structure
- `scripts/load_snowflake.sql`: Snowflake setup and load
- `scripts/check_relevance.py`: fails if a mart lacks a description, owner, decision or grain
- `models/staging/`: one cleaned view per raw table, plus `stg_returns`
- `models/marts/`: star schema (`fct_order_lines`, `fct_returns` and the dimensions), the
  finance summary, and the `data_freshness` and `recon_monthly_net` checks; tests and
  owner / decision / grain meta in `_marts.yml`
- `seeds/faults/`: planted fault rows, mixed into staging only when `inject_faults` is true
- `seeds/returns.csv`: planted returns (the source data has none)
- `seeds/audit/`: recorded file loads (`load_audit`) and documented reconciliation differences (`known_gaps`)
- `tests/`: singular tests for accuracy, completeness, consistency, comparability, timeliness,
  verifiability and reliability
- `docs/quality_checks.md`: final quality report, each planted fault and the test that catches it, how to run the fault check
- `docs/finance_mapping.md`: finance terms, data traps, reference totals
- `docs/learning_notes.md`: concepts used in each step
- [`docs/local_setup.md`](docs/local_setup.md): per-terminal PowerShell setup (venv, profiles folder, key passphrase) and common connection errors

## Topics
dbt · snowflake · analytics-engineering · data-quality · financial-data · llm-evaluation · sql · star-schema

# Data quality checks

Each check is proven by a planted defect. `dbt build` = clean data (all pass, plus one expected stale-data warning).
`dbt build --vars "{inject_faults: true}"` = planted defects mixed in (expected failures below).

## Final report: all 8 qualities

| Quality | Checks | Clean data | With faults |
| --- | --- | --- | --- |
| Accuracy | assert_net_not_above_gross, assert_returned_qty_le_sold_qty | PASS | F1 caught |
| Completeness | unique order_line_id, relationships to the dimensions, assert_every_order_has_lines, assert_all_returns_matched | PASS | F2, F3, F5 caught |
| Consistency | assert_price_in_dollars, assert_quantity_and_discount_in_range, accepted_values (currency, channel, fiscal quarter) | PASS | F4 caught (F1 also trips the discount check) |
| Comparability | assert_partial_periods_expected | PASS | PASS (not targeted) |
| Timeliness | assert_data_is_fresh (warn), dbt source freshness on orders | WARN, ERROR STALE (expected) | same (not targeted) |
| Verifiability | assert_fct_row_count_matches_source, assert_recon_matches_source | PASS | both catch the extra rows |
| Reliability | assert_staging_matches_load_audit | PASS | caught: extra rows in staging |
| Relevance | scripts/check_relevance.py | PASS (13 marts) | PASS (not targeted) |

**Clean run** (`dbt build`): PASS=96, WARN=1 (97 in total). The warning is the stale-data check: the data ends
2024-04-20, so it is expected. `dbt source freshness` reports ERROR STALE for the same reason.

**Fault run** (`dbt run` then `dbt test` with `inject_faults: true`): PASS=59, WARN=1, ERROR=9 (69 tests).
The 9 errors are exactly the expected ones:

- F1: assert_net_not_above_gross, assert_quantity_and_discount_in_range
- F2: unique_fct_order_lines_order_line_id
- F3: relationships customer_key → dim_customer
- F4: assert_price_in_dollars
- F5: assert_every_order_has_lines
- Extra rows (all faults): assert_fct_row_count_matches_source, assert_recon_matches_source, assert_staging_matches_load_audit

Every planted fault is caught and no other test fails. `dbt build` counts models, seeds and tests,
while `dbt test` counts tests only, so the two PASS numbers are not comparable.

## Planted faults

| Fault | Quality | Planted defect | Caught by | Result with faults |
| --- | --- | --- | --- | --- |
| F1 | Accuracy | Net price above list price | assert_net_not_above_gross, assert_quantity_and_discount_in_range | FAIL (expected) |
| F2 | Completeness | Duplicate order line | unique_fct_order_lines_order_line_id | FAIL (expected) |
| F3 | Completeness | Order for an unknown customer | relationships: customer_key → dim_customer | FAIL (expected) |
| F4 | Consistency | Price in cents, not dollars | assert_price_in_dollars | FAIL (expected) |
| F5 | Completeness | Order with no lines | assert_every_order_has_lines | FAIL (expected) |
| all | Verifiability | Extra rows not in source | assert_fct_row_count_matches_source, assert_recon_matches_source, assert_staging_matches_load_audit | FAIL (expected) |

## Real-data checks (no planted fault)

| Quality | Check | Result on clean data |
| --- | --- | --- |
| Comparability | assert_partial_periods_expected: only FY2022 Q1 and FY2024 Q4 are partial | PASS |
| Timeliness | assert_data_is_fresh (warn) and dbt source freshness on orders | WARN from assert_data_is_fresh; ERROR STALE from dbt source freshness (expected: data ends 2024-04-20, past the 30-day error limit) |
| Verifiability | assert_recon_matches_source: monthly net in the mart equals RAW (36 months, diff 0) | PASS |
| Reliability | assert_staging_matches_load_audit: RAW and staging counts equal the audited file loads | PASS |
| Relevance | scripts/check_relevance.py: every mart has a description, owner, decision and grain | PASS (13 marts) |

## How to run the fault check
`dbt build` skips everything downstream of a failing test. assert_every_order_has_lines
tests staging, so with faults on it would stop the marts from building. That is the right
behaviour in production, because bad staging data never reaches the marts. For the fault
report, build and test separately so every check runs:

```
dbt seed
dbt run --vars "{inject_faults: true}"
dbt test --vars "{inject_faults: true}"   # expect PASS=59, WARN=1, ERROR=9
dbt build                                 # back to clean, expect PASS=96, WARN=1
dbt parse; python scripts/check_relevance.py   # expect: 13 marts, 0 missing
```

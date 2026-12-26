# Data quality checks

Each check is proven by a planted defect. `dbt build` = clean data (all pass).
`dbt build --vars "{inject_faults: true}"` = planted defects mixed in (expected failures below).

| Fault | Quality | Planted defect | Caught by | Result with faults |
| --- | --- | --- | --- | --- |
| F1 | Accuracy | Net price above list price | assert_net_not_above_gross | FAIL (expected) |
| F2 | Completeness | Duplicate order line | unique_fct_order_lines_order_line_id | FAIL ✓ |
| F3 | Completeness | Order for an unknown customer | relationships: customer_key → dim_customer | FAIL ✓ |
| F4 | Consistency | Price in cents, not dollars | (Step 3) | not caught yet |

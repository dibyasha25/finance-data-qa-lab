# Learning notes

Concepts used in each step, in my own words, so I can explain them in an interview.

## Step 2: Loading data into Snowflake

- **Stage:** a landing area for files inside Snowflake, before they become tables. This project uses an internal stage (`CONTOSO_STAGE`), so the files live in Snowflake's own storage.
- **File format:** tells Snowflake how to read the files (here: Parquet).
- **INFER_SCHEMA:** reads the column names and types from the files themselves, so I don't type out every `CREATE TABLE` column. Combined with `CREATE TABLE ... USING TEMPLATE`, it builds each table straight from its file.
- **COPY INTO:** the bulk load from the stage into a table. `MATCH_BY_COLUMN_NAME` maps file columns to table columns by name, not position.
- **Why IGNORE_CASE:** Snowflake stores unquoted names in uppercase. Lowercase names from the file would otherwise need quotes in every query.
- **Warehouse:** the compute that runs queries and loads, separate from storage. X-Small with a 60-second auto-suspend keeps credit use low.
- **COMMENT and TAG:** a comment is a description on an object; a tag is a reusable governance label (here `DATA_LAYER = raw`) that can be searched and reported on across objects.

Check: 7 tables loaded, row counts match the source (ORDERS 3,242; ORDERROWS 7,794; CUSTOMER 3,165; PRODUCT 2,517; STORE 74; FX 36,525; CALENDAR 1,461).

## Step 3: Connecting dbt to Snowflake

**How dbt logs in:** a dedicated service user, a key pair, and a least-privilege role.

- **Service user (`DBT_USER`, `TYPE = SERVICE`):** a machine user for tools, separate from my own login. It has no password and can't use Snowsight's human sign-in; it authenticates only with its key. Default role `TRANSFORMER`, default warehouse `FIN_QA_WH`.
- **Key-pair authentication:** two matching files. The private key (`rsa_key.p8`, encrypted with a passphrase) stays on my machine, outside the repo. The public key is registered on the user in Snowflake. dbt signs each login with the private key and Snowflake checks it against the public key, so no password is stored or sent. Snowflake shows a fingerprint (`RSA_PUBLIC_KEY_FP = SHA256:...`) to confirm which key is registered.
- **Least-privilege role (`TRANSFORMER`):** dbt gets only what it needs:

  | Privilege | On | Why |
  | --- | --- | --- |
  | USAGE | warehouse FIN_QA_WH | run queries |
  | USAGE, CREATE SCHEMA | database FIN_QA | build its own staging and marts schemas |
  | USAGE | schema FIN_QA.RAW | see the raw schema |
  | SELECT | all tables in FIN_QA.RAW | read the raw data |
  | SELECT (future grant) | future tables in FIN_QA.RAW | read tables added later without re-granting |

  It can't change or drop the raw data, or touch anything outside FIN_QA.
- **profiles.yml:** dbt's connection settings (account, user, role, warehouse, database, schema, key path). It lives outside the repo; the passphrase comes from an environment variable, never a file. The repo has `profiles.example.yml` with placeholders.
- **Account identifier:** `orgname-accountname` (not the short account locator).
- **Gotchas I hit:**
  - Snowflake uppercases unquoted names, and a user's login name can differ from its object name, so `ALTER USER` failed on my own user. A dedicated service user avoided that.
  - On Windows, copying a public key can carry hidden `\r` characters, which Snowflake rejects as "Invalid Public key". Building the SQL with `tr -d '\r\n '` fixed it.
  - `CURRENT_USER()` can't be used directly inside `GRANT`; a session variable with `IDENTIFIER($var)` works.

Check: `DESC USER DBT_USER` shows `TYPE = SERVICE`, `HAS_KEYPAIR = true` and a `SHA256:` fingerprint; `SHOW GRANTS TO ROLE TRANSFORMER` lists the privileges above; `dbt debug` passes.

## Step 4: Staging models

- **Staging layer:** one thin, cleaned view per raw table. It only renames columns, sets types and does essential filtering, with no business logic. Every later model reads from staging, never from raw, so if a raw column changes I fix it in one place.
- **`source()`:** points at a raw table declared in `_sources.yml` (`{{ source('contoso', 'orders') }}`). dbt uses it to draw lineage from raw data to the final models.
- **Views vs tables:** staging models are views. A view stores only the query, so it costs no storage and always shows the current raw data. dbt put them in `DEV_STAGING` (profile schema `DEV` + folder schema `staging`).
- **Casting keys:** the raw keys came in as decimals from Parquet, so I cast them to integers so joins match cleanly.
- **Filtering fx to USD:** the raw fx table holds every currency pair. Keeping only `from_currency = 'USD'` gives one rate per day per currency (7,305 rows instead of 36,525) and stops later joins from multiplying rows.
- **Blank vs NULL:** `coalesce(nullif(trim(status), ''), 'Trading')` treats empty strings and NULLs the same way. Read inside-out: trim spaces, turn an empty string into NULL, replace NULL with a default.

Check: `dbt run --select staging` → 7 of 7 OK; `stg_fx_usd` = 7,305 rows; store statuses Trading 59, Closed 8, Restructured 7 (74 total, no blanks).

## Step 5: Date dimension with a fiscal calendar

- **Why a date dimension:** finance reports by fiscal periods, not calendar ones. One table holding both calendars means any model can group by either just by joining on the date.
- **Fiscal year:** runs May to April and is named after the year it ends in, so FY2024 = 1 May 2023 to 30 April 2024. 30 April 2023 and 1 May 2023 are one day apart but in different fiscal years, which is why every finance number has to say which calendar it uses.
- **The month shift:** `mod(calendar_month - 5 + 12, 12) + 1` turns May into fiscal month 1 and April into fiscal month 12. Quarter = `floor((fiscal_month - 1) / 3) + 1`.
- **`ref()`:** points at another dbt model (here `stg_calendar`). dbt reads every `ref()` to work out the build order.
- **`var()`:** reads `fiscal_year_start_month` from `dbt_project.yml`, so the fiscal year start is one setting rather than a number buried in SQL.
- **Jinja (`{% set %}`, `{{ }}`):** dbt's templating language. It runs before the SQL is sent to Snowflake and fills in values like `ref()` and `var()`.
- **Marts are tables:** marts are queried often, so they are stored as tables in `DEV_MARTS`.

Check: 1,461 rows; 2023-04-30 = FY2023 Q4, 2023-05-01 = FY2024 Q1, 2024-01-15 = FY2024 Q3.

## Step 6: Star schema

- **Star schema:** one fact table in the middle holding events and their numbers, surrounded by dimension tables that describe who, what, where and when. Here: `fct_order_lines` with `dim_customer`, `dim_product`, `dim_store` and `dim_date`.
- **Fact vs dimension:** facts are measurable events (an order line and its amounts); dimensions are descriptive attributes used to filter and group (customer country, product category, fiscal quarter).
- **Grain:** what one row of a table represents. The fact table's grain is one order line (order_key + line_number). Stating the grain prevents double counting, and I combined the two-column key into one `order_line_id`.
- **CTEs:** `with ... as (...)` blocks name each input, so the final query reads top to bottom.
- **Inner vs left join:** `join orders` is an inner join because every line must belong to an order. `left join fx` keeps a line even if its rate were missing, and a test then proves no rate is missing.
- **Finance measures:** gross = list price × quantity; discount = (list − net) × quantity; net = net price × quantity; COGS = unit cost × quantity; gross margin = net − COGS.
- **Currency:** all `*_usd` columns are USD. `net_amount_billing_ccy` converts net into the customer's billing currency at the USD rate on the order date.

Check: 7,794 lines and 7,794 distinct `order_line_id`s; net USD 7,305,939.03 and gross margin USD 4,097,725.11, both equal to the source; 0 missing fx rates. Matching totals prove the joins neither dropped nor duplicated rows.

## Step 7: Data tests

- **Why tests:** they turn checks I did by eye into rules dbt reruns every time. A failing test means something changed or broke.
- **The four generic tests:**
  - `unique`: no duplicate keys (e.g. `order_line_id`).
  - `not_null`: no missing values.
  - `relationships`: every key in the fact table exists in its dimension, meaning no orphans. This is the Completeness check.
  - `accepted_values`: only allowed values appear (currencies, fiscal quarters 1–4, channel Online/Physical).
- **Singular test:** my own SQL in `tests/` that fails if it returns any rows. `assert_fct_row_count_matches_source` checks the fact table has exactly one row per source order line.
- **`dbt build` vs `dbt run`:** `run` only builds models; `build` builds models and runs their tests in dependency order. If a model's test fails, models downstream of it are skipped. `build` is what CI runs.
- **Where tests live:** in `_marts.yml`, next to each model's description, so the docs and the rules sit together.

Check: `dbt build` → PASS=37 (12 models, 25 tests), 0 errors.

## Step 8: Quarterly finance summary

- **Bookings:** net value of orders placed in the quarter (by booking date).
- **Recognised revenue:** net value of orders delivered in the quarter (by delivery date). Revenue is recognised when the product is delivered, not when it is ordered.
- **Backlog:** orders booked on or before quarter end but delivered after it. Booked, but not yet revenue.
- **Roll-forward check:** previous backlog + bookings − recognised revenue = new backlog. FY2022 Q2 → Q3: 673 + 711,062 − 702,836 = 8,899, matching Q3's 8,898 after rounding. This is a reconciliation that proves the three measures agree with each other.
- **Conditional aggregation:** `sum(case when <date in quarter> then amount else 0 end)` lets the same order line count toward different measures depending on its dates.
- **Partial periods:** FY2022 Q1 starts on 18 May and FY2024 Q4 stops on 20 April. FY2024 Q4 shows revenue above bookings and zero backlog only because the data ends, a trap for anyone comparing quarters.
- **Finance docs:** `docs/finance_mapping.md` holds every term with its column, the data traps, and the reference totals. The AI assistant will use it in Phase 4.

Check: `dbt build` → PASS=40 (13 models, 27 tests); 12 fiscal quarters, FY2022 Q1 to FY2024 Q4.

## Phase 2: data quality checks

Idea: each of the 8 qualities of financial data gets an automated dbt check, and each check is
proven by a defect planted on purpose. The dbt var `inject_faults` (default false) mixes known-bad
rows from `seeds/faults/` into staging. Clean data must pass; with faults on, exactly the expected tests must fail.

### Step 1: fault-injection switch

| What it adds | Why |
| --- | --- |
| `inject_faults` var in dbt_project.yml | One switch turns the planted defects on or off |
| `seeds/faults/fault_orders.csv`, `fault_order_lines.csv` (schema DEV_FAULTS) | Bad rows, each labelled with a fault_id and the quality it targets |
| `{% if var('inject_faults') %} union all ...` in stg_orders and stg_order_lines | The bad rows enter at staging, like real bad data would |

Result: clean PASS=42. Faults: 3 errors (unique, relationships to customer, row count). Proof that existing tests already catch F2 and F3.
Learned: a test that never fails proves nothing; planting a defect is how you prove the test works.

### Step 2: accuracy (returns)

| What it adds | Why |
| --- | --- |
| `seeds/returns.csv` (8 returns), stg_returns, fct_returns | The source has no returns, so revenue would be overstated if returns existed |
| returns_usd and net_revenue_after_returns_usd in fin_quarterly_summary | Net revenue must be net of returns |
| assert_net_not_above_gross | Catches F1 (net price above list price) |
| assert_returned_qty_le_sold_qty, assert_all_returns_matched | You can't return more than you sold, and no return may silently drop out of an inner join |

Result: clean PASS=52, total returns 1,987.22. Faults: 4 errors.
Learned: an inner join can drop rows without any error, so add a test that every row survived.

### Step 3: completeness + consistency

| What it adds | Why |
| --- | --- |
| assert_price_in_dollars (list price 0.5x-2x catalogue price) | Catches F4, a price in cents instead of dollars |
| assert_quantity_and_discount_in_range (qty 1-100, discount 0-50%) | Valid-value check; also catches F1 (negative discount) |
| assert_every_order_has_lines | Catches F5, an order with no lines, which never reaches the fact table |

Result: clean PASS=55. Faults: 7 errors.
Learned: `dbt build` skips everything downstream of a failing test. A test on staging therefore
stops the marts from building, which is right in production. For the fault report, run `dbt run`
then `dbt test` so every check runs.

### Step 4: comparability + timeliness

| What it adds | Why |
| --- | --- |
| days_in_quarter, days_with_data, is_partial_period in fin_quarterly_summary | A 75-day quarter can't be compared with a 92-day one |
| assert_partial_periods_expected | Only FY2022 Q1 (75 of 92 days) and FY2024 Q4 (80 of 90) may be partial |
| Source freshness on orders (warn 1 day, error 30 days) | Flags data that stopped arriving |
| data_freshness model + assert_data_is_fresh (warn) and the as_of_date var | Shows how stale the data is compared with a chosen date |

Result: clean PASS=58, WARN=1. Source freshness: ERROR STALE (data ends 2024-04-20). With as_of_date 2024-04-21 the freshness check passes. Faults: 7 errors, 1 warning.
Learned: severity matters. Stale data is a warning for the report but an error for the load
alarm. The as_of_date var proves the check reacts to the date, not just to old data.

### Step 5: verifiability + reliability

| What it adds | Why |
| --- | --- |
| recon_monthly_net (RAW vs fct_order_lines by month) + assert_recon_matches_source | Every reported dollar traces back to the source |
| `seeds/audit/known_gaps.csv` (empty) | Any accepted difference must be written down with a reason |
| `seeds/audit/load_audit.csv` (file, bytes, md5, rows from LIST @CONTOSO_STAGE) + assert_staging_matches_load_audit | What's in Snowflake matches the files that were loaded |
| meta on the contoso source (system, loader, trusted) | The data's origin is recorded in the dbt docs |

Result: clean PASS=65, WARN=1; 36 months, 7,305,939.03 on both sides. Faults: 9 errors, 1 warning.
The recon pinpoints the planted money: 2021-05 +14,271.20 (F1 450 + F2 753.20 + F4 13,068) and 2023-06 +376.60 (F3).
Learned: the recon must read RAW through source(), not staging, or it would compare the faults
with themselves. The md5 can't be re-checked from dbt (DBT_USER has no stage access), so the seed is the recorded evidence.

### Step 6: relevance

| What it adds | Why |
| --- | --- |
| `config: meta:` with owner, decision and grain on all 9 marts in `_marts.yml` | A table nobody can tie to a decision has no reason to exist |
| `scripts/check_relevance.py` (standard library only, reads `target/manifest.json` written by `dbt parse`) | Relevance is a property of the documentation, not of the data, so no data test can check it |
| Fails on an empty description or a missing owner, decision or grain, and also when it finds no marts | A wrong manifest path can't pass silently |

Result: clean PASS=65, WARN=1 (unchanged; meta adds no tests). check_relevance.py: 9 marts, 0 missing (exit 0). With the fct_returns decision removed: 1 missing (exit 1).
Learned: a dbt test can only check rows, so a rule about how models are described needs a script over the manifest.
In dbt 1.12 `meta` goes under `config:`, and the manifest exposes it in both `config.meta` and `meta`.
On Windows the manifest stores paths with backslashes, so the script normalises them before matching `models/marts/`.

## Phase 3: finance metrics and SEC revenue

Idea: build the finance metrics with window functions on top of the checked data, then add a real
company's filed revenue (Salesforce, from SEC filings) as a benchmark. Every metric follows the
Phase 2 rules: a partial period never produces growth, and every total reconciles to another model.

### Step 1: growth (QoQ and YoY)

| What it adds | Why |
| --- | --- |
| `fin_quarterly_growth`: net revenue, QoQ and YoY growth per quarter | Growth is the first thing asked of a quarterly series |
| `LAG(net_revenue, 1)` and `LAG(net_revenue, 4)` | The previous quarter and the same quarter last year, without a self-join |
| The partial flag lagged the same way | A growth figure is only fair when both quarters are complete |
| assert_growth_skips_partial_periods | No growth on a partial quarter, and exactly 9 QoQ and 6 YoY values |

Result: 9 QoQ and 6 YoY values; YoY runs from +98.97% (FY2023 Q2) down to -39.16% (FY2024 Q2).
Learned: `LAG(x, 4)` means "same quarter last year" only when no quarter is missing from the series.
Lag the partial flag too, so the rule applies to the quarter being compared with, not only the current one.

### Step 2: running totals

| What it adds | Why |
| --- | --- |
| `fin_monthly_revenue`: recognised revenue, returns and net revenue per month | The months must add up to the quarters |
| `SUM() OVER (PARTITION BY fiscal_year ORDER BY month ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)` | Fiscal-year-to-date total that restarts each May |
| `AVG() OVER (ORDER BY month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW)`, NULL if the window is short or partial | A 3-month moving average that never mixes in a partial month |
| Full outer join of revenue and returns by month | A month that has only returns is kept |
| assert_fytd_matches_fiscal_year_total, assert_monthly_rolls_up_to_quarterly | The last FYTD equals the year's total, and the months equal `fin_quarterly_summary` |

Result: 36 months and 32 moving-average values (NULL for May to July 2021 and April 2024). FYTD in April: FY2022 2,016,493.43 / FY2023 3,212,342.31 / FY2024 2,075,116.07.
Learned: `PARTITION BY` restarts the running total. The window frame (`UNBOUNDED PRECEDING` vs `2 PRECEDING`)
decides whether the result is a running total or a moving average. A full outer join keeps a month that has only returns.

### Step 3: rankings

| What it adds | Why |
| --- | --- |
| `fin_store_rankings`: net revenue per store per fiscal year with rank_in_country, rank_overall and share_of_country_pct | Store performance reviews within a country and overall |
| `RANK() OVER (PARTITION BY fiscal_year, channel, country ORDER BY net_revenue DESC)`, physical stores only | The online store is a channel, not a shop, so it is not ranked against shops |
| assert_store_rankings_add_up | Store totals per fiscal year equal the monthly totals |
| assert_rankings_valid | Each country table starts at rank 1, never ranks past its store count, and the online store is never ranked |
| `analyses/top3_stores_per_country.sql` with `QUALIFY` | Top 3 per country without a subquery |

Result: the online store's share of net revenue is 44% / 55% / 62% in FY2022 / FY2023 / FY2024.
Learned: `ROW_NUMBER` gives every row a different number even on a tie, `RANK` gives ties the same number and
skips the next (1, 2, 2, 4), and `DENSE_RANK` does not skip (1, 2, 2, 3). Keep `channel` in the partition so the
online store doesn't push the shops' ranks down. `WHERE` runs before window functions and `QUALIFY` after them.

### Step 4: SEC revenue (Salesforce)

| What it adds | Why |
| --- | --- |
| `scripts/fetch_sec_revenue.py` (standard library only, User-Agent from the `SEC_USER_AGENT` env var, JSON cached in git-ignored `_reference/`) | Real filed numbers to benchmark against, with no contact details or large download in the repo |
| `seeds/sec/salesforce_revenue_facts.csv` (133 facts of one revenue tag) | The seed is the recorded evidence, so a dbt run never needs the network |
| `stg_sec_revenue` | Latest filing per period; fiscal year and quarter from `period_end`; quarter, year or year-to-date by period length; restatement flag |
| `sec_revenue_quarterly` | One row per fiscal quarter; Q4 = annual total minus Q1-Q3 where no Q4 is filed; FY2027 flagged incomplete |
| assert_sec_quarters_plausible, assert_sec_quarters_contiguous | Quarters are about 3 months and positive, a derived Q4 is within 0.8x-1.5x of Q3, and there are no gaps or overlaps |

Result: 39 quarters, FY2018 Q1 to FY2027 Q3; annual totals match the 10-Ks (FY2024 34.857B, FY2025 37.895B).
Learned: four traps in SEC data.

- `fy` and `fp` describe the filing, not the period: a 10-Q also shows last year's quarter, so fiscal year and quarter come from `period_end`.
- Year-to-date periods: a 10-Q also reports 6 and 9 month totals, so the period length separates quarter, year and year-to-date.
- Repeated filings: the same period appears in several filings, so keep the latest and flag when the values differ.
- No Q4 in most 10-Ks: a 10-K reports the full year, so Q4 = annual minus Q1-Q3 (older 10-Ks carry a quarterly note, which is used first).

Also the ASC 606 tag switch: the old `Revenues` tag ends in January 2017, so only
`RevenueFromContractWithCustomerExcludingAssessedTax` is used, to keep one revenue definition across all quarters.

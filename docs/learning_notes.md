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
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

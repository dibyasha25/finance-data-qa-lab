-- Load the Contoso parquet files into Snowflake (FIN_QA.RAW).
-- Run in a Snowsight SQL file, one section at a time.
--
-- Section 2 needs the 7 files from data/ uploaded to the stage:
--   Catalog > FIN_QA > RAW > Stages > CONTOSO_STAGE > "Upload Files"
--   (leave the folder path empty)

-- 1. Warehouse, database, schema, file format, stage ---------------------------
CREATE WAREHOUSE IF NOT EXISTS FIN_QA_WH
  WAREHOUSE_SIZE = XSMALL AUTO_SUSPEND = 60 AUTO_RESUME = TRUE;   -- keeps trial credits low
CREATE DATABASE IF NOT EXISTS FIN_QA;
CREATE SCHEMA IF NOT EXISTS FIN_QA.RAW;

USE WAREHOUSE FIN_QA_WH;
USE SCHEMA FIN_QA.RAW;

CREATE FILE FORMAT IF NOT EXISTS FF_PARQUET TYPE = PARQUET;
CREATE STAGE IF NOT EXISTS CONTOSO_STAGE FILE_FORMAT = FF_PARQUET;

-- 2. Upload the files (see the note at the top), then check all 7 are there ----
LIST @CONTOSO_STAGE;

-- 3. Descriptions and tags -------------------------------------------------------
ALTER DATABASE FIN_QA SET COMMENT = 'Finance data QA lab: Contoso sales modelled as bookings, revenue, backlog and margin.';
ALTER SCHEMA FIN_QA.RAW SET COMMENT = 'Raw layer: Contoso V2 parquet files loaded as-is, no transformations.';
ALTER STAGE FIN_QA.RAW.CONTOSO_STAGE SET COMMENT = 'Internal stage holding the 7 Contoso parquet files (orders, orderrows, customer, product, store, fx, calendar).';
ALTER WAREHOUSE FIN_QA_WH SET COMMENT = 'X-Small, 60 s auto-suspend, for the finance QA lab.';

-- A tag is a reusable governance label; this one records the data layer.
CREATE TAG IF NOT EXISTS FIN_QA.PUBLIC.DATA_LAYER
  ALLOWED_VALUES 'raw', 'staging', 'marts'
  COMMENT = 'Medallion-style layer of the object';
ALTER SCHEMA FIN_QA.RAW SET TAG FIN_QA.PUBLIC.DATA_LAYER = 'raw';
ALTER STAGE FIN_QA.RAW.CONTOSO_STAGE SET TAG FIN_QA.PUBLIC.DATA_LAYER = 'raw';

-- 4. Create each table from the file's own schema, then copy the rows in -------
-- IGNORE_CASE => TRUE makes column names UPPERCASE. Without it Snowflake keeps
-- them lowercase and quoted, and every unquoted query in dbt would fail.
CREATE OR REPLACE PROCEDURE LOAD_PARQUET(TBL STRING)
RETURNS STRING
LANGUAGE SQL
AS
$$
BEGIN
  EXECUTE IMMEDIATE
    'CREATE OR REPLACE TABLE ' || TBL || ' USING TEMPLATE (
       SELECT ARRAY_AGG(OBJECT_CONSTRUCT(*)) FROM TABLE(INFER_SCHEMA(
         LOCATION => ''@CONTOSO_STAGE/' || LOWER(TBL) || '.parquet'',
         FILE_FORMAT => ''FF_PARQUET'',
         IGNORE_CASE => TRUE)))';
  EXECUTE IMMEDIATE
    'COPY INTO ' || TBL || ' FROM @CONTOSO_STAGE/' || LOWER(TBL) || '.parquet
       FILE_FORMAT = (FORMAT_NAME = ''FF_PARQUET'')
       MATCH_BY_COLUMN_NAME = CASE_INSENSITIVE';
  RETURN TBL || ' loaded';
END;
$$;

CALL LOAD_PARQUET('ORDERS');
CALL LOAD_PARQUET('ORDERROWS');
CALL LOAD_PARQUET('CUSTOMER');
CALL LOAD_PARQUET('PRODUCT');
CALL LOAD_PARQUET('STORE');
CALL LOAD_PARQUET('FX');
CALL LOAD_PARQUET('CALENDAR');

-- 5. Check row counts ---------------------------------------------------------
-- Expected (verified 2026-12-24): ORDERS 3242, ORDERROWS 7794, CUSTOMER 3165,
-- PRODUCT 2517, STORE 74, FX 36525, CALENDAR 1461
SELECT 'ORDERS' t, COUNT(*) n FROM ORDERS UNION ALL
SELECT 'ORDERROWS', COUNT(*) FROM ORDERROWS UNION ALL
SELECT 'CUSTOMER',  COUNT(*) FROM CUSTOMER UNION ALL
SELECT 'PRODUCT',   COUNT(*) FROM PRODUCT UNION ALL
SELECT 'STORE',     COUNT(*) FROM STORE UNION ALL
SELECT 'FX',        COUNT(*) FROM FX UNION ALL
SELECT 'CALENDAR',  COUNT(*) FROM CALENDAR;

-- 6. dbt service user and least-privilege role -----------------------------
USE ROLE ACCOUNTADMIN;
CREATE USER IF NOT EXISTS DBT_USER
  TYPE = SERVICE
  DEFAULT_ROLE = TRANSFORMER
  DEFAULT_WAREHOUSE = FIN_QA_WH
  COMMENT = 'Service user for dbt in the finance QA lab';
-- Register the public key (never commit the key itself):
-- ALTER USER DBT_USER SET RSA_PUBLIC_KEY = '<public key>';
CREATE ROLE IF NOT EXISTS TRANSFORMER;
GRANT ROLE TRANSFORMER TO USER DBT_USER;
GRANT USAGE ON WAREHOUSE FIN_QA_WH TO ROLE TRANSFORMER;
GRANT USAGE, CREATE SCHEMA ON DATABASE FIN_QA TO ROLE TRANSFORMER;
GRANT USAGE ON SCHEMA FIN_QA.RAW TO ROLE TRANSFORMER;
GRANT SELECT ON ALL TABLES IN SCHEMA FIN_QA.RAW TO ROLE TRANSFORMER;
GRANT SELECT ON FUTURE TABLES IN SCHEMA FIN_QA.RAW TO ROLE TRANSFORMER;

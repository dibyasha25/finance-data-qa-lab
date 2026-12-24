# Contoso data preview

What each raw table looks like before any modelling: size, columns, and the first 5 rows. Data is synthetic (SQLBI Contoso Data Generator V2, small snapshot). **All money columns are USD.**

## orders (3,242 rows)

One row per customer order. **Finance view:** each order is a *booking*. `order_date` = booking date, `delivery_date` = when revenue is recognised. `currency_code` is the currency the customer was billed in; the amounts elsewhere are still USD.

**Columns:** `order_key` (double), `customer_key` (double), `store_key` (double), `order_date` (date), `delivery_date` (date), `currency_code` (varchar)

| order_key | customer_key | store_key | order_date | delivery_date | currency_code |
|---|---|---|---|---|---|
| 233000 | 1855811 | 585 | 2021-05-18 | 2021-05-18 | USD |
| 233100 | 1345436 | 550 | 2021-05-19 | 2021-05-19 | USD |
| 233200 | 926315 | 370 | 2021-05-20 | 2021-05-20 | GBP |
| 233300 | 116391 | 60 | 2021-05-21 | 2021-05-21 | AUD |
| 233400 | 1918280 | 999999 | 2021-05-22 | 2021-05-24 | USD |

## orderrows (7,794 rows)

One row per line on an order (one product per line). Prices are **USD per unit**: `unit_price` = list price, `net_price` = price after discount, `unit_cost` = cost. Line value = `net_price x quantity`.

**Columns:** `order_key` (double), `line_number` (double), `product_key` (double), `quantity` (double), `unit_price` (double), `net_price` (double), `unit_cost` (double)

| order_key | line_number | product_key | quantity | unit_price | net_price | unit_cost |
|---|---|---|---|---|---|---|
| 233000 | 0 | 1483 | 2 | 376.6 | 376.6 | 173.18 |
| 233100 | 0 | 499 | 1 | 148.5 | 130.68 | 75.705 |
| 233100 | 1 | 1512 | 3 | 334.6 | 287.756 | 153.874 |
| 233100 | 2 | 1490 | 3 | 180.6 | 176.988 | 92.078 |
| 233200 | 0 | 2512 | 3 | 181.986 | 172.8867 | 60.298 |

## customer (3,165 rows)

One row per customer (synthetic people). Used for "how many customers" and geography questions.

**Columns:** `customer_key` (double), `geo_area_key` (double), `start_date` (date), `end_date` (date), `continent` (varchar), `gender` (varchar), `title` (varchar), `given_name` (varchar), `middle_initial` (varchar), `surname` (varchar), `street_address` (varchar), `city` (varchar), `state` (varchar), `state_full` (varchar), `zip_code` (varchar), `country` (varchar), `country_full` (varchar), `birthday` (date), `age` (double), `occupation` (varchar), `company` (varchar), `vehicle` (varchar), `latitude` (double), `longitude` (double)

| customer_key | continent | country_full | state_full | city | gender | age | occupation |
|---|---|---|---|---|---|---|---|
| 1855811 | North America | United States | Utah | Murray | female | 28 | School bus driver |
| 1345436 | North America | United States | Kentucky | Cincinnati | female | 57 | Pesticide sprayer |
| 926315 | Europe | United Kingdom | Perth and Kinross | St David'S | male | 31 | School librarian |
| 116391 | Australia | Australia | Western Australia | Yalardy | male | 68 | Public safety dispatcher |
| 1918280 | North America | United States | North Carolina | Gibson | female | 39 | Pilot |

*Showing 8 of 24 columns.*

## product (2,517 rows)

Product catalogue: brand, category, subcategory, catalogue price and cost in USD.

**Columns:** `product_key` (double), `product_code` (varchar), `product_name` (varchar), `manufacturer` (varchar), `brand` (varchar), `color` (varchar), `weight_unit` (varchar), `weight` (double), `cost` (double), `price` (double), `category_key` (double), `category_name` (varchar), `sub_category_key` (double), `sub_category_name` (varchar)

| product_key | product_name | brand | category_name | sub_category_name | price | cost |
|---|---|---|---|---|---|---|
| 1 | Contoso 512MB MP3 Player E51 Silver | Contoso | Audio | MP4&MP3 | 12.99 | 6.62 |
| 2 | Contoso 512MB MP3 Player E51 Blue | Contoso | Audio | MP4&MP3 | 12.99 | 6.62 |
| 3 | Contoso 1G MP3 Player E100 White | Contoso | Audio | MP4&MP3 | 14.52 | 7.4 |
| 4 | Contoso 2G MP3 Player E200 Silver | Contoso | Audio | MP4&MP3 | 21.57 | 11 |
| 5 | Contoso 2G MP3 Player E200 Red | Contoso | Audio | MP4&MP3 | 21.57 | 11 |

*Showing 7 of 14 columns.*

## store (74 rows)

73 physical stores plus `store_key` 999999 = the online channel.

**Columns:** `store_key` (double), `store_code` (double), `geo_area_key` (double), `country_code` (varchar), `country_name` (varchar), `state` (varchar), `open_date` (date), `close_date` (date), `description` (varchar), `square_meters` (double), `status` (varchar)

| store_key | store_code | country_name | state | open_date | close_date | status |
|---|---|---|---|---|---|---|
| 10 | 1 | Australia | Australian Capital Territory | 2008-01-01 |  |  |
| 20 | 2 | Australia | Northern Territory | 2008-01-12 | 2016-07-07 | Closed |
| 30 | 3 | Australia | South Australia | 2012-01-07 | 2015-08-08 | Restructured |
| 35 | 3 | Australia | South Australia | 2015-12-08 |  |  |
| 40 | 4 | Australia | Tasmania | 2010-01-01 |  |  |

*Showing 7 of 11 columns.*

## fx (36,525 rows)

Daily exchange rates for every pair of AUD, CAD, EUR, GBP, USD. Only the `from_currency = USD` rows are needed; joining all of them multiplies rows by 5. (Sample below shows USD rows.)

**Columns:** `date` (date), `from_currency` (varchar), `to_currency` (varchar), `exchange` (double)

| date | from_currency | to_currency | exchange |
|---|---|---|---|
| 2021-01-01 | USD | AUD | 1.2954 |
| 2021-01-01 | USD | CAD | 1.274 |
| 2021-01-01 | USD | EUR | 0.8149 |
| 2021-01-01 | USD | GBP | 0.7327 |
| 2021-01-01 | USD | USD | 1 |

## calendar (1,461 rows)

One row per day, 2021-01-01 to 2024-12-31. Calendar year only; the fiscal year is added in `dim_date`.

**Columns:** `date` (date), `date_key` (double), `year` (double), `year_quarter` (varchar), `year_quarter_number` (double), `quarter` (varchar), `year_month` (varchar), `year_month_short` (varchar), `year_month_number` (double), `month` (varchar), `month_short` (varchar), `month_number` (double), `day_of_week` (varchar), `day_of_week_short` (varchar), `day_of_week_number` (double), `working_day` (double), `working_day_number` (double)

| date | year | quarter | month | day_of_week | working_day |
|---|---|---|---|---|---|
| 2021-01-01 | 2021 | Q1 | January | Friday | 0 |
| 2021-01-02 | 2021 | Q1 | January | Saturday | 0 |
| 2021-01-03 | 2021 | Q1 | January | Sunday | 0 |
| 2021-01-04 | 2021 | Q1 | January | Monday | 1 |
| 2021-01-05 | 2021 | Q1 | January | Tuesday | 1 |

*Showing 6 of 17 columns.*

## Quick profile

- Order dates: 2021-05-18 to 2024-04-20 (first and last months are partial)
- Orders by billing currency: USD 1,683, EUR 723, CAD 356, GBP 278, AUD 202
- Online orders (store 999999): 1,743 of 3,242
- Delivery lag: 0 to 8 days
- Lines with a discount: 60.6%
- Net value of all lines: USD 7,305,939.03
- Returns or cancellations: none in the data

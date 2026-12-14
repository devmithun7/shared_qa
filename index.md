---
layout: default
title: QA framework checks mapped to dbt tests
---

# QA framework checks mapped to dbt tests

This page lists all 23 checks in the QA framework, and the dbt test that does the same job for each one.

* **dbt_expectations** is the main library, so the YAML below uses it.
* **dbt_utils** is listed next to it wherever it has a matching test.
* **shared_qa** custom tests are used only where neither library has one.

All the YAML on this page was run on sample tables in DuckDB, with dbt 1.10 and 1.11. Each table had problems planted in it, to check that every test fails when it should. To install the packages, see the [shared_qa README](https://github.com/devmithun7/shared_qa#install).

## All 23 checks

| # | Model | Check | Column | Thresholds in the framework | dbt_expectations | dbt_utils |
|---|---|---|---|---|---|---|
| 1 | DIM_PARTNER | NULL_PK | PARTNER_ID | Warn over 0 nulls, fail over 1 | `expect_column_values_to_not_be_null` | `not_null_proportion` |
| 2 | DIM_PRODUCT | NULL_PK | PRODUCT_ID | Warn over 0 nulls, fail over 1 | `expect_column_values_to_not_be_null` | `not_null_proportion` |
| 3 | DIM_CRM_USER | NULL_PK | SFDC_USER_ID | Warn over 0 nulls, fail over 1 | `expect_column_values_to_not_be_null` | `not_null_proportion` |
| 4 | DIM_PRODUCT | GL_ACCOUNT_NULL | GL_ACCOUNT_CD | Warn over 0 nulls, fail over 1 | `expect_column_values_to_not_be_null` | `not_null_proportion` |
| 5 | DIM_CRM_USER | NULL_EMAIL | USER_EMAIL_TXT | Warn over 0 nulls, fail over 1 | `expect_column_values_to_not_be_null` | `not_null_proportion` |
| 6 | DIM_CRM_USER | ROLE_NULL | USER_ROLE_NM | Warn over 0 nulls, fail over 1 | `expect_column_values_to_not_be_null` | `not_null_proportion` |
| 7 | FCT_MARKETING_SPEND | NULL_SPEND_DT | SPEND_DT | Warn over 0 nulls, fail over 1 | `expect_column_values_to_not_be_null` | `not_null_proportion` |
| 8 | FCT_MARKETING_SPEND | NULL_SPEND_AMOUNT | SPEND_AMOUNT_USD | Warn over 0 nulls, fail over 1 | `expect_column_values_to_not_be_null` | `not_null_proportion` |
| 9 | DIM_PARTNER | DUPLICATE_PK | PARTNER_ID | Fail over 1 duplicated key | `expect_column_values_to_be_unique` | `unique_combination_of_columns` |
| 10 | DIM_PRODUCT | DUPLICATE_PK | PRODUCT_ID | Fail over 1 duplicated key | `expect_column_values_to_be_unique` | `unique_combination_of_columns` |
| 11 | DIM_CRM_USER | DUPLICATE_PK | SFDC_USER_ID | Fail over 1 duplicated key | `expect_column_values_to_be_unique` | `unique_combination_of_columns` |
| 12 | DIM_PARTNER | FRESHNESS | DBT_LOADED_AT | Warn over 1 day old, fail over 2 | `expect_row_values_to_have_recent_data` | `recency` |
| 13 | DIM_PRODUCT | FRESHNESS | DBT_LOADED_AT | Warn over 1 day old, fail over 2 | `expect_row_values_to_have_recent_data` | `recency` |
| 14 | DIM_CRM_USER | FRESHNESS | DBT_LOADED_AT | Warn over 1 day old, fail over 2 | `expect_row_values_to_have_recent_data` | `recency` |
| 15 | FCT_MARKETING_SPEND | FRESHNESS | DBT_LOADED_AT | Warn over 1 day old, fail over 2 | `expect_row_values_to_have_recent_data` | `recency` |
| 16 | DIM_PARTNER | ROW_COUNT | | Day over day, warn over 5%, fail over 10% | `expect_table_row_count_to_be_between` (nearest, see note 4) | `equal_rowcount` (nearest, see note 4) |
| 17 | DIM_PRODUCT | ROW_COUNT | | Day over day, warn over 5%, fail over 10% | `expect_table_row_count_to_be_between` (nearest, see note 4) | `equal_rowcount` (nearest, see note 4) |
| 18 | DIM_CRM_USER | ROW_COUNT | | Day over day, warn over 5%, fail over 10% | `expect_table_row_count_to_be_between` (nearest, see note 4) | `equal_rowcount` (nearest, see note 4) |
| 19 | DIM_PARTNER | DISTINCT_PK | PARTNER_ID | Day over day, warn over 1%, fail over 5% | `expect_column_unique_value_count_to_be_between` (nearest, see note 4) | `cardinality_equality` (nearest, see note 4) |
| 20 | DIM_PRODUCT | ACTIVE_PRODUCT | IS_ACTIVE_FL = 'Y' | Day over day, warn over 10%, fail over 20% | `expect_table_row_count_to_be_between` with `row_condition` (nearest, see note 4) | None |
| 21 | DIM_CRM_USER | PORTAL_USERS | USER_TYPE_NM = 'CspLitePortal' | Day over day, warn over 5%, fail over 10% | `expect_table_row_count_to_be_between` with `row_condition` (nearest, see note 4) | None |
| 22 | FCT_MARKETING_SPEND | ROW_COUNT | by SPEND_DT | Day over day, warn over 50%, fail over 80% | `expect_column_values_to_be_within_n_moving_stdevs` (nearest, see note 5) | None |
| 23 | FCT_MARKETING_SPEND | TOTAL_SPEND_AMOUNT | SPEND_AMOUNT_USD by SPEND_DT | Day over day, warn over 50%, fail over 100% | `expect_column_values_to_be_within_n_moving_stdevs` (nearest, see note 5) | None |

Checks 1 to 15 have a direct match. Checks 16 to 23 compare today's value with the day before, and neither library has a test that does that. Notes 4 and 5 explain the nearest options, and the exact match for 22 and 23.

## YAML for each model

Replace the values in angle brackets, such as `<min_rows>`, before you use it. The comments show which check each test replaces.

### DIM_PARTNER

```yaml
models:
  - name: dim_partner
    data_tests:
      # 16 ROW_COUNT (nearest, see note 4)
      - dbt_expectations.expect_table_row_count_to_be_between:
          arguments:
            min_value: <min_rows>
            max_value: <max_rows>
    columns:
      - name: partner_id
        data_tests:
          # 1 NULL_PK
          - dbt_expectations.expect_column_values_to_not_be_null:
              config:
                warn_if: ">0"
                error_if: ">1"
          # 9 DUPLICATE_PK (see note 2)
          - dbt_expectations.expect_column_values_to_be_unique
          # 19 DISTINCT_PK (nearest, see note 4)
          - dbt_expectations.expect_column_unique_value_count_to_be_between:
              arguments:
                min_value: <min_keys>
                max_value: <max_keys>
      - name: dbt_loaded_at
        data_tests:
          # 12 FRESHNESS: warn over 1 day, fail over 2 (see note 3)
          - dbt_expectations.expect_row_values_to_have_recent_data:
              arguments:
                datepart: day
                interval: 1
              config:
                severity: warn
          - dbt_expectations.expect_row_values_to_have_recent_data:
              arguments:
                datepart: day
                interval: 2
```

### DIM_PRODUCT

```yaml
models:
  - name: dim_product
    data_tests:
      # 17 ROW_COUNT (nearest, see note 4)
      - dbt_expectations.expect_table_row_count_to_be_between:
          arguments:
            min_value: <min_rows>
            max_value: <max_rows>
      # 20 ACTIVE_PRODUCT (nearest, see note 4)
      - dbt_expectations.expect_table_row_count_to_be_between:
          arguments:
            min_value: <min_active_products>
            max_value: <max_active_products>
            row_condition: "is_active_fl = 'Y'"
    columns:
      - name: product_id
        data_tests:
          # 2 NULL_PK
          - dbt_expectations.expect_column_values_to_not_be_null:
              config:
                warn_if: ">0"
                error_if: ">1"
          # 10 DUPLICATE_PK (see note 2)
          - dbt_expectations.expect_column_values_to_be_unique
      - name: gl_account_cd
        data_tests:
          # 4 GL_ACCOUNT_NULL
          - dbt_expectations.expect_column_values_to_not_be_null:
              config:
                warn_if: ">0"
                error_if: ">1"
      - name: dbt_loaded_at
        data_tests:
          # 13 FRESHNESS (see note 3)
          - dbt_expectations.expect_row_values_to_have_recent_data:
              arguments:
                datepart: day
                interval: 1
              config:
                severity: warn
          - dbt_expectations.expect_row_values_to_have_recent_data:
              arguments:
                datepart: day
                interval: 2
```

### DIM_CRM_USER

```yaml
models:
  - name: dim_crm_user
    data_tests:
      # 18 ROW_COUNT (nearest, see note 4)
      - dbt_expectations.expect_table_row_count_to_be_between:
          arguments:
            min_value: <min_rows>
            max_value: <max_rows>
      # 21 PORTAL_USERS (nearest, see note 4)
      - dbt_expectations.expect_table_row_count_to_be_between:
          arguments:
            min_value: <min_portal_users>
            max_value: <max_portal_users>
            row_condition: "user_type_nm = 'CspLitePortal'"
    columns:
      - name: sfdc_user_id
        data_tests:
          # 3 NULL_PK
          - dbt_expectations.expect_column_values_to_not_be_null:
              config:
                warn_if: ">0"
                error_if: ">1"
          # 11 DUPLICATE_PK (see note 2)
          - dbt_expectations.expect_column_values_to_be_unique
      - name: user_email_txt
        data_tests:
          # 5 NULL_EMAIL
          - dbt_expectations.expect_column_values_to_not_be_null:
              config:
                warn_if: ">0"
                error_if: ">1"
      - name: user_role_nm
        data_tests:
          # 6 ROLE_NULL
          - dbt_expectations.expect_column_values_to_not_be_null:
              config:
                warn_if: ">0"
                error_if: ">1"
      - name: dbt_loaded_at
        data_tests:
          # 14 FRESHNESS (see note 3)
          - dbt_expectations.expect_row_values_to_have_recent_data:
              arguments:
                datepart: day
                interval: 1
              config:
                severity: warn
          - dbt_expectations.expect_row_values_to_have_recent_data:
              arguments:
                datepart: day
                interval: 2
```

### FCT_MARKETING_SPEND

```yaml
models:
  - name: fct_marketing_spend
    data_tests:
      # 22 ROW_COUNT by SPEND_DT (nearest, see note 5)
      # column_name "1" makes the test count rows, because it sums the column per day
      - dbt_expectations.expect_column_values_to_be_within_n_moving_stdevs:
          arguments:
            column_name: "1"
            date_column_name: spend_dt
            sigma_threshold: 3
            take_diffs: false
            take_logs: false
    columns:
      - name: spend_dt
        data_tests:
          # 7 NULL_SPEND_DT
          - dbt_expectations.expect_column_values_to_not_be_null:
              config:
                warn_if: ">0"
                error_if: ">1"
      - name: spend_amount_usd
        data_tests:
          # 8 NULL_SPEND_AMOUNT
          - dbt_expectations.expect_column_values_to_not_be_null:
              config:
                warn_if: ">0"
                error_if: ">1"
          # 23 TOTAL_SPEND_AMOUNT by SPEND_DT (nearest, see note 5)
          - dbt_expectations.expect_column_values_to_be_within_n_moving_stdevs:
              arguments:
                date_column_name: spend_dt
                sigma_threshold: 3
                take_diffs: false
                take_logs: false
      - name: dbt_loaded_at
        data_tests:
          # 15 FRESHNESS (see note 3)
          - dbt_expectations.expect_row_values_to_have_recent_data:
              arguments:
                datepart: day
                interval: 1
              config:
                severity: warn
          - dbt_expectations.expect_row_values_to_have_recent_data:
              arguments:
                datepart: day
                interval: 2
```

## dbt_utils versions

Use these only if you need them in place of the dbt_expectations tests above.

```yaml
models:
  - name: dim_partner
    data_tests:
      # 9 DUPLICATE_PK
      - dbt_utils.unique_combination_of_columns:
          arguments:
            combination_of_columns: ["partner_id"]
      # 12 FRESHNESS: warn over 1 day, fail over 2, counted in calendar days
      - dbt_utils.recency:
          arguments:
            field: dbt_loaded_at
            datepart: day
            interval: 1
            ignore_time_component: true
          config:
            severity: warn
      - dbt_utils.recency:
          arguments:
            field: dbt_loaded_at
            datepart: day
            interval: 2
            ignore_time_component: true
      # 16 ROW_COUNT (nearest, see note 4)
      - dbt_utils.equal_rowcount:
          arguments:
            compare_model: source("<source_name>", "<source_table>")
    columns:
      - name: partner_id
        data_tests:
          # 1 NULL_PK
          - dbt_utils.not_null_proportion:
              arguments:
                at_least: 1
          # 19 DISTINCT_PK (nearest, see note 4)
          - dbt_utils.cardinality_equality:
              arguments:
                to: source("<source_name>", "<source_table>")
                field: <source_key_column>
```

The same pattern works for the other models. Just change the model and column names.

## Notes

**1. Thresholds.** For the null checks, `warn_if: ">0"` and `error_if: ">1"` copy the framework's thresholds exactly: 1 null warns, and 2 or more fail. dbt counts the rows the test returns, and these tests return one row per null. `dbt_utils.not_null_proportion` can't do this split, because it returns a single row whenever any value is null.

**2. Duplicates.** The framework fails only when more than 1 key is duplicated, and it has no warning level. So a table with 1 duplicated key passes with no alert. The YAML above fails on any duplicate. To copy the framework exactly, you'd add `error_if: ">1"` to the test, but then that one duplicate would go unnoticed.

**3. Freshness.** The framework counts calendar days between the newest `DBT_LOADED_AT` and today.
* `dbt_utils.recency` with `ignore_time_component: true` counts the same way, so it gives the same result.
* `dbt_expectations.expect_row_values_to_have_recent_data` counts back from the current time instead. So a table loaded at 3am can pass at 2am the next day and be flagged at 4am. It also needs the `dbt_date:time_zone` var in `dbt_project.yml`.

**4. Day over day checks on the dimension tables (16 to 21).** dbt tests don't keep results from one run to the next, so neither library can compare a value with the last run. The framework does this by storing every result in its own history table. There are two nearest options:
* **A fixed range:** `expect_table_row_count_to_be_between`, as in the YAML above. Set the minimum and maximum from the table's normal size.
* **Compare with the source table:** `expect_table_row_count_to_equal_other_table` in dbt_expectations, or `equal_rowcount` in dbt_utils. This only works if the dimension should have the same rows as its source.

For 19 DISTINCT_PK: once `PARTNER_ID` passes the null and duplicate tests, its distinct count is the same as the row count, so this check adds nothing beyond 16 ROW_COUNT.

**5. Day over day checks on the fact table (22 and 23).** The fact table keeps its old dates, so these can be tested without a history table.
* **Nearest library test:** `expect_column_values_to_be_within_n_moving_stdevs` compares each day with the 7 days before it, and fails when the day is more than 3 standard deviations away from their average. So the limit adjusts to how much the table normally moves, instead of using a fixed percent. It skips today's date, because today may still be loading.
* **Exact match:** `shared_qa.change_from_previous_day` uses the framework's own rule, the percent change from the day before. Add it twice for each check, once for the warning level and once for the failure level:

```yaml
models:
  - name: fct_marketing_spend
    data_tests:
      # 22 ROW_COUNT: warn over 50%, fail over 80%
      - shared_qa.change_from_previous_day:
          arguments:
            date_column: spend_dt
            measure: "count(*)"
            max_change_percent: 50
          config:
            severity: warn
      - shared_qa.change_from_previous_day:
          arguments:
            date_column: spend_dt
            measure: "count(*)"
            max_change_percent: 80
      # 23 TOTAL_SPEND_AMOUNT: warn over 50%, fail over 100%
      - shared_qa.change_from_previous_day:
          arguments:
            date_column: spend_dt
            measure: "sum(spend_amount_usd)"
            max_change_percent: 50
          config:
            severity: warn
      - shared_qa.change_from_previous_day:
          arguments:
            date_column: spend_dt
            measure: "sum(spend_amount_usd)"
            max_change_percent: 100
```

It checks the last 7 days by default. Unlike the framework, it also reports a day that has no data for the day before.

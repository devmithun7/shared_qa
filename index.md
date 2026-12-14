---
layout: default
title: QA framework tests and their dbt_expectations equivalents
---

# QA framework tests and their dbt_expectations equivalents

## Summary by check type

| QA framework check type | dbt_expectations test | dbt_utils test | Match |
|---|---|---|---|
| NULL_CHECK | `expect_column_values_to_not_be_null` | `not_null_proportion` | Exact |
| DUPLICATE_CHECK | `expect_column_values_to_be_unique` | `unique_combination_of_columns` | Exact |
| FRESHNESS | `expect_row_values_to_have_recent_data` | `recency` | Exact |
| ROW_COUNT on dimensions | `expect_table_row_count_to_be_between` | `equal_rowcount` | Nearest |
| DISTINCT_CHECK | `expect_column_unique_value_count_to_be_between` | `cardinality_equality` | Nearest |
| BUSINESS_COUNT | `expect_table_row_count_to_be_between` with `row_condition` | None | Nearest |
| ROW_COUNT on the fact, by date | `expect_column_values_to_be_within_n_moving_stdevs` | None | Nearest |
| SUM_CHECK on the fact, by date | `expect_column_values_to_be_within_n_moving_stdevs` | None | Nearest |

**Nearest:** the QA framework compares each value with the day before. dbt tests don't keep past results, so these use a fixed range or the recent days in the table instead.

## By model

Replace the values in angle brackets, such as `<min_rows>`, before using the YAML.

### DIM_PARTNER

| QA framework test | Column | Thresholds | dbt_expectations test |
|---|---|---|---|
| NULL_PK | PARTNER_ID | Warn > 0, fail > 1 | `expect_column_values_to_not_be_null` |
| DUPLICATE_PK | PARTNER_ID | Fail > 1 | `expect_column_values_to_be_unique` |
| FRESHNESS | DBT_LOADED_AT | Warn > 1 day, fail > 2 days | `expect_row_values_to_have_recent_data` |
| ROW_COUNT | | Warn > 5%, fail > 10% day over day | `expect_table_row_count_to_be_between` |
| DISTINCT_PK | PARTNER_ID | Warn > 1%, fail > 5% day over day | `expect_column_unique_value_count_to_be_between` |

```yaml
models:
  - name: dim_partner
    data_tests:
      # ROW_COUNT
      - dbt_expectations.expect_table_row_count_to_be_between:
          arguments:
            min_value: <min_rows>
            max_value: <max_rows>
    columns:
      - name: partner_id
        data_tests:
          # NULL_PK
          - dbt_expectations.expect_column_values_to_not_be_null:
              config:
                warn_if: ">0"
                error_if: ">1"
          # DUPLICATE_PK
          - dbt_expectations.expect_column_values_to_be_unique
          # DISTINCT_PK
          - dbt_expectations.expect_column_unique_value_count_to_be_between:
              arguments:
                min_value: <min_keys>
                max_value: <max_keys>
      - name: dbt_loaded_at
        data_tests:
          # FRESHNESS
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

| QA framework test | Column | Thresholds | dbt_expectations test |
|---|---|---|---|
| NULL_PK | PRODUCT_ID | Warn > 0, fail > 1 | `expect_column_values_to_not_be_null` |
| GL_ACCOUNT_NULL | GL_ACCOUNT_CD | Warn > 0, fail > 1 | `expect_column_values_to_not_be_null` |
| DUPLICATE_PK | PRODUCT_ID | Fail > 1 | `expect_column_values_to_be_unique` |
| FRESHNESS | DBT_LOADED_AT | Warn > 1 day, fail > 2 days | `expect_row_values_to_have_recent_data` |
| ROW_COUNT | | Warn > 5%, fail > 10% day over day | `expect_table_row_count_to_be_between` |
| ACTIVE_PRODUCT | IS_ACTIVE_FL = 'Y' | Warn > 10%, fail > 20% day over day | `expect_table_row_count_to_be_between` with `row_condition` |

```yaml
models:
  - name: dim_product
    data_tests:
      # ROW_COUNT
      - dbt_expectations.expect_table_row_count_to_be_between:
          arguments:
            min_value: <min_rows>
            max_value: <max_rows>
      # ACTIVE_PRODUCT
      - dbt_expectations.expect_table_row_count_to_be_between:
          arguments:
            min_value: <min_active_products>
            max_value: <max_active_products>
            row_condition: "is_active_fl = 'Y'"
    columns:
      - name: product_id
        data_tests:
          # NULL_PK
          - dbt_expectations.expect_column_values_to_not_be_null:
              config:
                warn_if: ">0"
                error_if: ">1"
          # DUPLICATE_PK
          - dbt_expectations.expect_column_values_to_be_unique
      - name: gl_account_cd
        data_tests:
          # GL_ACCOUNT_NULL
          - dbt_expectations.expect_column_values_to_not_be_null:
              config:
                warn_if: ">0"
                error_if: ">1"
      - name: dbt_loaded_at
        data_tests:
          # FRESHNESS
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

| QA framework test | Column | Thresholds | dbt_expectations test |
|---|---|---|---|
| NULL_PK | SFDC_USER_ID | Warn > 0, fail > 1 | `expect_column_values_to_not_be_null` |
| NULL_EMAIL | USER_EMAIL_TXT | Warn > 0, fail > 1 | `expect_column_values_to_not_be_null` |
| ROLE_NULL | USER_ROLE_NM | Warn > 0, fail > 1 | `expect_column_values_to_not_be_null` |
| DUPLICATE_PK | SFDC_USER_ID | Fail > 1 | `expect_column_values_to_be_unique` |
| FRESHNESS | DBT_LOADED_AT | Warn > 1 day, fail > 2 days | `expect_row_values_to_have_recent_data` |
| ROW_COUNT | | Warn > 5%, fail > 10% day over day | `expect_table_row_count_to_be_between` |
| PORTAL_USERS | USER_TYPE_NM = 'CspLitePortal' | Warn > 5%, fail > 10% day over day | `expect_table_row_count_to_be_between` with `row_condition` |

```yaml
models:
  - name: dim_crm_user
    data_tests:
      # ROW_COUNT
      - dbt_expectations.expect_table_row_count_to_be_between:
          arguments:
            min_value: <min_rows>
            max_value: <max_rows>
      # PORTAL_USERS
      - dbt_expectations.expect_table_row_count_to_be_between:
          arguments:
            min_value: <min_portal_users>
            max_value: <max_portal_users>
            row_condition: "user_type_nm = 'CspLitePortal'"
    columns:
      - name: sfdc_user_id
        data_tests:
          # NULL_PK
          - dbt_expectations.expect_column_values_to_not_be_null:
              config:
                warn_if: ">0"
                error_if: ">1"
          # DUPLICATE_PK
          - dbt_expectations.expect_column_values_to_be_unique
      - name: user_email_txt
        data_tests:
          # NULL_EMAIL
          - dbt_expectations.expect_column_values_to_not_be_null:
              config:
                warn_if: ">0"
                error_if: ">1"
      - name: user_role_nm
        data_tests:
          # ROLE_NULL
          - dbt_expectations.expect_column_values_to_not_be_null:
              config:
                warn_if: ">0"
                error_if: ">1"
      - name: dbt_loaded_at
        data_tests:
          # FRESHNESS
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

| QA framework test | Column | Thresholds | dbt_expectations test |
|---|---|---|---|
| NULL_SPEND_DT | SPEND_DT | Warn > 0, fail > 1 | `expect_column_values_to_not_be_null` |
| NULL_SPEND_AMOUNT | SPEND_AMOUNT_USD | Warn > 0, fail > 1 | `expect_column_values_to_not_be_null` |
| FRESHNESS | DBT_LOADED_AT | Warn > 1 day, fail > 2 days | `expect_row_values_to_have_recent_data` |
| ROW_COUNT | by SPEND_DT | Warn > 50%, fail > 80% day over day | `expect_column_values_to_be_within_n_moving_stdevs` |
| TOTAL_SPEND_AMOUNT | SPEND_AMOUNT_USD by SPEND_DT | Warn > 50%, fail > 100% day over day | `expect_column_values_to_be_within_n_moving_stdevs` |

```yaml
models:
  - name: fct_marketing_spend
    data_tests:
      # ROW_COUNT ("1" makes the test count rows per day)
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
          # NULL_SPEND_DT
          - dbt_expectations.expect_column_values_to_not_be_null:
              config:
                warn_if: ">0"
                error_if: ">1"
      - name: spend_amount_usd
        data_tests:
          # NULL_SPEND_AMOUNT
          - dbt_expectations.expect_column_values_to_not_be_null:
              config:
                warn_if: ">0"
                error_if: ">1"
          # TOTAL_SPEND_AMOUNT
          - dbt_expectations.expect_column_values_to_be_within_n_moving_stdevs:
              arguments:
                date_column_name: spend_dt
                sigma_threshold: 3
                take_diffs: false
                take_logs: false
      - name: dbt_loaded_at
        data_tests:
          # FRESHNESS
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

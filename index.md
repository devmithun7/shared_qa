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

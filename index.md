---
layout: default
title: dbt_expectations test mapping
---

# dbt_expectations test mapping

## Test settings to consider

| Setting | What it does | Example |
|---|---|---|
| `severity` | Makes a failing test an error, which stops `dbt build`, or a warning, which doesn't | `severity: warn` |
| `warn_if` | Number of failing rows that gives a warning | `warn_if: ">0"` |
| `error_if` | Number of failing rows that gives an error. It's ignored when `severity` is `warn` | `error_if: ">10"` |
| `store_failures` | Saves the failing rows in the database. Each run replaces the last run's rows | `store_failures: true` |
| `store_failures_as` | Saves them as a `table`, `view` or `ephemeral`. It takes precedence over `store_failures` | `store_failures_as: view` |
| `limit` | Caps the number of failing rows returned. The failure count is capped too, so keep it above `error_if` | `limit: 1000` |
| `tags` | Groups tests so a set can run on its own, for example `dbt test --select tag:scd2` | `tags: ["scd2"]` |
| `enabled` | Turns a test on or off | `enabled: false` |
| `schema` | Schema for stored failures. By default dbt adds it to your target schema, so `dbt_test_audit` becomes `<target_schema>_dbt_test_audit` | `schema: dbt_test_audit` |

Add them under `config:` on a test, or set them for all tests under `data_tests:` in `dbt_project.yml`:

```yaml
- dbt_expectations.expect_column_values_to_not_be_null:
    config:
      severity: error
      warn_if: ">0"
      error_if: ">10"
      store_failures_as: view
      limit: 1000
      tags: ["scd2"]
```

## What to test in each layer

**Rule:** test a rule in the layer where its logic is added. Test again further down only when something new happens there, such as a new join, a new calculation or a change in grain. Don't repeat checks on columns carried forward unchanged.

### Source

| Check | What it covers | Test |
|---|---|---|
| **Timeliness** | Data arrived within the agreed delivery window | dbt source freshness, or `expect_row_values_to_have_recent_data` |
| **Completeness** | Required fields are populated | `expect_column_values_to_not_be_null` |
| **Entity integrity** | Source key is unique at the source's grain. A source that keeps history can repeat a key, so test key and change time together | `expect_column_values_to_be_unique`, `expect_compound_columns_to_be_unique` |
| **Schema conformance** | Expected columns exist with the expected data types | `expect_table_columns_to_contain_set`, `expect_column_values_to_be_of_type` |
| **Domain validity** | Values fall in the allowed set, range or format | `expect_column_values_to_be_in_set`, `expect_column_values_to_be_between`, `expect_column_values_to_match_regex` |
| **Volume** | Row count is within the normal range | `expect_table_row_count_to_be_between` |

### Intermediate

| Check | What it covers | Test |
|---|---|---|
| **Filter correctness** | The eligible population is kept and the intended exclusions are applied | dbt unit tests |
| **Deduplication and survivorship** | The correct record survives when duplicates or competing sources exist | dbt unit tests, plus `expect_compound_columns_to_be_unique` on the output key |
| **Transformation accuracy** | Derived fields, mappings, formulas and conversions are correct | dbt unit tests, `expect_column_values_to_be_in_set` for mapped values |
| **Join cardinality** | Joins don't fan out (multiply rows) or drop rows | `expect_table_row_count_to_equal_other_table` against the eligible input |
| **Grain preservation** | One row still represents the intended entity or event | `expect_compound_columns_to_be_unique` on the grain columns |
| **Reconciliation** | Counts and totals match the eligible input after the intended rules | `expect_table_aggregation_to_equal_other_table` |

Run unit tests only in development and CI, and keep them out of production with `--exclude-resource-type unit_test`.

### Dimensions

| Check | What it covers | Test |
|---|---|---|
| **Entity integrity** | Surrogate key is unique and not null | `expect_column_values_to_be_unique`, `expect_column_values_to_not_be_null` |
| **Business key uniqueness** | One row per natural key at the intended grain (one current row per key for SCD2) | `expect_column_values_to_be_unique`, with `row_condition` for SCD2 |
| **Attribute completeness** | Mandatory attributes are populated. Optional ones may be null | `expect_column_values_to_not_be_null` |
| **Domain validity** | Attributes hold allowed values and formats | `expect_column_values_to_be_in_set`, `expect_column_values_to_match_regex` |
| **Referential integrity** | Keys pointing at other dimensions exist there | dbt `relationships` |
| **Unknown member** | The default row for unmatched keys (for example `-1`) exists | `expect_column_distinct_values_to_contain_set` |
| **History integrity** | SCD2 versions don't overlap and the current row rules hold | See [SCD2 testing](#scd2-testing) |

### Facts

| Check | What it covers | Test |
|---|---|---|
| **Grain uniqueness** | One row per transaction, event or snapshot | `expect_compound_columns_to_be_unique` |
| **Referential integrity** | Every foreign key exists in its dimension, with no orphan rows. Add a not null test for mandatory keys, because `relationships` skips nulls | dbt `relationships`, `expect_column_values_to_not_be_null` |
| **Point in time integrity** | For SCD2 joins, the fact points at the version valid on the fact's date | shared_qa `value_in_matched_range` |
| **Completeness and coverage** | No eligible upstream records are missing | `expect_table_row_count_to_equal_other_table`, `expect_column_distinct_count_to_equal_other_table` |
| **Measure reconciliation** | Business totals match the upstream data | `expect_table_aggregation_to_equal_other_table` |
| **Measure validity** | Amounts and quantities fall in sensible ranges and signs | `expect_column_values_to_be_between` |
| **Date validity and continuity** | Dates are in range and no expected days are missing | `expect_column_values_to_be_between`, `expect_row_values_to_have_data_for_every_n_datepart` |
| **Volume anomalies** | Daily rows or totals don't jump unexpectedly | `expect_column_values_to_be_within_n_moving_stdevs` |

### Aggregates

| Check | What it covers | Test |
|---|---|---|
| **Reporting grain** | One row per combination of reporting keys | `expect_compound_columns_to_be_unique` |
| **Reconciliation by group** | Counts and totals per group match the detail rows. Matching only the grand total can hide amounts in the wrong group | `expect_table_aggregation_to_equal_other_table` with `group_by` |
| **Metric accuracy** | Sums, ratios, averages and distinct counts follow their definitions | dbt unit tests, `expression_is_true` |
| **Period coverage** | No expected periods are missing | `expect_row_values_to_have_data_for_every_n_datepart` |

## Organising the tests

Keep tests out of `models/schema.yml` and put them under `tests/`, grouped by domain and layer.

```
tests/
  cm360/
    intermediate/
    dimensions/
    facts/
  finance/
    intermediate/
    dimensions/
    facts/
```

**To decide: how many YAML files in each folder?**

| Option | Example | Good for |
|---|---|---|
| One file per model | `tests/cm360/facts/<model_name>.yml` | Finding a model's tests quickly, and fewer merge conflicts when several people edit tests |
| One file per layer | `tests/cm360/facts/_facts.yml` | Fewer files, and every model in the layer seen in one place |

One file per model:

```yaml
models:
  - name: <model_name>
    columns:
      - name: <column_name>
        data_tests:
          - dbt_expectations.expect_column_values_to_not_be_null
```

One file per layer, with every model in the folder listed in the same file:

```yaml
models:
  - name: <fact_model_1>
    columns:
      - name: <column_name>
        data_tests:
          - dbt_expectations.expect_column_values_to_not_be_null
  - name: <fact_model_2>
    columns:
      - name: <column_name>
        data_tests:
          - dbt_expectations.expect_column_values_to_be_unique
```

**Settings for a whole folder** in `dbt_project.yml`

```yaml
data_tests:
  <project_name>:
    cm360:
      +tags: ["cm360"]
      dimensions:
        +severity: warn
    finance:
      +tags: ["finance"]
```

**Run one area**

```bash
dbt test --select tag:cm360
dbt test --select path:tests/cm360/dimensions
dbt build --select tag:finance
```

**Rule:** a model can appear in only one YAML file in the project. If it's already in `models/schema.yml`, move its whole entry (description, columns, contract) into the file under `tests/`. Otherwise dbt stops with a "found two schema.yml entries" error.

## QA framework tests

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

## SCD2 testing

**Test the source first.** The source used to find changes for the current row must not have duplicate keys. If it does, the SCD2 build can fail with a merge error, or it can pass and write two current rows for the same key. Run with `dbt build`, so a failing source test stops the SCD2 model from being built.

| # | SCD2 check | dbt_expectations test |
|---|---|---|
| 1 | Source used to find changes has no duplicate keys | `expect_column_values_to_be_unique`, or `expect_compound_columns_to_be_unique` on key and change time if the source keeps history |
| 2 | Surrogate key is not null | `expect_column_values_to_not_be_null` |
| 3 | Surrogate key is unique | `expect_column_values_to_be_unique` |
| 4 | One row per natural key and start date | `expect_compound_columns_to_be_unique` |
| 5 | At most one current row per natural key | `expect_column_values_to_be_unique` with `row_condition` |
| 6 | Every natural key has a current row | `expect_column_distinct_count_to_equal_other_table` |
| 7 | Current rows have no end date | `expect_column_values_to_be_null` with `row_condition` |
| 8 | Old rows have an end date | `expect_column_values_to_not_be_null` with `row_condition` |
| 9 | Start date is before end date | `expect_column_pair_values_A_to_be_greater_than_B` |
| 10 | No overlaps or gaps between versions | None in dbt_expectations, so dbt_utils `mutually_exclusive_ranges` |
| 11 | Fact rows point at the version valid at the event time | None in either library, so shared_qa `value_in_matched_range` |

Replace the values in angle brackets with your own names.

```yaml
sources:
  - name: <source_name>
    tables:
      - name: <source_table>
        columns:
          - name: <natural_key>
            data_tests:
              # 1
              - dbt_expectations.expect_column_values_to_be_unique

models:
  - name: <scd2_model>
    data_tests:
      # 4
      - dbt_expectations.expect_compound_columns_to_be_unique:
          arguments:
            column_list: ["<natural_key>", "<valid_from>"]
      # 9
      - dbt_expectations.expect_column_pair_values_A_to_be_greater_than_B:
          arguments:
            column_A: <valid_to>
            column_B: <valid_from>
            row_condition: "<valid_to> is not null"
      # 10
      - dbt_utils.mutually_exclusive_ranges:
          arguments:
            lower_bound_column: <valid_from>
            upper_bound_column: "coalesce(<valid_to>, date '9999-12-31')"
            partition_by: <natural_key>
            gaps: not_allowed
    columns:
      - name: <surrogate_key>
        data_tests:
          # 2
          - dbt_expectations.expect_column_values_to_not_be_null
          # 3
          - dbt_expectations.expect_column_values_to_be_unique
      - name: <natural_key>
        data_tests:
          # 5
          - dbt_expectations.expect_column_values_to_be_unique:
              arguments:
                row_condition: "<is_current> = true"
          # 6
          - dbt_expectations.expect_column_distinct_count_to_equal_other_table:
              arguments:
                compare_model: ref("<scd2_model>")
                compare_column_name: <natural_key>
                compare_row_condition: "<is_current> = true"
      - name: <valid_to>
        data_tests:
          # 7
          - dbt_expectations.expect_column_values_to_be_null:
              arguments:
                row_condition: "<is_current> = true"
          # 8
          - dbt_expectations.expect_column_values_to_not_be_null:
              arguments:
                row_condition: "<is_current> = false"

  - name: <fact_model>
    columns:
      - name: <fact_key>
        data_tests:
          # 11
          - shared_qa.value_in_matched_range:
              arguments:
                to: ref("<scd2_model>")
                field: <surrogate_key>
                value_column: <event_time>
                lower_bound_column: <valid_from>
                upper_bound_column: <valid_to>
```

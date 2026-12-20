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
| **Point in time integrity** | For SCD2 joins, the fact points at the version valid on the fact's date | edp_data_tests `value_in_matched_range` |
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

Values in angle brackets are placeholders. `severity`, `warn_if` and `error_if` go under `config:`, and everything else goes under `arguments:`.

| QA framework check type | dbt_expectations test | dbt_utils test | Config |
|---|---|---|---|
| NULL_CHECK | `expect_column_values_to_not_be_null` | `not_null_proportion` | `warn_if: ">0"`<br>`error_if: ">1"` |
| DUPLICATE_CHECK | `expect_column_values_to_be_unique` | `unique_combination_of_columns` | None needed. Fails on any duplicate |
| FRESHNESS | `expect_row_values_to_have_recent_data` | `recency` | `datepart: day`<br>`interval: 1`<br>`severity: warn`<br>Add a second copy with `interval: 2` for the error |
| ROW_COUNT on dimensions | `expect_table_row_count_to_equal_other_table`, plus the rolling benchmark on daily counts | `equal_rowcount` | `compare_model: source("<source_name>", "<source_table>")`<br>See [Volume checks](#volume-checks-rolling-benchmark) |
| DISTINCT_CHECK | `expect_column_distinct_count_to_equal_other_table` | `cardinality_equality` | `compare_model: source("<source_name>", "<source_table>")`<br>`compare_column_name: <source_key>` |
| BUSINESS_COUNT | The rolling benchmark on daily counts, with the filter in the count | None | Add a filtered count to `daily_row_counts`, for example `count_if(<column> = '<value>')`<br>See [Volume checks](#volume-checks-rolling-benchmark) |
| ROW_COUNT on the fact, by date | `expect_column_values_to_be_within_n_moving_stdevs` | None | `column_name: "1"`<br>`date_column_name: <date_column>`<br>`sigma_threshold: 3`<br>`take_diffs: false`<br>`take_logs: false` |
| SUM_CHECK on the fact, by date | `expect_column_values_to_be_within_n_moving_stdevs` | None | `date_column_name: <date_column>`<br>`sigma_threshold: 3`<br>`take_diffs: false`<br>`take_logs: false` |

## Volume checks: rolling benchmark

Each day's number (row count or total) is compared with what's normal for that table, based on the 7 days before it. This replaces comparing each day only with the day before.

### How it compares

1. Take the 7 days before. For example: 98, 102, 100, 97, 103, 99, 101 rows
2. Average them. That's normal: 100
3. Work out how far those days usually are from normal (the standard deviation). Here it's about 2
4. Divide the day's gap from normal by that typical gap. Above 3, the test fails

| Day's rows | Gap from normal | Gap ÷ typical gap | Result |
|---|---|---|---|
| 103 | 3 | 1.5 | Pass |
| 160 | 60 | 30 | Fail |

### Why not compare with the day before

| | Day before only | Rolling benchmark |
|---|---|---|
| Compared with | Yesterday | The 7 days before |
| Allowed change | A fixed percent picked by hand | 3 times the table's own typical gap |
| Day after a bad day | Fails too, because it's compared with the bad day | Passes, because it's compared with the 7 day normal |

### Facts

Facts keep their old dates, so the test goes straight on the model.

```yaml
models:
  - name: <fact_model>
    data_tests:
      # daily row count
      - dbt_expectations.expect_column_values_to_be_within_n_moving_stdevs:
          arguments:
            column_name: "1"
            date_column_name: <date_column>
            trend_periods: 7
            sigma_threshold: 3
            take_diffs: false
            take_logs: false
    columns:
      - name: <amount_column>
        data_tests:
          # daily total
          - dbt_expectations.expect_column_values_to_be_within_n_moving_stdevs:
              arguments:
                date_column_name: <date_column>
                trend_periods: 7
                sigma_threshold: 3
                take_diffs: false
                take_logs: false
```

If the table drops every weekend, compare with the same weekday last week instead: `lookback_periods: 7` with `take_diffs: true`.

### Full load dimensions

A full load dimension only holds today's data, so it gets two checks.

| Check | What it catches | Test |
|---|---|---|
| Row count equals the source table, same day | Our load going wrong | `expect_table_row_count_to_equal_other_table` |
| Rolling benchmark on saved daily counts | The source itself dropping | `expect_column_values_to_be_within_n_moving_stdevs` |

A small model saves each dimension's row count every day:

{% raw %}
```sql
{{ config(
    materialized='incremental',
    incremental_strategy='delete+insert',
    unique_key=['count_date', 'table_name']
) }}

select {{ dbt.dateadd('day', -1, 'current_date') }} as count_date,
       '<dim_model_1>' as table_name, count(*) as row_count
from {{ ref('<dim_model_1>') }}
union all
select {{ dbt.dateadd('day', -1, 'current_date') }}, '<dim_model_2>', count(*)
from {{ ref('<dim_model_2>') }}
```
{% endraw %}

```yaml
models:
  - name: <dim_model_1>
    data_tests:
      - dbt_expectations.expect_table_row_count_to_equal_other_table:
          arguments:
            compare_model: source("<source_name>", "<source_table>")

  - name: daily_row_counts
    columns:
      - name: row_count
        data_tests:
          - dbt_expectations.expect_column_values_to_be_within_n_moving_stdevs:
              arguments:
                date_column_name: count_date
                group_by: ["table_name"]
                trend_periods: 7
                sigma_threshold: 3
                take_diffs: false
                take_logs: false
```

### Good to know

* Today's date is skipped, because it may still be loading. That's why the daily count is stored against yesterday, so the latest load gets checked on the same run.
* The benchmark needs 7 days of data before it can flag anything.
* `delete+insert` replaces the count if the job runs twice in a day, instead of adding a second row.
* Start with `severity: warn` for 2 to 4 weeks, adjust the limit if it's noisy, then switch to error.

## SCD2 testing

**Test the source first.** The source used to find changes for the current row must not have duplicate keys. If it does, the SCD2 build can fail with a merge error, or it can pass and write two current rows for the same key. Run with `dbt build`, so a failing source test stops the SCD2 model from being built.

| # | SCD2 check | dbt_expectations test | Config |
|---|---|---|---|
| 1 | Source used to find changes has no duplicate keys | `expect_column_values_to_be_unique`, or `expect_compound_columns_to_be_unique` if the source keeps history | On the source's `<natural_key>`. With history:<br>`column_list: ["<natural_key>", "<updated_at>"]` |
| 2 | Surrogate key is not null | `expect_column_values_to_not_be_null` | On `<surrogate_key>`. None needed |
| 3 | Surrogate key is unique | `expect_column_values_to_be_unique` | On `<surrogate_key>`. None needed |
| 4 | One row per natural key and start date | `expect_compound_columns_to_be_unique` | `column_list: ["<natural_key>", "<valid_from>"]` |
| 5 | At most one current row per natural key | `expect_column_values_to_be_unique` | On `<natural_key>`<br>`row_condition: "<is_current> = true"` |
| 6 | Every natural key has a current row | `expect_column_distinct_count_to_equal_other_table` | On `<natural_key>`<br>`compare_model: ref("<scd2_model>")`<br>`compare_column_name: <natural_key>`<br>`compare_row_condition: "<is_current> = true"` |
| 7 | Current rows have no end date | `expect_column_values_to_be_null` | On `<valid_to>`<br>`row_condition: "<is_current> = true"` |
| 8 | Old rows have an end date | `expect_column_values_to_not_be_null` | On `<valid_to>`<br>`row_condition: "<is_current> = false"` |
| 9 | Start date is before end date | `expect_column_pair_values_A_to_be_greater_than_B` | `column_A: <valid_to>`<br>`column_B: <valid_from>`<br>`row_condition: "<valid_to> is not null"` |
| 10 | No overlaps or gaps between versions | None in dbt_expectations, so dbt_utils `mutually_exclusive_ranges` | `lower_bound_column: <valid_from>`<br>`upper_bound_column: "coalesce(<valid_to>, date '9999-12-31')"`<br>`partition_by: <natural_key>`<br>`gaps: not_allowed` |
| 11 | Fact rows point at the version valid at the event time | None in either library, so edp_data_tests `value_in_matched_range` | On the fact's `<fact_key>`<br>`to: ref("<scd2_model>")`<br>`field: <surrogate_key>`<br>`value_column: <event_time>`<br>`lower_bound_column: <valid_from>`<br>`upper_bound_column: <valid_to>` |

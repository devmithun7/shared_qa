---
layout: default
title: dbt testing framework
---

# dbt testing framework

**Contents**

1. [Why this exists](#why-this-exists)
2. [Getting started](#getting-started)
3. [What to test in each layer](#what-to-test-in-each-layer)
4. [Special cases](#special-cases): [volume checks](#volume-checks-rolling-benchmark) and [SCD2 dimensions](#scd2-dimensions)
5. [Writing and organising tests](#writing-and-organising-tests)
6. [Moving from the current QA framework](#moving-from-the-current-qa-framework)
7. [Open decisions](#open-decisions)

## Why this exists

Every team tests its dbt models in its own way today. This framework gives all teams one package and one set of rules, so the same problem is tested the same way everywhere.

| Library | When to use it |
|---|---|
| dbt_expectations | First choice for every check |
| dbt_utils | Only when dbt_expectations has no test for the check |
| edp_data_tests | Our own custom tests, only when neither library has the check |

The custom tests in edp_data_tests:

| Custom test | What it checks |
|---|---|
| `relationships_multi_column` | A combination of columns, such as account and month, exists in another model |
| `sum_not_greater_than` | A group's total doesn't go over a limit, such as applied amounts against a payment |
| `value_in_matched_range` | The row a key points at covers this row's value, such as an SCD2 version or a rate tier |
| `hierarchy_reaches_root` | A parent and child hierarchy has no loops and every node reaches the top |

Arguments for each custom test are in the [package README](https://github.com/devmithun7/edp-data-tests#custom-tests).

## Getting started

**Step 1.** Add the package to your project's `packages.yml`. It installs dbt_expectations and dbt_utils as well:

```yaml
packages:
  - git: "https://github.com/devmithun7/edp-data-tests.git"
    revision: "0.2.0"
```

**Step 2.** Add the time zone variable to `dbt_project.yml`. The dbt_expectations freshness tests need it:

```yaml
vars:
  "dbt_date:time_zone": "America/New_York"
```

**Step 3.** Install and run:

```bash
dbt deps
dbt build
```

You need dbt 1.10.5 or later, because test inputs go under `arguments:`.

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
| **History integrity** | SCD2 versions don't overlap and the current row rules hold | See [SCD2 dimensions](#scd2-dimensions) |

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
| **Volume anomalies** | Daily rows or totals don't jump unexpectedly | `expect_column_values_to_be_within_n_moving_stdevs`. See [volume checks](#volume-checks-rolling-benchmark) |

### Aggregates

| Check | What it covers | Test |
|---|---|---|
| **Reporting grain** | One row per combination of reporting keys | `expect_compound_columns_to_be_unique` |
| **Reconciliation by group** | Counts and totals per group match the detail rows. Matching only the grand total can hide amounts in the wrong group | `expect_table_aggregation_to_equal_other_table` with `group_by` |
| **Metric accuracy** | Sums, ratios, averages and distinct counts follow their definitions | dbt unit tests, `expression_is_true` |
| **Period coverage** | No expected periods are missing | `expect_row_values_to_have_data_for_every_n_datepart` |

## Special cases

### Volume checks: rolling benchmark

Each day's number (row count or total) is compared with what's normal for that table, based on the 7 days before it. This replaces comparing each day only with the day before.

**How it compares**

1. Take the 7 days before. For example: 98, 102, 100, 97, 103, 99, 101 rows
2. Average them. That's normal: 100
3. Work out how far those days usually are from normal (the standard deviation). Here it's about 2
4. Divide the day's gap from normal by that typical gap. Above 3, the test fails

| Day's rows | Gap from normal | Gap ÷ typical gap | Result |
|---|---|---|---|
| 103 | 3 | 1.5 | Pass |
| 160 | 60 | 30 | Fail |

**Why not compare with the day before**

| | Day before only | Rolling benchmark |
|---|---|---|
| Compared with | Yesterday | The 7 days before |
| Allowed change | A fixed percent picked by hand | 3 times the table's own typical gap |
| Day after a bad day | Fails too, because it's compared with the bad day | Passes, because it's compared with the 7 day normal |

**Facts** keep their old dates, so the test goes straight on the model:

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

**Full load dimensions** only hold today's data, so they get two checks:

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

**Good to know**

* Today's date is skipped, because it may still be loading. That's why the daily count is stored against yesterday, so the latest load gets checked on the same run.
* The benchmark needs 7 days of data before it can flag anything.
* `delete+insert` replaces the count if the job runs twice in a day, instead of adding a second row.
* Start with `severity: warn` for 2 to 4 weeks, adjust the limit if it's noisy, then switch to error.

### SCD2 dimensions

**Test the source first.** The source used to find changes for the current row must not have duplicate keys. If it does, the SCD2 build can fail with a merge error, or it can pass and write two current rows for the same key. Run with `dbt build`, so a failing source test stops the SCD2 model from being built.

| # | SCD2 check | Test | Config |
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
| 10 | No overlaps or gaps between versions | dbt_utils `mutually_exclusive_ranges`, because dbt_expectations has none | `lower_bound_column: <valid_from>`<br>`upper_bound_column: "coalesce(<valid_to>, date '9999-12-31')"`<br>`partition_by: <natural_key>`<br>`gaps: not_allowed` |
| 11 | Fact rows point at the version valid at the event time | edp_data_tests `value_in_matched_range`, because neither library has one | On the fact's `<fact_key>`<br>`to: ref("<scd2_model>")`<br>`field: <surrogate_key>`<br>`value_column: <event_time>`<br>`lower_bound_column: <valid_from>`<br>`upper_bound_column: <valid_to>` |

All tests are dbt_expectations unless the row says otherwise.

## Writing and organising tests

### Where tests live

Keep tests out of `models/schema.yml` and put them under `tests/`, grouped by domain and layer:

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

A model can appear in only one YAML file in the project. If it's already in `models/schema.yml`, move its whole entry (description, columns, contract) into the file under `tests/`. Otherwise dbt stops with a "found two schema.yml entries" error.

### One file per model or one per layer

| Option | Example | Good for |
|---|---|---|
| One file per model | `tests/cm360/facts/<model_name>.yml` | Finding a model's tests quickly, and fewer merge conflicts when several people edit tests |
| One file per layer | `tests/cm360/facts/_facts.yml` | Fewer files, and every model in the layer seen in one place |

Both use the same YAML. A per layer file just lists more than one model:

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

### Test settings

| Setting | What it does | Example |
|---|---|---|
| `severity` | Makes a failing test an error, which stops `dbt build`, or a warning, which doesn't | `severity: warn` |
| `warn_if` | Number of failing rows that gives a warning | `warn_if: ">0"` |
| `error_if` | Number of failing rows that gives an error. It's ignored when `severity` is `warn` | `error_if: ">10"` |
| `store_failures` | Saves the failing rows in the database. Each run replaces the last run's rows | `store_failures: true` |
| `store_failures_as` | Saves them as a `table`, `view` or `ephemeral`. It takes precedence over `store_failures` | `store_failures_as: view` |
| `limit` | Caps the number of failing rows returned. The failure count is capped too, so keep it above `error_if` | `limit: 1000` |
| `tags` | Groups tests so a set can run on its own | `tags: ["scd2"]` |
| `enabled` | Turns a test on or off | `enabled: false` |
| `schema` | Schema for stored failures. dbt adds it to your target schema, so `dbt_test_audit` becomes `<target_schema>_dbt_test_audit` | `schema: dbt_test_audit` |

Set them on one test under `config:`:

```yaml
- dbt_expectations.expect_column_values_to_not_be_null:
    config:
      severity: error
      warn_if: ">0"
      error_if: ">10"
      store_failures_as: view
```

Or for a whole folder in `dbt_project.yml`:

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

### Running tests

```bash
dbt test --select tag:cm360                      # one domain
dbt test --select path:tests/cm360/dimensions    # one layer
dbt build --select tag:finance                   # build and test one domain
```

## Moving from the current QA framework

How each check type in the current QA framework is done in this framework. Values in angle brackets are placeholders. `severity`, `warn_if` and `error_if` go under `config:`, and everything else goes under `arguments:`.

| QA framework check | dbt_expectations test | dbt_utils test | Config |
|---|---|---|---|
| NULL_CHECK | `expect_column_values_to_not_be_null` | `not_null_proportion` | `warn_if: ">0"`<br>`error_if: ">1"` |
| DUPLICATE_CHECK | `expect_column_values_to_be_unique` | `unique_combination_of_columns` | None needed. Fails on any duplicate |
| FRESHNESS | `expect_row_values_to_have_recent_data` | `recency` | `datepart: day`<br>`interval: 1`<br>`severity: warn`<br>Add a second copy with `interval: 2` for the error |
| ROW_COUNT on dimensions | `expect_table_row_count_to_equal_other_table`, plus the rolling benchmark on daily counts | `equal_rowcount` | `compare_model: source("<source_name>", "<source_table>")`<br>See [volume checks](#volume-checks-rolling-benchmark) |
| DISTINCT_CHECK | `expect_column_distinct_count_to_equal_other_table` | `cardinality_equality` | `compare_model: source("<source_name>", "<source_table>")`<br>`compare_column_name: <source_key>` |
| BUSINESS_COUNT | The rolling benchmark on daily counts, with the filter in the count | None | Add a filtered count to `daily_row_counts`, for example `count_if(<column> = '<value>')` |
| ROW_COUNT on the fact, by date | `expect_column_values_to_be_within_n_moving_stdevs` | None | `column_name: "1"`<br>`date_column_name: <date_column>`<br>`sigma_threshold: 3`<br>`take_diffs: false`<br>`take_logs: false` |
| SUM_CHECK on the fact, by date | `expect_column_values_to_be_within_n_moving_stdevs` | None | `date_column_name: <date_column>`<br>`sigma_threshold: 3`<br>`take_diffs: false`<br>`take_logs: false` |

## Open decisions

| Decision | Options |
|---|---|
| YAML files in each test folder | One file per model, or one file per layer |
| Which checks stop the build | Which checks are errors (for example keys and referential integrity) and which are warnings |
| Daily counts for full load dimensions | Add the `daily_row_counts` model, or rely only on comparing with the source |
| When volume checks become errors | How many weeks they run as warnings first |

{#
    change_from_previous_day

    For tables with a date column, works out one number per day from measure,
    for example count(*) or sum(spend_amount_usd), and fails for each recent
    day that changed by more than max_change_percent from the calendar day
    before it. A rise and a drop count the same.

    Only the last days_to_check days are tested, counted back from the newest
    date in the data, so old dates don't fail again on every run. Raise it to
    cover any period where old data can still be corrected.

    Also reported: a recent day with no data for the day before, and a day
    whose day before was 0. Neither library has a period over period check.

    Use it on tables that keep their old dates, such as facts and incremental
    models. A full load table only holds today's data, so it has no day before.
#}

{% test change_from_previous_day(
    model,
    date_column,
    measure,
    max_change_percent,
    days_to_check=7,
    row_condition=None
) %}

{% if max_change_percent is none or max_change_percent < 0 %}
    {{ exceptions.raise_compiler_error("change_from_previous_day: max_change_percent must be 0 or more") }}
{% endif %}
{% if days_to_check is not number or days_to_check < 1 %}
    {{ exceptions.raise_compiler_error("change_from_previous_day: days_to_check must be a whole number of 1 or more") }}
{% endif %}

with daily as (

    -- one number per day, for example sum(spend_amount_usd) or count(*)
    select
        cast({{ date_column }} as date) as metric_date,
        {{ measure }} as metric_value
    from {{ model }}
    {%- if row_condition %}
    where {{ row_condition }}
    {%- endif %}
    group by cast({{ date_column }} as date)

),

last_day as (

    select max(metric_date) as max_date
    from daily

),

days_to_test as (

    -- only the most recent days are checked, not the whole history
    select daily.metric_date, daily.metric_value
    from daily
    cross join last_day
    where daily.metric_date > {{ dbt.dateadd('day', -1 * days_to_check, 'last_day.max_date') }}

),

compared as (

    -- each day next to the calendar day before it
    select
        this_day.metric_date,
        this_day.metric_value,
        day_before.metric_value as previous_value,
        case when day_before.metric_date is null then 1 else 0 end as previous_missing
    from days_to_test as this_day
    left join daily as day_before
        on day_before.metric_date = {{ dbt.dateadd('day', -1, 'this_day.metric_date') }}

)

select
    metric_date,
    metric_value,
    previous_value,
    case
        when previous_value <> 0
            then round(100.0 * (metric_value - previous_value) / abs(previous_value), 2)
    end as change_percent,
    case
        when previous_missing = 1 then 'no data for the day before'
        when previous_value = 0   then 'day before was 0'
        else 'changed by more than {{ max_change_percent }}%'
    end as problem
from compared
where previous_missing = 1
   or (previous_value = 0 and metric_value <> 0)
   or (
        previous_value <> 0
        and abs(metric_value - previous_value) * 100.0 / abs(previous_value) > {{ max_change_percent }}
   )

{% endtest %}

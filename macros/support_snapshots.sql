{% macro support_snapshots(changes, months, entity_id, key_prefix) %}
{# Match each cutoff to all eligible changes so entities with no new delta carry forward. #}
with latest as (
    select
        changes.*
        , format_date('%F', months.snapshot_month) as snapshot_month
    from {{ changes }} as changes
    join {{ months }} as months
        on parse_date('%F', changes.update_month) <= months.snapshot_month
    qualify row_number() over (
        partition by changes.{{ entity_id }}, months.snapshot_month
        order by changes.update_month desc
    ) = 1
)

{# Filter deletes after ranking; filtering earlier would revive the preceding version. #}
select
    * except (action, update_month, {{ key_prefix }}_extract_key)
    , {{ monthly_surrogate_key(entity_id, 'snapshot_month') }} as {{ key_prefix }}_snapshot_key
from latest
where action != 'delete'
{% endmacro %}

{% macro current_support_state(snapshots, months, snapshot_key) %}
{# Use the shared cutoff even if this entity has no surviving rows that month. #}
select * except ({{ snapshot_key }})
from {{ snapshots }}
where snapshot_month = (select format_date('%F', max(snapshot_month)) from {{ months }})
{% endmacro %}

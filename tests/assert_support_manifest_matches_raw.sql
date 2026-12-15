with observed as (
    {% for entity in support_entity_schemas() %}
    select '{{ entity }}' as entity, update_month, count(*) as loaded_rows
    from {{ source('support_files', entity) }}
    group by update_month
    {% if not loop.last %} union all {% endif %}
    {% endfor %}
)

, manifest as (
    select entity, update_month, count(*) as file_count, sum(row_count) as declared_rows
    from {{ source('support_files', 'processed_files') }}
    group by entity, update_month
)

select entity, update_month, file_count, declared_rows, coalesce(loaded_rows, 0) as loaded_rows
from manifest
full outer join observed using (entity, update_month)
where coalesce(file_count, 0) != 1 or declared_rows != coalesce(loaded_rows, 0)

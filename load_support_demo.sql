{% macro load_support_demo() %}
    {% if var('support_demo', false) is not sameas true %}
        {{ exceptions.raise_compiler_error('Use --vars with support_demo: true in a development target') }}
    {% endif %}

    {# Only the checked-in fixture inventory is fixed; the models still choose snapshot months at runtime. #}
    {% set fixture_months = {
        'agents': ['2025-01-01', '2025-02-01', '2025-03-01'],
        'contact_centers': ['2025-01-01', '2025-03-01'],
        'service_categories': ['2025-01-01', '2025-02-01', '2025-03-01'],
        'interactions': ['2025-01-01', '2025-02-01', '2025-03-01']
    } %}
    {# Resolve the demo dataset through the same source declaration used by downstream models. #}
    {% set manifest = source('support_files', 'processed_files') %}
    {% do adapter.create_schema(api.Relation.create(database=manifest.database, schema=manifest.schema)) %}

    {% set manifest_queries = [] %}
    {% for entity, fields in support_entity_schemas().items() %}
        {% set entity_queries = [] %}
        {% for month in fixture_months[entity] %}
            {% set baseline = month == '2025-01-01' %}
            {% set seed_name = entity if baseline else entity ~ '_delta_' ~ month[:7] | replace('-', '') %}
            {% set fixture = ref(seed_name) %}
            {# Normalize each seed to the same columns and types as a GCS extract. #}
            {% set entity_query %}
                select
                    {% for field, dtype in fields.items() %}
                    cast(nullif(trim(cast(`{{ field }}` as string)), '') as {{ dtype }}) as `{{ field }}`,
                    {% endfor %}
                    {{ "'init'" if baseline else 'lower(trim(action))' }} as action,
                    date '{{ month }}' as update_month
                from {{ fixture }}
            {% endset %}
            {% do entity_queries.append(entity_query) %}
            {# Expose fixture coverage and row counts without inventing GCS metadata. #}
            {% set manifest_query %}
                select '{{ entity }}' as entity,
                    date '{{ month }}' as update_month,
                    '{{ seed_name }}.csv' as file_name,
                    'seed://{{ seed_name }}.csv' as file_uri,
                    cast(null as int64) as object_generation,
                    count(*) as row_count,
                    cast(null as timestamp) as loaded_at
                from {{ fixture }}
            {% endset %}
            {% do manifest_queries.append(manifest_query) %}
        {% endfor %}
        {# Join the saved SELECTs once, so there's no trailing UNION ALL to trim. #}
        {% set entity_view %}
            create or replace view {{ source('support_files', entity) }} as
            {{ entity_queries | join('\nunion all\n') }}
        {% endset %}
        {% do run_query(entity_view) %}
    {% endfor %}

    {% set manifest_view %}
        create or replace view {{ manifest }} as
        {{ manifest_queries | join('\nunion all\n') }}
    {% endset %}
    {% do run_query(manifest_view) %}
    {% do log('Demo views are ready in ' ~ manifest.database ~ '.' ~ manifest.schema, info=true) %}
{% endmacro %}
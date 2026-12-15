{% macro export_support_report(destination, format='csv') %}
    {# Map supported user inputs to BigQuery format names before rendering SQL. #}
    {% set formats = {'csv': 'CSV', 'json': 'JSON', 'parquet': 'PARQUET'} %}
    {% if format is not string or format | lower not in formats %}
        {{ exceptions.raise_compiler_error('format must be csv, json, or parquet') }}
    {% endif %}
    {% if not modules.re.fullmatch('gs://[a-z0-9._-]+/(?:[A-Za-z0-9._-]+/)+', destination) %}
        {{ exceptions.raise_compiler_error('destination must be a gs:// bucket prefix ending in /') }}
    {% endif %}
    {% set extension = format | lower %}
    {# Give each invocation its own prefix; the wildcard lets BigQuery name the output shards. #}
    {% set uri = destination ~ invocation_id ~ '/support_report-*.' ~ extension %}
    {% do log('Exporting support_report to ' ~ uri, info=true) %}
    {% set sql %}
        export data options (
            uri = {{ uri | tojson }},
            format = '{{ formats[extension] }}',
            overwrite = false{% if extension == 'csv' %}, header = true{% endif %}
        ) as
        select * from {{ ref('support_report') }}
        order by month, contact_center_name, department;
    {% endset %}
    {% do run_query(sql) %}
{% endmacro %}

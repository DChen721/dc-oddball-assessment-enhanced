{{ config(materialized='table') }}

{% set months = var('process_months', []) %}
{% if months is string or months is mapping or months is not sequence %}
    {{ exceptions.raise_compiler_error('process_months must be a list of YYYYMM strings') }}
{% endif %}
{% for month in months %}
    {% if month is not string or not modules.re.fullmatch('[0-9]{4}(0[1-9]|1[0-2])', month) or month[:4] == '0000' %}
        {{ exceptions.raise_compiler_error('process_months must contain YYYYMM strings') }}
    {% endif %}
{% endfor %}

with available as (
    select distinct update_month as snapshot_month
    from {{ source('support_files', 'processed_files') }}
)

{% if months %}
, requested as (
    select distinct parse_date('%Y%m', month) as snapshot_month
    from unnest({{ months | tojson }}) as month
)

select case
    when available.snapshot_month is not null then requested.snapshot_month
    else error(concat('No committed files for ', cast(requested.snapshot_month as string)))
end as snapshot_month
from requested
left join available using (snapshot_month)
{% else %}
select snapshot_month from available
{% endif %}

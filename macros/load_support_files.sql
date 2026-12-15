{% macro support_raw_namespace() %}
    {% set project = var('support_raw_project', target.database) %}
    {% set dataset = var('support_raw_dataset', target.schema ~ '_support_raw') %}
    {% if not modules.re.fullmatch('[A-Za-z0-9-]+', project) or not modules.re.fullmatch('[A-Za-z0-9_]+', dataset) %}
        {{ exceptions.raise_compiler_error('Invalid BigQuery raw project or dataset ID') }}
    {% endif %}
    {{ return(project ~ '.' ~ dataset) }}
{% endmacro %}

{% macro setup_support_inbox(inbox, connection) %}
    {% if not modules.re.fullmatch('gs://[a-z0-9._-]+/(?:[A-Za-z0-9._-]+/)+', inbox) %}
        {{ exceptions.raise_compiler_error('inbox must be a dedicated gs:// bucket prefix ending in /') }}
    {% endif %}
    {% if not modules.re.fullmatch('[A-Za-z0-9-]+[.][A-Za-z0-9-]+[.][A-Za-z0-9_-]+', connection) %}
        {{ exceptions.raise_compiler_error('connection must be PROJECT.LOCATION.CONNECTION') }}
    {% endif %}
    {% set raw = support_raw_namespace() %}
    {% set sql %}
        create external table if not exists `{{ raw }}.support_inbox`
        with connection `{{ connection }}`
        options (object_metadata = 'SIMPLE', uris = [{{ (inbox ~ '*') | tojson }}]);
    {% endset %}
    {% do run_query(sql) %}
    {% do log('Support inbox configured (existing inbox tables are kept): ' ~ raw ~ '.support_inbox', info=true) %}
{% endmacro %}

{% macro support_entity_schemas() %}
    {{ return({
        'agents': {'agent_id': 'string', 'full_name': 'string', 'contact_center_id': 'string', 'hire_date': 'date', 'category_id': 'string'},
        'contact_centers': {'contact_center_id': 'string', 'contact_center_name': 'string', 'location': 'string'},
        'service_categories': {'category_id': 'string', 'category_name': 'string', 'department': 'string'},
        'interactions': {'interaction_id': 'string', 'timestamp': 'timestamp', 'channel': 'string', 'category_id': 'string',
            'agent_id': 'string', 'contact_center_id': 'string', 'interaction_start': 'timestamp', 'agent_resolution_timestamp': 'timestamp',
            'interaction_end': 'timestamp', 'call_duration_minutes': 'float64', 'satisfaction_rating': 'numeric'}
    }) }}
{% endmacro %}

{% macro load_support_files(months=none, plan_only=false) %}
    {% if months is none %}{% set months = [] %}{% endif %}
    {% if months is string or months is mapping or months is not sequence or plan_only is not boolean %}
        {{ exceptions.raise_compiler_error('months must be a list of YYYYMM strings; plan_only must be boolean') }}
    {% endif %}
    {% for month in months %}
        {% if month is not string or not modules.re.fullmatch('[0-9]{4}(0[1-9]|1[0-2])', month) or month[:4] == '0000' %}
            {{ exceptions.raise_compiler_error('months must contain YYYYMM strings') }}
        {% endif %}
    {% endfor %}
    {% set sql = support_load_sql(support_raw_namespace(), months, plan_only) %}
    {% set result = run_query(sql) %}
    {% if result is not none %}
        {% for row in result.rows %}
            {% do log(row[0] ~ ' ' ~ row[1] ~ ' ' ~ row[2] ~ ' ' ~ row[3] ~ ' (rows: ' ~ row[4] ~ ')', info=true) %}
        {% else %}
            {% do log('No matching files to process', info=true) %}
        {% endfor %}
    {% endif %}
{% endmacro %}

{% macro support_load_sql(raw, months, plan_only) %}
{% set entities = support_entity_schemas() %}
{% set match_name = '^(' ~ (entities.keys() | join('|')) ~ ')(_delta_[0-9]{6})?[.]csv$' %}
declare baseline date default date '2025-01-01';
declare requested array<date> default array(
    select distinct parse_date('%Y%m', month_text)
    from unnest(array<string>{{ months | tojson }}) as month_text
);

create table if not exists `{{ raw }}.processed_files` (
    entity string not null,
    update_month date not null,
    file_name string not null,
    file_uri string not null,
    object_generation int64 not null,
    row_count int64 not null,
    loaded_at timestamp not null
);

create temp table discovered as
with csv_files as (
    select uri as file_uri, cast(generation as int64) as object_generation,
        regexp_extract(uri, r'([^/]+)$') as file_name
    from `{{ raw }}.support_inbox`
    where ends_with(uri, '.csv')
)
select *, regexp_extract(file_name, r'^([a-z_]+?)(?:_delta_[0-9]{6})?\.csv$') as entity,
    case when strpos(file_name, '_delta_') = 0 then baseline
         else safe.parse_date('%Y%m', regexp_extract(file_name, r'_delta_([0-9]{6})\.csv$')) end as update_month
from csv_files;

assert not exists (
    select 1 from discovered
    where not regexp_contains(file_name, {{ match_name | tojson }})
       or update_month is null
       or (strpos(file_name, '_delta_') > 0 and update_month <= baseline)
) as 'Inbox CSV names must use ENTITY.csv or ENTITY_delta_YYYYMM.csv with deltas after January 2025';

assert not exists (
    select 1 from discovered group by entity, update_month having count(*) > 1
) as 'Found multiple objects for the same entity/month';

assert not exists (
    select 1 from unnest(requested) as month
    where not exists (select 1 from discovered where update_month = month)
      and not exists (select 1 from `{{ raw }}.processed_files` where update_month = month)
) as 'A requested month has no inbox files or previous load';

{# Compare object identity with the manifest before reading any CSV contents. #}
create temp table load_plan as
select d.*, p.row_count,
    case when p.entity is null then 'pending'
         when p.file_uri = d.file_uri and p.object_generation = d.object_generation then 'skipped'
         else 'changed' end as file_status
from discovered as d
left join `{{ raw }}.processed_files` as p using (entity, update_month)
where array_length(requested) = 0 or d.update_month = baseline or d.update_month in unnest(requested);

assert not exists (select 1 from load_plan where file_status = 'changed')
    as 'An object differs from the committed version; replay corrected history into a fresh raw dataset';

assert not exists (
    select 1 from load_plan as p where p.file_status = 'pending'
        and exists (select 1 from `{{ raw }}.processed_files` where update_month = p.update_month)
) as 'Late file for an already committed month; replay into a fresh raw dataset';

{# Check continuity across previously committed files and this run's selection. #}
create temp table covered as
select entity, update_month from `{{ raw }}.processed_files`
union distinct select entity, update_month from load_plan;

assert (select count(distinct entity) from covered where update_month = baseline) = {{ entities | length }}
    as 'The first load requires all four January baseline files';

assert not exists (
    select 1
    from unnest(generate_date_array(baseline, (select max(update_month) from covered), interval 1 month)) as month
    where not exists (select 1 from covered where update_month = month)
) as 'A selected batch skips an earlier month; load the missing month first';

{# The preview still checks the plan, but omits all CSV loading and publishing SQL. #}
{% if not plan_only %}
{% for entity, fields in entities.items() %}
create table if not exists `{{ raw }}.{{ entity }}` (
    {% for name, dtype in fields.items() %}`{{ name }}` {{ dtype }}, {% endfor %}
    action string not null, update_month date not null
);
create temp table stage_{{ entity }} as select * from `{{ raw }}.{{ entity }}` where false;
{% endfor %}
create temp table batch_manifest as select * from `{{ raw }}.processed_files` where false;

{# BigQuery loops over the discovered months at execution; Jinja expands the known entities. #}
for batch in (select distinct update_month from load_plan where file_status = 'pending' order by update_month) do
    {% for entity in entities %}truncate table stage_{{ entity }};{% endfor %}
    truncate table batch_manifest;

    for file in (select * from load_plan where file_status = 'pending' and update_month = batch.update_month order by entity) do
        begin
            declare loaded_rows int64;
            declare header_rows int64;
            declare is_delta bool default batch.update_month != baseline;
            drop table if exists _SESSION.support_csv;
            case file.entity
            {% for entity, fields in entities.items() %}
            {# Load by position as strings so the header can be checked before typed insertion. #}
            {% set header %}{% for name in fields %}coalesce(`{{ name }}`, '') = '{{ name }}'{{ ' and ' if not loop.last }}{% endfor %}{% endset %}
            when '{{ entity }}' then
                execute immediate format('''
                    load data into temp table support_csv (
                        {% for name in fields %}`{{ name }}` string{{ ', ' if not loop.last }}{% endfor %}%s
                    ) from files (format = 'CSV', uris = [%T], allow_quoted_newlines = true)
                ''', if(is_delta, ', action string', ''), file.file_uri);
                execute immediate format('''
                    select countif({{ header }}%s) from _SESSION.support_csv
                ''', if(is_delta, " and coalesce(action, '') = 'action'", '')) into header_rows;
                assert header_rows = 1 as 'CSV is missing its expected header or columns are out of order';
                execute immediate format('''
                    insert into stage_{{ entity }} ({% for name in fields %}`{{ name }}`, {% endfor %}action, update_month)
                    select {% for name, dtype in fields.items() %}cast(nullif(trim(`{{ name }}`), '') as {{ dtype }}), {% endfor %}
                        %s, @month
                    from _SESSION.support_csv
                    where not ({{ header }}%s)
                ''', if(is_delta, "lower(nullif(trim(action), ''))", "'init'"),
                     if(is_delta, " and coalesce(action, '') = 'action'", ''))
                using batch.update_month as month;
                set loaded_rows = @@row_count;
                assert not exists (
                    select 1 from stage_{{ entity }} group by `{{ fields | first }}`
                    having `{{ fields | first }}` is null or count(*) > 1
                ) as 'Missing or duplicate entity ID within the extract';
                assert not exists (
                    select 1 from stage_{{ entity }}
                    where is_delta and coalesce(action, '') not in ('add', 'update', 'delete')
                ) as 'Unsupported delta action';
            {% endfor %}
            end case;
            insert into batch_manifest values (file.entity, batch.update_month, file.file_name, file.file_uri,
                file.object_generation, loaded_rows, current_timestamp());
        exception when error then
            raise using message = concat('File ', file.file_name, ': ', @@error.message);
        end;
    end for;

    {# Publish raw rows and the manifest together, atomically for this month. #}
    begin transaction;
    assert not exists (select 1 from `{{ raw }}.processed_files` where update_month = batch.update_month)
        as 'This month was committed by another run; retry after that run finishes';
    {% for entity, fields in entities.items() %}
    insert into `{{ raw }}.{{ entity }}` ({% for name in fields %}`{{ name }}`, {% endfor %}action, update_month)
        select {% for name in fields %}`{{ name }}`, {% endfor %}action, update_month from stage_{{ entity }};
    {% endfor %}
    insert into `{{ raw }}.processed_files` select * from batch_manifest;
    commit transaction;
end for;
{% endif %}

select p.update_month, p.entity, p.file_name,
    {% if plan_only %}p.file_status{% else %}if(p.file_status = 'pending', 'committed', p.file_status){% endif %} as status,
    m.row_count
from load_plan as p
left join `{{ raw }}.processed_files` as m using (entity, update_month)
order by p.update_month, p.entity;
{% endmacro %}

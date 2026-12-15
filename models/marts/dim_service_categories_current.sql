{{ config(materialized='table') }}

{{ current_support_state(ref('int_service_categories'), ref('int_snapshot_months'), 'category_snapshot_key') }}

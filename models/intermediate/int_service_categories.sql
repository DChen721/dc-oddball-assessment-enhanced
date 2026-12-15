{{ config(materialized='table') }}

{{ support_snapshots(ref('stg_service_categories'), ref('int_snapshot_months'), 'category_id', 'category') }}

{{ config(materialized='table') }}

{{ support_snapshots(ref('stg_interactions'), ref('int_snapshot_months'), 'interaction_id', 'interaction') }}

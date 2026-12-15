{{ config(materialized='table') }}

{{ current_support_state(ref('int_interactions'), ref('int_snapshot_months'), 'interaction_snapshot_key') }}

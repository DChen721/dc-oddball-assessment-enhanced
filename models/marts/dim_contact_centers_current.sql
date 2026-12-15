{{ config(materialized='table') }}

{{ current_support_state(ref('int_contact_centers'), ref('int_snapshot_months'), 'contact_center_snapshot_key') }}

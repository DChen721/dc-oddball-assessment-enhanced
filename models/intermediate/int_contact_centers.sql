{{ config(materialized='table') }}

{{ support_snapshots(ref('stg_contact_centers'), ref('int_snapshot_months'), 'contact_center_id', 'contact_center') }}

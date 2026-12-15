{{ config(materialized='table') }}

{{ support_snapshots(ref('stg_agents'), ref('int_snapshot_months'), 'agent_id', 'agent') }}

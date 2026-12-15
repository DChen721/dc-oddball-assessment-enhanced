{{ config(materialized='table') }}

{{ current_support_state(ref('int_agents'), ref('int_snapshot_months'), 'agent_snapshot_key') }}

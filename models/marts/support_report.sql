{{
    config(
        materialized='table'
    )
}}

/* import ctes */

with contact_centers as (

  select * from {{ ref('dim_contact_centers_current') }}

)

, service_categories as (

  select * from {{ ref('dim_service_categories_current') }}

)

, interactions as (

  select * from {{ ref('fct_interactions_current') }}

)
/* final cte */

, final as (

  select
    date_trunc(date(interactions.interaction_start, 'America/New_York'), month) as month
    , contact_centers.contact_center_name
    , coalesce(service_categories.department, 'Unknown') as department
    , count(*) as total_interactions
    , countif(interactions.channel = 'phone') as total_calls
    , sum(if(interactions.channel = 'phone', interactions.call_duration_minutes, null)) as total_call_duration
  from interactions
  left join contact_centers using(contact_center_id)
  left join service_categories using(category_id)
  group by all

)

select * from final

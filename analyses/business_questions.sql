-- 1. What were the total interactions per contact center in Q1 2025?
select
    contact_center_name
    , sum(total_interactions) as total_interactions
from {{ ref('support_report') }}
where month >= date '2025-01-01' and month < date '2025-04-01'
group by contact_center_name
order by total_interactions desc, contact_center_name;

-- 2. Which Q1 month had the highest total interaction volume?
select
    month
    , sum(total_interactions) as total_interactions
from {{ ref('support_report') }}
where month >= date '2025-01-01' and month < date '2025-04-01'
group by month
order by total_interactions desc, month;

-- 3. Which contact center had the longest average phone call in Q1?
-- All Q1 phone calls have a recorded duration, so total_calls is the denominator.
select
    report.contact_center_name
    , sum(report.total_calls) as total_calls
    , sum(report.total_call_duration) as total_call_minutes
    , safe_divide(sum(report.total_call_duration), sum(report.total_calls)) as avg_call_minutes
from {{ ref('support_report') }} as report
where report.month >= date '2025-01-01' and report.month < date '2025-04-01'
group by report.contact_center_name
having sum(report.total_calls) > 0
order by avg_call_minutes desc, report.contact_center_name;

-- What contributed to Boston's average? Summarize the underlying calls by agent.
select
    interactions.agent_id
    , agents.full_name
    , count(*) as total_calls
    , min(interactions.call_duration_minutes) as min_call_minutes
    , max(interactions.call_duration_minutes) as max_call_minutes
    , avg(interactions.call_duration_minutes) as avg_call_minutes
    , countif(timestamp_diff(cast(interactions.interaction_end as timestamp), cast(interactions.agent_resolution_timestamp as timestamp), second) = 300) as calls_ending_five_minutes_after_resolution
from {{ ref('fct_interactions_current') }} as interactions
left join {{ ref('dim_agents_current') }} as agents using (agent_id)
where interactions.contact_center_id = 'CC001'
    and interactions.channel = 'phone'
    and date(interactions.timestamp, 'America/New_York') >= date '2025-01-01'
    and date(interactions.timestamp, 'America/New_York') < date '2025-04-01'
group by interactions.agent_id, agents.full_name
order by total_calls desc, interactions.agent_id;

-- Proxy for work time: elapsed time to resolution, tracked separately by channel.
with resolution_times as (
    select
        agent_id
        , channel
        , timestamp_diff(cast(agent_resolution_timestamp as timestamp), cast(interaction_start as timestamp), second) as resolution_seconds
    from {{ ref('fct_interactions_current') }}
    where date(timestamp, 'America/New_York') >= date '2025-01-01'
        and date(timestamp, 'America/New_York') < date '2025-04-01'
)

select
    agent_id
    , channel
    , count(*) as total_interactions
    , countif(resolution_seconds >= 0) as valid_resolution_times
    , avg(if(resolution_seconds >= 0, resolution_seconds / 60.0, null)) as avg_elapsed_to_resolution_minutes
from resolution_times
group by agent_id, channel
order by agent_id, channel;

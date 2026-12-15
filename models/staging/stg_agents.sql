select
    * except (update_month)
    , format_date('%F', update_month) as update_month
    , {{ monthly_surrogate_key('agent_id', "format_date('%F', update_month)") }} as agent_extract_key
from {{ source('support_files', 'agents') }}

select
    * except (update_month)
    , format_date('%F', update_month) as update_month
    , {{ monthly_surrogate_key('interaction_id', "format_date('%F', update_month)") }} as interaction_extract_key
from {{ source('support_files', 'interactions') }}

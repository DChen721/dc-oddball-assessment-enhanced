select
    * except (update_month)
    , format_date('%F', update_month) as update_month
    , {{ monthly_surrogate_key('contact_center_id', "format_date('%F', update_month)") }} as contact_center_extract_key
from {{ source('support_files', 'contact_centers') }}

select
    * except (update_month)
    , format_date('%F', update_month) as update_month
    , {{ monthly_surrogate_key('category_id', "format_date('%F', update_month)") }} as category_extract_key
from {{ source('support_files', 'service_categories') }}

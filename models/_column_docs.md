{% docs agent_id %}
Identifier used to match the same support agent across extracts.
{% enddocs %}

{% docs agent_full_name %}
Agent's full name as supplied by the source.
{% enddocs %}

{% docs agent_contact_center_id %}
Identifier of the contact center to which the agent is assigned.
{% enddocs %}

{% docs agent_hire_date %}
Calendar date on which the agent was hired.
{% enddocs %}

{% docs agent_category_id %}
Identifier of the service category to which the agent is assigned.
{% enddocs %}

{% docs contact_center_id %}
Identifier used to match the same contact center across extracts.
{% enddocs %}

{% docs contact_center_name %}
Display name of the contact center as supplied by the source.
{% enddocs %}

{% docs contact_center_location %}
Geographic location of the contact center as supplied by the source.
{% enddocs %}

{% docs service_category_id %}
Identifier used to match the same service category across extracts.
{% enddocs %}

{% docs service_category_name %}
Display name of the service category.
{% enddocs %}

{% docs service_category_department %}
Department responsible for the service category.
{% enddocs %}

{% docs interaction_id %}
Identifier used to match the same support interaction across extracts.
{% enddocs %}

{% docs interaction_timestamp %}
UTC timestamp on the source record. It can change in a delta while the interaction start remains unchanged.
{% enddocs %}

{% docs interaction_channel %}
Support channel through which the interaction was received, such as phone or web.
{% enddocs %}

{% docs interaction_category_id %}
Identifier of the service category assigned to the interaction.
{% enddocs %}

{% docs interaction_agent_id %}
Identifier of the agent associated with the interaction.
{% enddocs %}

{% docs interaction_contact_center_id %}
Identifier of the contact center associated with the interaction.
{% enddocs %}

{% docs interaction_start %}
UTC timestamp when the interaction began.
{% enddocs %}

{% docs interaction_agent_resolution_timestamp %}
UTC timestamp when the agent recorded the interaction as resolved.
{% enddocs %}

{% docs interaction_end %}
UTC timestamp when the interaction ended, if recorded.
{% enddocs %}

{% docs interaction_call_duration_minutes %}
Call duration in minutes as supplied by the source; may be null if unavailable.
{% enddocs %}

{% docs interaction_satisfaction_rating %}
Numeric customer satisfaction rating. Blank source ratings are converted to null.
{% enddocs %}

{% docs extract_action %}
Change operation. The January baseline is labeled `init`; delta operations are trimmed and lowercased.
{% enddocs %}

{% docs update_month %}
First day of the source extract month as a `YYYY-MM-DD` string. Identifies the January baseline or a later change batch, and can differ from the month of the underlying event or the reporting snapshot.
{% enddocs %}

{% docs snapshot_month %}
First day of the reporting snapshot month as a `YYYY-MM-DD` string. January 2025 reflects the initial baseline; later snapshots reflect the state after applying changes through the reporting month.
{% enddocs %}

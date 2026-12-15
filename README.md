# dc-oddball-assessment

A browser-only dbt and BigQuery pipeline that applies monthly support extracts and builds `support_report` from a shared as-of month. No Python runtime or shell is required.

## Interview demo in dbt Studio (no Cloud Storage)

Use a BigQuery development target. Paste these commands into the **Studio Command bar**, one at a time:

```text
dbt seed --select path:seeds --no-defer
dbt run-operation load_support_demo --no-defer --vars '{"support_demo":true}'
dbt build --select +support_report +dim_agents_current assert_support_manifest_matches_raw --no-defer --vars '{"support_demo":true,"process_months":["202502","202503"]}'
```

The first command loads the checked-in CSVs. The second creates views in `<target_dataset>_support_demo_raw` shaped like the production inputs. The third builds and tests the same models as the GCS workflow. It builds both February and March snapshots from the full change history and leaves the current marts and `support_report` at March. Open `support_report` in BigQuery Studio to show the final table; no export is required.

**What to show:** In `macros/support_snapshots.sql`, point out the rule that all four entities share: pick the latest change as of the requested month, then drop it if it was a delete. Accounting (`ACCT`) is present in February and absent in March; interaction `INT1007` stays in the data and rolls up under `Unknown` in the March-cutoff report. Contact centers also carry forward into February even though there is no February contact-center file.

The demo uses a fixed inventory of repository fixtures. Cloud Storage file discovery and skip-by-generation are part of the optional ingestion route below.

## Optional: export `support_report` to Cloud Storage

This works after either build path. You only need a destination bucket; no inbox, CSV upload, or BigQuery Cloud Resource connection is required.

1. In **Google Cloud Console → Cloud Storage → Buckets**, create or choose a destination bucket in a location compatible with the BigQuery dataset that holds `support_report`. Use a prefix such as `support/exports/`; you don't need to create the folder ahead of time.
2. Give the identity that runs dbt permission to create BigQuery jobs and read/export `support_report`, plus the [required Cloud Storage permissions](https://cloud.google.com/bigquery/docs/exporting-data#required_permissions) on the destination bucket. A bucket-level **Storage Object Admin** grant on a dedicated export bucket is one option. For Studio, use the BigQuery identity configured for your development credentials; for a deploy job, use its deployment identity.
3. After the build passes, use the **same Studio development target** and run:

   ```text
   dbt run-operation export_support_report --no-defer --args '{"destination":"gs://BUCKET/support/exports/"}'
   ```

   Replace `BUCKET` and keep the trailing `/`. The default is CSV with a header. Add `"format":"json"` for newline-delimited JSON or `"format":"parquet"` for Parquet. This exports the report as it currently exists; it does not load files, build models, or change the cutoff.
4. After the command succeeds, follow the `Exporting support_report to ...` path in the dbt log. Open that unique run folder in Cloud Storage and download the `support_report-*` file(s).

<details>
<summary>Optional: Cloud Storage ingestion and scheduled deploy job</summary>

### One-time ingestion setup in Google Cloud Console

1. In **Cloud Storage → Buckets**, create or choose a bucket in a location compatible with the BigQuery dataset. Upload the 11 CSV fixtures from `seeds/` into a dedicated folder such as `support/inbox/`. Keep exports in a separate prefix. The filenames are `ENTITY.csv` for the January baseline and `ENTITY_delta_YYYYMM.csv` for deltas. Upload all of a month's files before running the job.
2. In **BigQuery → Explorer**, create a raw dataset in the same location as your dbt target. By default dbt looks for `<target_dataset>_support_raw` in the target project. If you used the old Python loader, choose a **fresh raw dataset**; the new manifest tracks Cloud Storage object generations. Use the `support_raw_project` or `support_raw_dataset` dbt variables on each command if you override the defaults.
3. In **BigQuery → Explorer → Add data → Connections to external data sources**, create a **Cloud Resource** connection in the raw dataset's location. Grant its service account **Storage Object Viewer** on the inbox bucket. The dbt development and deploy identities also need access to use the connection, run BigQuery jobs, create/write tables in the raw and model datasets, and read/list the inbox objects for CSV loads.
4. Register the inbox once per raw dataset using the **Studio Command bar** or the deploy environment if it has a different raw dataset. The command leaves an existing inbox table in place.

   ```text
   dbt run-operation setup_support_inbox --args '{"inbox":"gs://BUCKET/support/inbox/","connection":"PROJECT.LOCATION.CONNECTION"}'
   ```

### Reproduce March 2025 in Studio

Run these commands in order. Optionally preview the load first by passing `"plan_only":true` in the load arguments. The loader adds the January baseline automatically. The build pins the report to March and still uses the January and February changes.

```text
dbt run-operation load_support_files --args '{"months":["202502","202503"]}'
dbt build --select +support_report +dim_agents_current --vars '{"process_months":["202503"]}'
```

### Schedule a deploy job

After configuring the deploy environment's inbox and merging the project changes, open **Orchestration → Jobs → your deploy job → Settings → Edit → Commands**. Add load and build as separate steps. The load defaults to all discovered months; the build defaults to all committed months. Add export as a third step if you want file delivery and have configured the destination as described above. If loading or tests fail, dbt skips export.

```text
dbt run-operation load_support_files
dbt build --select +support_report +dim_agents_current
dbt run-operation export_support_report --args '{"destination":"gs://BUCKET/support/exports/"}'
```

- An absent entity file means no changes for that entity. If no entity changed, upload a header-only delta to advance the month. Gaps are rejected, and each update row should contain the full replacement record.
- Run one load at a time per raw dataset and treat uploaded files as immutable. `processed_files` records the URI, object generation, row count, and load time in the same transaction as the month's rows. Reruns skip the same object generations. Replaced or late files for a committed month require replay into a fresh raw dataset. Check job logs for failed steps and the manifest for committed files.
- Use a development or dedicated replay target for a historical cutoff: the build replaces the snapshot tables and current marts in its target.

</details>

## Business answers

To reproduce these answers after either build path, compile `analyses/business_questions.sql` in Studio and run the compiled statements in BigQuery Studio. Use the same development target that built the report. The first three statements query `support_report`; the last two use the current interaction fact.

1. **Q1 interactions by center:** Boston MA NE **13**, Atlanta GA SE **8**, and Richmond VA E **7**. These are sums of `total_interactions` across the report's month and department rows for each center.
2. **Highest-volume month: February**, with **11** interactions versus **7** in January and **10** in March. The report assigns months using the source `timestamp` in `America/New_York`, which observes daylight saving time. This field can change in a delta; use `interaction_start` instead if the business wants to measure intake by when the interaction actually began.
3. **Longest average phone call: Boston, 12.73 minutes** (140 phone minutes across 11 calls), versus 12.40 in Richmond and 10.80 in Atlanta. Divide report phone minutes by the number of calls; averaging the report's subgroup totals weights each subgroup equally. All 21 Q1 phone calls had a recorded duration.

   **What may explain Boston's average?** Sarah Johnson handled five of Boston's 11 calls. Her calls lasted 14–21 minutes and averaged 18 minutes. All five ended five minutes after the recorded resolution, as did one other Boston call. These intervals help explain the higher measured duration, but the timestamps don't show whether the agent was wrapping up, waiting, or doing something else.

   **How to measure agent work time:** Use elapsed time from interaction start to recorded resolution as a proxy, summarized by agent and channel. Publish valid-record counts and flag missing or negative intervals. For active work time, capture agent-state events and sum active handling and after-contact work separately from queue, hold, and customer wait time.

The report uses the end-of-March dimension state. Interactions referencing a deleted category are retained and reported under `Unknown`.

# purge-identity-photos (Edge Function, Deno / TypeScript)

Retention job for the handover **Borrower face photo and ID photo** (plan section 10). Build 0.7.

- Due: the pickup record of a booking that is `completed`, was settled more than `id_photo_retention_days`
  ago (admin setting, 30 days, approved by the supervisor on 3 Dec 2026), and never had a dispute,
  an escalation, a damage report, a receipt concern or an overdue flag. Disputed bookings keep their evidence.
- The function lists what is due (`service_identity_photos_due`, service role only), removes the two files
  per record from the private `handover` bucket through the Storage API, then marks the rows
  (`service_mark_identity_purged`, which also logs the run for the admin overview). Item and return photos stay.
- Called daily by `.github/workflows/retention.yml`. Run it by hand from the Actions tab (workflow_dispatch).

## Deploy (Mohan, once per project)
```bash
supabase secrets set CRON_SECRET=<random, at least 16 characters> --project-ref <ref>
supabase functions deploy purge-identity-photos --project-ref <ref>
```
Then add the same value as the GitHub secret `RETENTION_CRON_SECRET`. The workflow sends the project's anon key
as the bearer token (so the default JWT check passes) and the secret in `x-cron-secret`.

# Edge Function `ops-check`

The daily operations check. Returns `service_ops_status()`: the twelve Release checks of the admin page plus
operational alerts, and one level `ok`, `warn` or `fail`.

| Alert | Level | Meaning |
| --- | --- | --- |
| `job_failures` | fail | a scheduled job raised an error in the last 24 hours (job-failure alert) |
| `jobs_stalled` | warn | expiry, overdue or reminder job has not run for 3 hours (pg_cron stopped, project paused) |
| `delivery_failures` | warn | 5 or more push or e-mail deliveries failed for good in 24 hours |
| `delivery_stuck` | fail | push or e-mail messages waited for more than an hour, or were given up after a day |
| `gateway_refunds` | warn | eSewa payments marked `refund_due` (refund by hand) |
| `payments_waiting` | warn | QR payment proofs waiting more than 24 hours |
| `open_reports` | warn | open listing, user or chat-message reports |
| `complaints_open` | warn, fail | complaints without an answer; fail when one is past its deadline |

Called by `.github/workflows/ops-check.yml` every day at 03:00 UTC (08:45 in Kathmandu) with the anon key and the
`x-cron-secret` header (the same `CRON_SECRET` as `purge-identity-photos`). Every alert and every
failed check opens or updates the GitHub issue "Rental needs attention", assigned to the repository owner
(`tools/ops_alerts.mjs`). On `fail` the workflow fails as well.
No personal data is returned.

```bash
supabase functions deploy ops-check --project-ref <ref>
```

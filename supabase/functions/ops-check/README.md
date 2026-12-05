# Edge Function `ops-check` (Build 1.6)

The daily operations check. Returns `service_ops_status()`: the eleven Release checks of the admin page plus
operational alerts, and one level `ok`, `warn` or `fail`. Owner: Mohan.

| Alert | Level | Meaning |
| --- | --- | --- |
| `job_failures` | fail | a scheduled job raised an error in the last 24 hours (job-failure alert) |
| `jobs_stalled` | warn | expiry, overdue or reminder job has not run for 3 hours (pg_cron stopped, project paused) |
| `delivery_failures` | warn | 5 or more push or e-mail deliveries failed for good in 24 hours |
| `gateway_refunds` | warn | eSewa payments marked `refund_due` (refund by hand) |
| `payments_waiting` | warn | QR payment proofs waiting more than 24 hours |
| `open_reports` | warn | open listing, user or chat-message reports |

Called by `.github/workflows/ops-check.yml` every day at 03:00 UTC (08:45 in Kathmandu) with the anon key and the
`x-cron-secret` header (the same `CRON_SECRET` as `purge-identity-photos`). On `fail` the workflow fails, which
e-mails the repository owner, and opens or updates the GitHub issue "Daily operations check failed".
No personal data is returned.

```bash
supabase functions deploy ops-check --project-ref <ref>
```

# Backup and restore

**Owner: Mohan.** The Supabase free tier keeps no backups, so `.github/workflows/backup-db.yml` takes one every
Saturday at 20:00 UTC (Sunday morning in Nepal) and on demand (Actions > Backup database > Run workflow).

## What is backed up

The demo database, as three files from the Supabase CLI (`supabase db dump`), following Supabase's guide "Backup and
restore using the CLI":

| File | Contains |
| --- | --- |
| `roles.sql` | Custom database roles |
| `schema.sql` | Every schema the project created: `public`, `rental_private` (job log, plain code secret if Vault is off), triggers, functions, policies, grants |
| `data.sql` | Table data as `COPY`, including `auth.users` (accounts) and `storage.objects` (file **metadata**) |
| `taken_at.txt` | Time of the dump (UTC) |

The workflow checks that the files are not empty and contain the bookings table, the `rental_private` schema and booking
data, then uploads `rental-backup.tar.gz` as a private artifact kept 30 days.

**Not in the backup:** the files in Storage (item photos, ID photos, payment proofs, handover photos), the Vault secret
value, Edge Function secrets and Auth settings. For the prototype this is accepted: item photos can be re-uploaded,
private photos are short-lived evidence (handover ID photos are deleted after 30 days anyway), and the handover code
secret only matters for codes not yet used (an admin can reset a code). Real operation needs Supabase Pro (daily
backups and point-in-time recovery) or a Storage copy job: listed in `limitations-and-future-work.md`.

## Restore (into a new, empty project)

1. Create a new free project (for example `rental-restore-test`), enable **pg_cron**.
2. Download and unpack the artifact: `tar xzf rental-backup.tar.gz` (folder `backup/`).
3. Restore in one transaction with the new project's **Session pooler** connection string:
   ```bash
   psql --single-transaction --variable ON_ERROR_STOP=1 \
     --file backup/roles.sql --file backup/schema.sql \
     --command 'SET session_replication_role = replica' \
     --file backup/data.sql \
     --dbname "postgresql://postgres.<ref>:<password>@aws-0-<region>.pooler.supabase.com:5432/postgres"
   ```
   (`session_replication_role = replica` stops triggers and foreign-key checks while the data loads, as in Supabase's guide.)
4. Recreate what is not in the dump: `supabase functions deploy delete-user` and `purge-identity-photos`,
   `supabase secrets set CRON_SECRET=...`; the pg_cron schedules (run the last `DO` block of
   `20261210010000_phase4_jobs_and_notifications.sql` again); the handover secret: run
   `20261217020000_phase5_vault_move_fix.sql` again (it copies the restored plain secret into Vault), or reset
   open handover codes from the admin Disputes screen.
5. Point a debug build of the app at the restored project (`env/restore.json`, git-ignored) and check: sign in as
   `borrower@sapati.test`, My bookings shows the same bookings; the admin panel Release checks has no red line.

## Restore test record

The plan asks to test a restore once. Fill this in when it is done and note the run in `docs/team/mohan/EVIDENCE.md` (keep screenshots on the team drive).

| Date | Backup (run id) | Restored into | Rows checked (profiles, items, bookings, ledger) | App sign-in works | Who | Result |
| --- | --- | --- | --- | --- | --- | --- |
| | | | | | | |

## Private buckets (Build 1.6)

`.github/workflows/backup-buckets.yml` (weekly, after the database backup) downloads every file of `kyc`, `handover`
and `payment-proof` of the demo project through the `backup-manifest` Edge Function and keeps them as
`rental-buckets.tar.gz.gpg` (AES-256, passphrase `BACKUP_PASSPHRASE`) for 7 days.

Restore into a project:
```bash
gpg --decrypt rental-buckets.tar.gz.gpg > buckets.tar.gz && tar xzf buckets.tar.gz
# upload keeping the paths (Supabase CLI v3)
for b in kyc handover payment-proof; do supabase storage cp -r "buckets/$b" "ss:///$b" --experimental; done
```
Restore the database first so the paths in the tables match. Delete the decrypted copy afterwards (ID photos).

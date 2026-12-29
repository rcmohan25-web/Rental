# Backup and restore

The Supabase free tier keeps no backups, so `.github/workflows/backup-db.yml` takes one every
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
data, encrypts the archive (GPG, AES-256, secret `BACKUP_PASSPHRASE`) and keeps `rental-backup.tar.gz.gpg` as an artifact for
30 days. Without the passphrase the workflow stops with an error, because artifacts of a public repository can be downloaded by
any signed-in GitHub user. Keep the passphrase in the password manager too: without it no backup can be opened.

**Not in the backup:** the files in Storage, the Vault secret value, Edge Function secrets and Auth settings. The private
buckets have their own backup (last section); item photos can be uploaded again; open handover codes can be reset by an admin.
Real customers need the automatic backups of the paid Supabase plan: `docs/roadmap.md`, milestone 2.0.

## Restore (into a new, empty project)

1. Create a new free project (for example `rental-restore-test`), enable **pg_cron**.
2. Download the artifact, decrypt and unpack it (folder `backup/`):
   `gpg --decrypt rental-backup.tar.gz.gpg > rental-backup.tar.gz && tar xzf rental-backup.tar.gz`. Delete both copies when you
   are done: they hold personal data.
3. Restore in one transaction with the new project's **Session pooler** connection string:
   ```bash
   psql --single-transaction --variable ON_ERROR_STOP=1 \
     --file backup/roles.sql --file backup/schema.sql \
     --command 'SET session_replication_role = replica' \
     --file backup/data.sql \
     --dbname "postgresql://postgres.<ref>:<password>@aws-0-<region>.pooler.supabase.com:5432/postgres"
   ```
   (`session_replication_role = replica` stops triggers and foreign-key checks while the data loads, as in Supabase's guide.)
4. Recreate what is not in the dump: every Edge Function and its secrets (`docs/environments.md`); the pg_cron schedules (run the last `DO` block of
   `20261210010000_phase4_jobs_and_notifications.sql` again); the handover secret: run
   `20261217020000_phase5_vault_move_fix.sql` again (it copies the restored plain secret into Vault), or reset
   open handover codes from the admin Disputes screen.
5. Point a debug build of the app at the restored project (`env/restore.json`, git-ignored) and check: sign in as
   `borrower@sapati.test`, My bookings shows the same bookings; the admin panel Release checks has no red line.

## Restore test record

No restore has been tested yet. Do one before real customers, and again every three months.

| Date | Backup (run id) | Restored into | Rows checked (profiles, items, bookings, ledger) | App sign-in works | Who | Result |
| --- | --- | --- | --- | --- | --- | --- |
| | | | | | | |

## Private buckets

`.github/workflows/backup-buckets.yml` (weekly, after the database backup) downloads every file of `kyc`, `handover`
and `payment-proof` of the demo project through the `backup-manifest` Edge Function and keeps them as
`rental-buckets.tar.gz.gpg` (AES-256, passphrase `BACKUP_PASSPHRASE`) for 7 days.

The run shows a warning when the database lists files that Storage does not have, and `missing.txt` in the archive names them.
On the demo project 20 are expected: `supabase/seed/demo_scenario.sql` creates the rows without pictures. More than that, or
any on a project with real customers, means files were lost: look into it.

Restore into a project:
```bash
gpg --decrypt rental-buckets.tar.gz.gpg > buckets.tar.gz && tar xzf buckets.tar.gz
# upload keeping the paths (Supabase CLI v3)
for b in kyc handover payment-proof; do supabase storage cp -r "buckets/$b" "ss:///$b" --experimental; done
```
Restore the database first so the paths in the tables match. Delete the decrypted copy afterwards (ID photos).

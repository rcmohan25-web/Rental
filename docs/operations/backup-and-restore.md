# Backup and restore

| What | How often | Kept | Made by |
| --- | --- | --- | --- |
| Database | Saturday 20:00 UTC (Sunday 01:45 in Nepal) | 30 days | `backup-db.yml` |
| Private photos: ID, handover, payment proof | Saturday 20:30 UTC | 7 days | `backup-buckets.yml` |
| **Test: both are restored and checked** | Saturday 22:00 UTC | | `restore-test.yml` |

All three also run on demand (Actions > the workflow > Run workflow). They cover rental-demo until production exists. If the
restore test does not succeed, the issue "The backup cannot be restored" is opened and assigned to the owner.

On the paid plan Supabase itself also keeps a copy of the **database** for each of the last 7 days (dashboard > Database > Backups).
It [does not contain the photos](https://supabase.com/docs/guides/platform/backups), so the photo backup stays necessary.

## What is in a database backup
| File | Contains |
| --- | --- |
| `roles.sql`, `schema.sql`, `data.sql` | From the Supabase CLI: roles; our tables, functions and access rules; all rows, accounts included |
| `extras.sql` | What that CLI leaves out: the trigger that gives a new account its profile, the access rules of the photos, the scheduled jobs, the list of applied migrations (`tools/backup/extras.sql`) |
| `taken_at.txt` | Time of the dump (UTC) |

**Backups made before `extras.sql` existed** (all up to 29 Dec 2026) hold all data but do not give a working app: new accounts would
have no profile, nobody could upload a photo, no job would run and no payment could be verified. To use one, make `extras.sql` from
another project with the same migrations.

Both archives are encrypted (GPG, AES-256, secret `BACKUP_PASSPHRASE`), because any signed-in GitHub user can download the artifacts of
a public repository. Without the passphrase the workflows stop. Keep it in the password manager too: without it no backup can
be opened.

**Not in any backup:** public photos (listings, profile pictures; people can upload them again), Vault, the secrets of the Edge
Functions, the sign-in settings.

## Restore into a new, empty project
Never into a project that is in use. To go back in a project on the paid plan, use its own backup in the dashboard.

1. Create the project. Download both artifacts, then decrypt and unpack them:
   ```bash
   gpg --decrypt rental-backup.tar.gz.gpg | tar xz      # folder backup/
   gpg --decrypt rental-buckets.tar.gz.gpg | tar xz     # folder buckets/
   ```
2. Restore the database in one transaction, with the **Session pooler** address of the new project. Either all of it arrives or
   nothing:
   ```bash
   psql --single-transaction --variable ON_ERROR_STOP=1 \
     --file backup/schema.sql \
     --command 'SET session_replication_role = replica' \
     --file backup/data.sql \
     --command 'SET session_replication_role = origin' \
     --file backup/extras.sql --file tools/backup/after_restore.sql \
     --dbname "postgresql://postgres.<ref>:<password>@aws-0-<region>.pooler.supabase.com:5432/postgres"
   ```
   Leave `roles.sql` out: it only holds settings of Supabase's own roles, which every project has and nobody may change.
   `after_restore.sql` makes a new secret for the handover codes and gives every open booking a new code. Renters see the new code in
   the app.
3. Restore the photos:
   `SUPABASE_URL=https://<ref>.supabase.co SUPABASE_SERVICE_ROLE_KEY=... node tools/backup/restore_photos.mjs buckets`
4. Set up what is in no backup: Edge Functions and their secrets, the two Vault entries, the sign-in settings
   ([production-setup.md](production-setup.md), part 2, steps 3 to 6).
5. Check: sign in with an old account, look at its bookings; Release checks in the panel has no red line.
6. Point the app at the project (GitHub secrets `SUPABASE_URL` and `SUPABASE_ANON_KEY`) and publish a release. Installed apps keep the
   old address, so a restore into a new project always needs an update of the app.
7. Delete the decrypted files. They hold ID photos and accounts.

## The restore test
`node tools/backup/restore_test.mjs <folder>` does steps 2 and 3 in an empty Supabase on your machine (Docker, Supabase CLI, psql; stop
other local stacks first) and deletes it afterwards. The folder holds `backup/` and `buckets/`. It checks that

- every table has as many rows as the backup;
- access rules, scheduled jobs and the list of migrations are complete;
- an old account can sign in and read its profile, and a new one gets a profile;
- open handover codes work;
- every private photo comes back unchanged, and the database lists none that is in no backup.

On the demo project 20 photos are missing on purpose: `supabase/seed/demo_scenario.sql` creates the rows without pictures.
More than that, or any on a project with real customers, means that files were lost.

| Date | Backup | Restored into | Result |
| --- | --- | --- | --- |
| 30 Dec 2026 | Made-up data of the demo scenario: 266 rows, 2 photos | Local Supabase | All checks passed, 20 seconds |
| 30 Dec 2026 | rental-demo: 18,784 rows, 26 photos | Supabase on a GitHub runner | All checks passed, 54 seconds ([log](https://github.com/rcmohan25-web/rental/actions/runs/52690963847)). A first try stopped at `roles.sql`, which is left out since then |

Every three months, a person also restores by hand into a new hosted project, so that somebody knows how. Not done yet.

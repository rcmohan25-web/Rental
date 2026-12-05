# Edge Function `backup-manifest` (Build 1.6)

Short-lived (15-minute) download links for the files of the private buckets `kyc`, `handover` and
`payment-proof`, 500 at a time (`after` continues the list). Used by `.github/workflows/backup-buckets.yml`, which
downloads the files, packs them and **encrypts** the archive with GPG (`BACKUP_PASSPHRASE`) before keeping it as a
7-day GitHub artifact. Item photos and avatars are public and can be fetched again from the listings, so they are
not part of this backup. Owner: Mohan.

Auth: anon key as the bearer token plus `x-cron-secret` (`CRON_SECRET`). The service-role key stays in Supabase.

```bash
supabase functions deploy backup-manifest --project-ref <ref>
```

Restoring: `docs/release/backup-and-restore.md` (section "Private buckets").

# Release runbook (Rental 1.0.0)

**Owner: Mohan** (repository admin, holds the signing key and the secrets). Follow the parts in order the first time;
later releases need only parts 5 to 8. Every command runs from the repository root unless a folder is named.
Nothing here needs a paid plan.

## 0. What a release is

| Piece | Built by | Points at |
| --- | --- | --- |
| Signed APKs (`rental-1.0.0.apk` universal, plus one per CPU type) | `.github/workflows/release.yml` on tag `v1.0.0` | the **rental-demo** project |
| Admin panel | `.github/workflows/deploy-admin.yml` (same tag, or by hand) | rental-demo, on Cloudflare Pages `rental-admin` |
| Database | `supabase db push` of `supabase/migrations/` | rental-demo |

**rental-dev** stays the development project. Never point the release at dev, and never put the service-role key in
an app, an env file or a GitHub secret other than the ones named below.

## 1. Demo project from zero (once)

1. Supabase dashboard: create (or reuse) **rental-demo**, region closest to Nepal (Singapore). Note the project ref,
   the URL, the publishable (anon) key, the service-role key (password manager only) and the database password.
2. Extensions (Database > Extensions): **pg_cron** on. Vault (`supabase_vault`) is on by default; leave it on.
3. Schema: `supabase link --project-ref <demo-ref>` then `supabase db push`. All migrations apply in order (35 after Build 1.1).
   - The Phase 4 migration creates the four pg_cron schedules; Database > Cron shows `rental-expire-requests`,
     `rental-flag-overdue`, `rental-send-reminders`, `rental-escalation-due`.
   - The Phase 5 migration prints `Handover code secret moved to Vault.` Check: Project Settings > Vault shows a secret
     `rental_handover_code_secret`.
4. Seed (SQL editor, in this order):
   1. `supabase/seed/seed.sql` (settings including `min_app_version` 1.0.0, the three prototype terms).
   2. Demo accounts on your own machine, never in CI:
      ```bash
      SUPABASE_URL=https://<demo-ref>.supabase.co SUPABASE_SERVICE_ROLE_KEY=<service key> \
        DEMO_PASSWORD=<one password, 10+ characters> node tools/create_demo_users.mjs
      ```
      (or create the five accounts by hand as `demo_seed.sql` describes).
   3. `supabase/seed/demo_seed.sql` (admin role, verified IDs, 12 Kathmandu valley listings).
   4. `supabase/seed/demo_scenario.sql` (six bookings, one per stage, so every queue has something to show).
5. Edge Functions: `supabase functions deploy delete-user` and `supabase functions deploy purge-identity-photos`;
   `supabase secrets set CRON_SECRET=<random, 16+ characters>`.
6. Auth (Authentication > Providers > Email): confirm e-mail **off** for the demo (Supabase's built-in e-mail is
   rate-limited; a custom SMTP sender on sapati.com is future work). Site URL is not used by the APK.
7. Sign in to the admin panel (part 6) as `admin@sapati.test` and open **Release checks**. Expected for the demo:
   no red line; amber notes for "Terms reviewed by Sapati legal" (until the review is recorded) are acceptable and
   listed in `limitations-and-future-work.md`. "Scheduled jobs" turns green after the first hourly run.

## 2. GitHub secrets (once; Settings > Secrets and variables > Actions)

| Secret | Value | Used by |
| --- | --- | --- |
| `SUPABASE_URL`, `SUPABASE_ANON_KEY` | rental-demo URL and **publishable** key | release, deploy-admin |
| `SUPABASE_DEV_URL`, `SUPABASE_DEV_ANON_KEY`, `SUPABASE_DEMO_URL`, `SUPABASE_DEMO_ANON_KEY` | both projects | keepalive, retention |
| `RETENTION_CRON_SECRET` | same value as `CRON_SECRET` above | retention |
| `SUPABASE_DB_URL` | rental-demo **Session pooler** connection string | backup |
| `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID` | token with "Cloudflare Pages: Edit" | deploy-admin |
| `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` | part 3 | release |

## 3. Create the upload key (once; keep it forever)

The key identifies Sapati as the publisher. Lose it and a later APK cannot update an installed one.

```bash
keytool -genkeypair -v -keystore rental-upload.jks -alias rental-upload \
  -keyalg RSA -keysize 2048 -validity 10000 \
  -dname "CN=Sapati, O=Sapati, L=Kathmandu, C=NP"
base64 -w0 rental-upload.jks > rental-upload.jks.b64      # macOS: base64 -i rental-upload.jks
```

- Put `rental-upload.jks` and both passwords in the team lead's password manager (two copies, one offline).
- Paste the content of `rental-upload.jks.b64` into `ANDROID_KEYSTORE_BASE64`, the alias `rental-upload` into
  `ANDROID_KEY_ALIAS`, the passwords into the two password secrets. Delete the `.b64` file.
- To build a signed APK locally instead: copy `apps/mobile/android/key.properties.example` to
  `apps/mobile/android/key.properties`, fill it in, and put `rental-upload.jks` in `apps/mobile/android/app/`.
  Both are git-ignored. Without them, release builds are signed with the debug key: fine on your own phone, never
  to be shared (the release workflow refuses to publish such an APK).

## 4. Before every release

1. `bash tools/release_check.sh` on a machine with Flutter 3.47.3 and PostgreSQL (or `SKIP_SQL=1` and rely on CI).
   It checks versions, secrets, format, analyze, every Dart test and the SQL assertions (827 after Build 1.2).
2. The manual matrix in `test-log.md` has a result for every row on two phones and Chrome.
3. The version is the same in `apps/mobile/pubspec.yaml`, `apps/admin_web/pubspec.yaml` and the `APP_VERSION`
   defaults (the preflight checks this). For a new version: bump all three (`1.0.1+2`; the number after `+` must grow
   for every APK so Android accepts the update).
4. If the release changes the database in a way older apps cannot handle, plan to raise **Minimum app version** in
   Release checks right after the new APK is published.

## 5. Tag and build

```bash
git checkout main && git pull
git tag -a v1.0.0 -m "Rental 1.0.0 (prototype)"
git push origin v1.0.0
```

`release.yml` runs: analyze and tests, then the signed APKs (`--obfuscate`, symbols kept), the admin web zip, the
checksums and a **draft** release named "Rental v1.0.0". `deploy-admin.yml` deploys the admin panel from the same tag.
Open Actions and wait for both to be green.

## 6. Check and publish

1. Draft release: assets `rental-1.0.0.apk`, `rental-1.0.0-arm64-v8a.apk`, `-armeabi-v7a`, `-x86_64`,
   `rental-1.0.0-symbols.tar.gz`, `rental-admin-web-1.0.0.zip`, `SHA256SUMS.txt`, `signatures.txt`.
   `signatures.txt` must show `CN=Sapati` (never `CN=Android Debug`).
2. Paste `docs/release/release-notes.md` into the release text, then **Publish release**.
3. Admin panel: open the Cloudflare Pages URL (for example `https://rental-admin.pages.dev`, or `admin.sapati.com`
   once the custom domain is added in Cloudflare), sign in as the admin, side navigation shows "Version 1.0.0+1".
4. Release checks: no red line.

## 7. Install on the demo phones

1. On each phone: download `rental-1.0.0-arm64-v8a.apk` (or the universal APK) from the release page.
2. Allow "Install unknown apps" for the browser when Android asks, install, then turn that permission off again.
3. Open Rental, sign in with the demo account for that phone (`demo-script.md`), Profile > About shows "Version
   1.0.0+1" and "This version is supported".
4. Check the SHA-256 when installing from a copied file: `sha256sum rental-1.0.0.apk` against `SHA256SUMS.txt`.

## 8. Roll back

| Problem | Action |
| --- | --- |
| Bad APK | Delete the release (or mark it pre-release), reinstall the previous APK (uninstall first if the version code is lower) |
| Bad admin deploy | Cloudflare Pages > rental-admin > Deployments > the previous one > "Rollback to this deployment" |
| Bad migration | Write a new migration that undoes it (migrations are never edited after merge); restore the backup only for data loss (`backup-and-restore.md`) |
| Users must stop using an old APK | Release checks > Minimum app version |
| Something to announce (payment checks paused, maintenance) | Release checks > Service notice; clear it afterwards |

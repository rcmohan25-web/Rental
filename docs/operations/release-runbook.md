# Release runbook

For whoever holds the signing key and the repository secrets. Follow every part the first time; later releases need only parts
4 to 8. Replace `X.Y.Z` with the new version. Commands run from the repository root unless a folder is named.

## 0. What a release is

| Piece | Built by | Points at |
| --- | --- | --- |
| Signed APKs (`rental-X.Y.Z.apk` universal, plus one per CPU type) | `.github/workflows/release.yml` on tag `vX.Y.Z` | the **rental-demo** project |
| Admin panel | `.github/workflows/deploy-admin.yml` (same tag, or by hand) | rental-demo, on Cloudflare Pages `rental-admin` |
| Database | `supabase db push` of `supabase/migrations/` | rental-demo |

The environments are described in `docs/environments.md`; production does not exist yet ([steps](production-setup.md)). Never point the release at dev, and
never put the service-role key in an app, an env file or a GitHub secret.

## 1. Demo project from zero (once)

1. Supabase dashboard: create (or reuse) **rental-demo**, region closest to Nepal (Singapore). Note the project ref,
   the URL, the publishable (anon) key, the service-role key (password manager only) and the database password.
2. Extensions (Database > Extensions): **pg_cron** on. Vault (`supabase_vault`) is on by default; leave it on.
3. Schema: `supabase link --project-ref <demo-ref>` then `supabase db push`. All migrations apply in order.
   - Database > Cron shows the scheduled jobs, among them `rental-expire-requests`,
     `rental-flag-overdue`, `rental-send-reminders`, `rental-escalation-due`.
   - One migration prints `Handover code secret moved to Vault.` Check: Project Settings > Vault shows a secret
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
5. Edge Functions: `supabase functions deploy` for each folder in `supabase/functions/`, then
   `supabase secrets set CRON_SECRET=<random, 16+ characters>`. Features that need more: `docs/operations/feature-setup.md` and
   `docs/operations/push-and-email.md`.
6. Auth (Authentication > Providers > Email): confirm e-mail **off** for the demo (Supabase's built-in e-mail is
   rate-limited; use the custom SMTP setup of `push-and-email.md` to turn it on). Site URL is not used by the APK.
7. Sign in to the admin panel (part 6) as `admin@sapati.test` and open **Release checks**. Expected for the demo:
   no red line; amber notes for "Terms reviewed by Sapati legal" (until the review is recorded) are acceptable and
   listed in `docs/limitations.md`. "Scheduled jobs" turns green after the first hourly run.

## 2. GitHub secrets (once; Settings > Secrets and variables > Actions)

Every secret, its value and the workflows that use it: `docs/environments.md`. The upload key comes from part 3.

## 3. Create the upload key (once; keep it forever)

The key identifies Sapati as the publisher. Lose it and a later APK cannot update an installed one.

```bash
keytool -genkeypair -v -keystore rental-upload.jks -alias rental-upload \
  -keyalg RSA -keysize 2048 -validity 10000 \
  -dname "CN=Sapati, O=Sapati, L=Kathmandu, C=NP"
base64 -w0 rental-upload.jks > rental-upload.jks.b64      # macOS: base64 -i rental-upload.jks
```

- Put `rental-upload.jks` and both passwords in the company password manager (two copies, one offline).
- Paste the content of `rental-upload.jks.b64` into `ANDROID_KEYSTORE_BASE64`, the alias `rental-upload` into
  `ANDROID_KEY_ALIAS`, the passwords into the two password secrets. Delete the `.b64` file.
- To build a signed APK locally instead: copy `apps/mobile/android/key.properties.example` to
  `apps/mobile/android/key.properties`, fill it in, and put `rental-upload.jks` in `apps/mobile/android/app/`.
  Both are git-ignored. Without them, release builds are signed with the debug key: fine on your own phone, never
  to be shared (the release workflow refuses to publish such an APK).

## 4. Before every release

1. `bash tools/release_check.sh` on a machine with Flutter 3.47.3 and PostgreSQL (or `SKIP_SQL=1` and rely on CI).
   It checks versions, secrets, format, analyze, every Dart test and the SQL assertions (1,457 today).
2. Every row of `release-test-matrix.md` has a result on two phones and Chrome, and `CHANGELOG.md` has a section for the version.
3. The version is the same in `apps/mobile/pubspec.yaml`, `apps/admin_web/pubspec.yaml` and the `APP_VERSION`
   defaults (the preflight checks this). For a new version: bump all three (for example `1.1.0+2`; the number after `+` must grow
   for every APK so Android accepts the update).
   Does the first version with the Peer-to-Peer screens get another number than 1.1.0? Then change `firstPeerToPeerVersion` in
   `apps/admin_web/lib/features/marketplace/application/marketplace_providers.dart` to that version.
4. If the release changes the database in a way older apps cannot handle, plan to raise **Minimum app version** in
   Release checks right after the new APK is published.

## 5. Tag and build

```bash
git checkout main && git pull
git tag -a vX.Y.Z -m "Rental X.Y.Z"
git push origin vX.Y.Z
```

`release.yml` runs: analyze and tests, then the signed APKs (`--obfuscate`, symbols kept), the admin web zip, the
checksums and a **draft** release named "Rental vX.Y.Z". `deploy-admin.yml` deploys the admin panel from the same tag.
Open Actions and wait for both to be green.

## 6. Check and publish

1. Draft release: assets `rental-X.Y.Z.apk`, `rental-X.Y.Z-arm64-v8a.apk`, `-armeabi-v7a`, `-x86_64`,
   `rental-X.Y.Z-symbols.tar.gz`, `rental-admin-web-X.Y.Z.zip`, `SHA256SUMS.txt`, `signatures.txt`.
   `signatures.txt` must show `CN=Sapati` (never `CN=Android Debug`).
2. Paste the version's section of `CHANGELOG.md` into the release text, then **Publish release**.
3. Admin panel: open the Cloudflare Pages URL (for example `https://rental-admin.pages.dev`, or `admin.sapati.com`
   once the custom domain is added in Cloudflare), sign in as the admin, side navigation shows the new version.
4. Release checks: no red line.

## 7. Install on a phone

1. On each phone: download `rental-X.Y.Z-arm64-v8a.apk` (or the universal APK) from the release page.
2. Allow "Install unknown apps" for the browser when Android asks, install, then turn that permission off again.
3. Open Rental, sign in with the demo account for that phone, Profile > About shows the new version and "This version is supported".
4. Check the SHA-256 when installing from a copied file: `sha256sum rental-X.Y.Z.apk` against `SHA256SUMS.txt`.

## 8. Roll back

| Problem | Action |
| --- | --- |
| Bad APK | Delete the release (or mark it pre-release), reinstall the previous APK (uninstall first if the version code is lower) |
| Bad admin deploy | Cloudflare Pages > rental-admin > Deployments > the previous one > "Rollback to this deployment" |
| Bad migration | Write a new migration that undoes it (migrations are never edited after merge); restore the backup only for data loss (`backup-and-restore.md`) |
| Users must stop using an old APK | Release checks > Minimum app version |
| Something to announce (payment checks paused, maintenance) | Release checks > Service notice; clear it afterwards |

Rolling back the app or the panel never touches the database: every migration must keep the versions before it working
(requirement Q6). So the app and the panel can go back at once, while the database only goes forward.

The panel can also go back without the Cloudflare login: Actions > Deploy admin web > Run workflow deploys the branch or tag that is
chosen there.

### Practised
| Date | What | Result |
| --- | --- | --- |
| 30 Dec 2026 | The app's data layer of build 6 (two builds older) against today's database, local Supabase | All 15 live tests passed: going back to it is safe |
| 30 Dec 2026 | Undoing a migration with a new one, local Supabase | Applied in under a second |
| | The published panel back one version and forward again | Open: needs the owner's yes, because staff see it |
| | A phone back to the previous APK | Open: part of the release test in build 10 |

# Setup for Builds 1.3 to 1.7 (eSewa test mode, delivery and maps, chat, operations, agreement and UI refresh)

The file keeps its Build 1.6 name so earlier links still work; part 7 covers Build 1.7.

Owner: Mohan. Do the parts in order on **rental-dev** first, then repeat parts 2, 3 and 5 on **rental-demo**.
Nothing here costs money: eSewa's test merchant, OpenStreetMap tiles, Sentry's free tier, GitHub Actions.

## 1. Local checks (MacBook, before the PR)

```bash
cd ~/Desktop/L5_sem1/Breo\ Assignment/MAD_cis099-2/MAD-Group\ Project/Rental
flutter pub get                    # new packages: webview_flutter, flutter_map, latlong2, url_launcher, sentry_flutter,
                                   # printing (admin), pdf (rental_data); fonts bundled in rental_core
dart format .
flutter analyze                    # must say "No issues found!" (infos count)
for d in packages/rental_core packages/rental_data apps/mobile apps/admin_web; do (cd "$d" && flutter test); done
python3 -B tools/sql_standalone/run_standalone.py --install-shim --seed   # expect 1,050 assertions, 0 failures
```
The build environment could not compile Dart. If `flutter analyze` reports something, fix it (or paste the output to
Claude) before pushing. Record the result in `docs/team/mohan/EVIDENCE.md`.

## 2. Database (Supabase CLI v3: `--remote` is needed)

```bash
supabase link --project-ref <dev-ref>
supabase db push --remote          # applies 20261224010000 ... 20270102010000 (5 migrations)
```
Check in the SQL editor:
```sql
select key, value from app_settings where key in ('gateway_payments','payment_hold_minutes','delivery_address_required');
select jobname, schedule from cron.job where jobname like 'rental-%';   -- 7 jobs incl. expire-payment-intents, release-payment-holds
select id, public from storage.buckets where id = 'avatars';             -- avatars | true
```
If `avatars` is missing (some projects refuse bucket inserts from migrations), create it in Storage as a **public**
bucket named `avatars` with a 2 MB limit and the image types JPEG, PNG and WebP, then run the migration's policies
again from `supabase/migrations/20261228010000_build15_trust_chat.sql` section 1.

## 3. eSewa in test mode (Build 1.3)

1. Deploy the function (test mode needs no secrets; the public test merchant `EPAYTEST` is the default):
   ```bash
   supabase functions deploy esewa --project-ref <dev-ref>
   ```
2. Optional secrets (only to override the defaults): `ESEWA_SUCCESS_URL`, `ESEWA_FAILURE_URL`. Never set
   `ESEWA_MODE=live` in this prototype.
3. Test: as a Borrower with a booking in "awaiting payment", open **Pay now > Pay with eSewa**, tick the terms, continue,
   sign in on the eSewa test page with a test account from https://developer.esewa.com.np (at the time of writing
   eSewa ID `9806800001`, password `Nepal@123`, MPIN `1122`, token `123456`; check the page), and pay. The app returns to
   the booking in **Payment verified** with the handover code, and no admin action. **Admin > eSewa payments (test)**
   lists the attempt as Paid.
4. Gate checks: tap "Continue to eSewa" twice quickly: one attempt in the admin list. Turn "eSewa online payment" off
   in Platform settings: the card disappears and only the QR channels remain.

## 4. Delivery, maps and auto-accept (Build 1.4)

- No keys. Map tiles come from OpenStreetMap with the app id as user agent; "See on Google Maps" is a plain link.
- Old listings have a delivery fee of 0 ("Free delivery"). Edit a listing to set one.
- Borrowers add a delivery address in **Profile > Delivery address** or from the booking ("Add delivery address").
  Payment is refused without one while "Delivery address required" is on.
- Auto-accept: **My listings > lightning icon**. The Renter needs a checked ID, ticks the renter terms once, then
  switches listings on (or "Apply to all"). eSewa must be on. Test: request the listing from another verified account:
  it goes straight to "Pay now" with a 30-minute limit; if not paid, the job cancels it within 5 minutes after the limit.

## 5. Chat and trust (Build 1.5)

- Realtime: the migration adds `booking_messages` to the `supabase_realtime` publication. Check Database >
  Publications > supabase_realtime lists `booking_messages`.
- Push for new messages uses the Build 1.2 pipeline (event `chat_message`), nothing to set up.
- Redeploy `delete-user` (it now removes profile photos):
  `supabase functions deploy delete-user --project-ref <dev-ref>`.
- Admin: **Users > Legal name** records the name on a checked ID; **Moderation** hides reviews and handles chat reports.

## 6. Operations on free tiers (Build 1.6)

1. Deploy the two functions (they use the existing `CRON_SECRET`):
   ```bash
   supabase functions deploy ops-check --project-ref <dev-ref>
   supabase functions deploy backup-manifest --project-ref <dev-ref>
   ```
   Repeat for demo.
2. GitHub secrets (Settings > Secrets and variables > Actions): the workflows reuse `SUPABASE_DEV_URL`,
   `SUPABASE_DEV_ANON_KEY`, `SUPABASE_DEMO_URL`, `SUPABASE_DEMO_ANON_KEY`, `RETENTION_CRON_SECRET`. Add
   `BACKUP_PASSPHRASE` (a long random passphrase; keep a copy in your password manager: without it the bucket backup
   cannot be opened).
3. Run **Actions > Daily operations check > Run workflow**. The summary lists each project's warnings. A "fail" also
   opens the issue "Daily operations check failed" and GitHub e-mails you (job-failure alert).
4. Run **Actions > Backup private buckets > Run workflow**. The artifact `rental-buckets-<id>` holds
   `rental-buckets.tar.gz.gpg`. Restore: `docs/release/backup-and-restore.md`.
5. Sentry (optional, free): create an organisation at sentry.io, two Flutter projects (`rental-mobile`,
   `rental-admin`), copy each DSN. Locally add `"SENTRY_DSN": "<mobile dsn>"` to `env/dev.json`; for releases add the
   GitHub secrets `SENTRY_DSN` (mobile) and `SENTRY_DSN_ADMIN`. No user data is sent (no user, IP, screenshots or
   breadcrumbs). Leave empty to keep it off.
6. CSP: the admin panel sends `Content-Security-Policy-Report-Only`. After a week of normal use with no CSP messages in
   the browser console, rename the header in `apps/admin_web/web/_headers` to `Content-Security-Policy` and redeploy
   (`docs/security.md` section 9).
7. Google Play (when a developer account exists): the release workflow now attaches `rental-<version>.aab`. Data
   safety answers: `docs/release/play-store.md`.

## 7. Rental agreement and UI refresh (Build 1.7)

- No keys, no new Edge Function: the migration `20270102010000_build17_rental_agreement.sql` comes with `db push` in
  part 2. Check: `select count(*) from rental_agreements;` (0 until someone opens an agreement).
- Test on dev: open a booking in **Payment verified** (or later) as the Borrower: **Rental agreement (PDF)** shows the
  agreement number, both names, the totals and the fingerprint; **Print or save PDF** and **Share PDF** open the system
  sheets; the PDF has signature lines for both parties. As the Renter (Requests or Handover screen) the fingerprint is
  the same. Before payment the screen says "Not ready yet".
- Admin: **Rental agreements** in the side navigation, paste a booking id (from Orders), **Open**, **Print agreement**;
  the Audit log shows `print_agreement`. "Check a printed copy" with the fingerprint says "It matches".
- Look and feel: the font is bundled (works offline); the floating navy bottom bar, the Explore header, the Log in and
  Create account forms at the bottom of the screen and the new admin login (no photo) should match the approved
  mockups. Take before-and-after screenshots for the report.

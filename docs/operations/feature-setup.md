# Switching on the features

eSewa test mode, delivery and maps, chat, operations and the rental agreement. Do the parts in order on **rental-dev** first,
then repeat parts 2, 3 and 6 on **rental-demo**. Nothing here costs money.

## 1. Local checks

```bash
flutter pub get
dart format .
flutter analyze                    # must say "No issues found!" (infos count)
for d in packages/rental_core packages/rental_data apps/mobile apps/admin_web; do (cd "$d" && flutter test); done
python3 -B tools/sql_standalone/run_standalone.py --install-shim --seed   # expect 1,466 assertions, 0 failures
```
Everything must be clean before you touch a project.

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

## 3. eSewa in test mode

1. Deploy the function (test mode needs no secrets; the public test merchant `EPAYTEST` is the default):
   ```bash
   supabase functions deploy esewa --project-ref <dev-ref>
   ```
2. Optional secrets (only to override the defaults): `ESEWA_SUCCESS_URL`, `ESEWA_FAILURE_URL`. Never set
   `ESEWA_MODE=live` before milestone 2.2 of the roadmap.
3. Test: as a Renter with a booking in "awaiting payment", open **Pay now > Pay with eSewa**, tick the terms, continue,
   sign in on the eSewa test page with a test account from https://developer.esewa.com.np (at the time of writing
   eSewa ID `9806800001`, password `Nepal@123`, MPIN `1122`, token `123456`; check the page), and pay. The app returns to
   the booking in **Payment verified** with the handover code, and no admin action. **Admin > eSewa payments (test)**
   lists the attempt as Paid.
4. Gate checks: tap "Continue to eSewa" twice quickly: one attempt in the admin list. Turn "eSewa online payment" off
   in Platform settings: the card disappears and only the QR channels remain.

## 4. Delivery, maps and auto-accept

- No keys. Map tiles come from OpenStreetMap with the app id as user agent; "See on Google Maps" is a plain link.
- Old listings have a delivery fee of 0 ("Free delivery"). Edit a listing to set one.
- Renters add a delivery address in **Profile > Delivery address** or from the booking ("Add delivery address").
  Payment is refused without one while "Delivery address required" is on.
- Auto-accept: **My listings > lightning icon**. The Owner needs a checked ID, ticks the owner terms once, then
  switches listings on (or "Apply to all"). eSewa must be on. Test: request the listing from another verified account:
  it goes straight to "Pay now" with a 30-minute limit; if not paid, the job cancels it within 5 minutes after the limit.

## 5. Chat and trust

- Realtime: the migration adds `booking_messages` to the `supabase_realtime` publication. Check Database >
  Publications > supabase_realtime lists `booking_messages`.
- Push for new messages uses the pipeline of `docs/operations/push-and-email.md` (event `chat_message`), nothing to set up.
- Redeploy `delete-user` (it now removes profile photos):
  `supabase functions deploy delete-user --project-ref <dev-ref>`.
- Admin: **Users > Legal name** records the name on a checked ID; **Moderation** hides reviews and handles chat reports.

## 6. Operations on free tiers

1. Deploy the two functions (they use the existing `CRON_SECRET`):
   ```bash
   supabase functions deploy ops-check --project-ref <dev-ref>
   supabase functions deploy backup-manifest --project-ref <dev-ref>
   ```
   Repeat for demo.
2. GitHub secrets (Settings > Secrets and variables > Actions): the workflows reuse `SUPABASE_DEV_URL`,
   `SUPABASE_DEV_ANON_KEY`, `SUPABASE_DEMO_URL`, `SUPABASE_DEMO_ANON_KEY`, `RETENTION_CRON_SECRET`. Add
   `BACKUP_PASSPHRASE` (a long random passphrase; keep a copy in your password manager: without it neither
   backup runs, and an existing one cannot be opened).
3. **Alerts.** Run **Actions > Daily operations check** and **Actions > Uptime** once by hand (**Run workflow**). From then on:
   - The issue **Rental needs attention** opens when a check fails, or when a payment proof, an eSewa refund or a report waits
     for an admin.
   - The issue **Rental is down** opens when the backend or the admin panel gives no answer three times in a row.
   - Both are assigned to the owner of the repository, so GitHub e-mails that person. Check that e-mail is on at
     https://github.com/settings/notifications, and install the GitHub app for a push message. Both close by themselves.
   - They hold counts and check names only, because the repository is public.
   - GitHub stops scheduled workflows after 60 days without a commit in a public repository, and e-mails a warning first.
4. Run **Actions > Backup private buckets > Run workflow**. The artifact `rental-buckets-<id>` holds
   `rental-buckets.tar.gz.gpg`. Restore: `docs/operations/backup-and-restore.md`.
5. Sentry (optional, free): create an organisation at sentry.io, two Flutter projects (`rental-mobile`,
   `rental-admin`), copy each DSN. Locally add `"SENTRY_DSN": "<mobile dsn>"` to `env/dev.json`; for releases add the
   GitHub secrets `SENTRY_DSN` (mobile) and `SENTRY_DSN_ADMIN`. In Sentry, keep the default
   alert rule "notify on new issues", so a new crash sends an e-mail. No user data is sent (no user, IP, screenshots or
   breadcrumbs). Leave empty to keep it off.
6. The admin panel sends an enforced Content-Security-Policy. How to check it after an upgrade: `docs/security.md`, last
   section.
7. Google Play (when a developer account exists): the release workflow now attaches `rental-<version>.aab`. Data
   safety answers: `docs/operations/google-play.md`.

## 7. Rental agreement

- No keys, no new Edge Function: the migration `20270102010000_build17_rental_agreement.sql` comes with `db push` in
  part 2. Check: `select count(*) from rental_agreements;` (0 until someone opens an agreement).
- Test on dev: open a booking in **Payment verified** (or later) as the Renter: **Rental agreement (PDF)** shows the
  agreement number, both names, the totals and the fingerprint; **Print or save PDF** and **Share PDF** open the system
  sheets; the PDF has signature lines for both parties. As the Owner (Requests or Handover screen) the fingerprint is
  the same. Before payment the screen says "Not ready yet".
- Admin: **Rental agreements** in the side navigation, paste a booking id (from Orders), **Open**, **Print agreement**;
  the Audit log shows `print_agreement`. "Check a printed copy" with the fingerprint says "It matches".

## 8. Two-step sign-in for admins

Needs the migration `20270105010000_admin_two_step_sign_in.sql` (part 2) and the admin panel deployed from the same version.
Deploy the panel right after the migration: the old panel has no page for the code, so an admin with an app could not use it.

1. Hosted projects allow authenticator apps by default. Check **Authentication > Multi-Factor**: TOTP must be enabled.
   `tools/setup_auth.mjs` sets it too.
2. Every admin signs in to Rental Admin, scans the QR code and enters the code.
3. One of them turns on **Settings > Two-step sign-in required for admins**.
4. **Release checks** shows "Two-step sign-in for admins" in green.

A shared demo admin account can stay on **Not now**; leave the setting off there. Lost phone: `docs/security.md`.

## 9. Company details and privacy policy

Needs the migration `20270106010000_company_details_and_privacy.sql` (part 2) and the admin panel from the same version. Run
the migration first: the new panel offers settings the old database refuses.

1. **Settings > Company details:** fill in what the registration papers say. Leave the rest empty; the app shows only what is
   filled in.
2. **Terms > Privacy policy > Publish a new version:** paste the text between the two lines of
   `docs/legal/privacy-policy-draft.md`, or the lawyer's text.
3. **Release checks:** record the legal review only when a lawyer approved that exact version. This removes the draft label.
4. Open the app signed out: **Help and contact** and **Privacy policy** under the sign-up form show both.

## 10. Complaints

Needs the migration `20270107010000_complaints.sql` (part 2), then the admin panel and the Edge Function
`deliver-notifications` from the same version. Until the function is deployed again, complaint pushes say only "Update" and
complaint e-mails are left out; the bell in the app is right at once.

1. **Settings > Answer complaints within (days)** is 15. Ask the lawyer whether that is the right deadline.
2. Send a complaint in the app: **Profile > Help and contact > Send a complaint**. It shows a number and a date.
3. Answer it in the admin panel under **Complaints**. The sender gets a notification and reads the answer in the app.
4. Decide who reads this page every working day. Every open complaint is in the daily check, and a late one fails it.

## 11. Prohibited items

Needs the migration `20270108010000_prohibited_items.sql` (part 2), then the admin panel from the same version. It works at
once with a **draft** list: weapons, explosives and fireworks, vehicles, medicine and drugs, alcohol and tobacco, protected
wildlife, identity papers and uniforms, fake goods. The group **Drones** is there but switched off.

1. **Prohibited items** in the admin panel: read every group. Decide about drones, and let the lawyer check the list.
2. The page shows published listings that match. They stay public until someone pauses them.
3. When the list is final, switch on **Settings > Prohibited items list approved**. This removes the draft label in the app.

## 12. Marketplace mode

Needs the migration `20270109010000_marketplace_modes.sql`, then the admin panel from the same version. Managed Rental stays
active and nobody notices a change. Conversations need `20270110010000_peer_to_peer_conversations.sql` too, the admin panel from
that version, and the Edge Function `deliver-notifications` for the right push text.
**Do not switch to Peer-to-Peer** before app version 1.1.0 is on people's phones and its terms are published ([draft](../legal/peer-to-peer-terms-draft.md)). How to switch: [../admin-guide.md](../admin-guide.md).

Admins who existed before the migration may switch the mode. Give or take the permission in the SQL editor:

```sql
insert into public.admin_permissions (user_id, permission)
select id, 'marketplace_mode' from auth.users where email = '<admin e-mail>';

delete from public.admin_permissions
where permission = 'marketplace_mode' and user_id = (select id from auth.users where email = '<admin e-mail>');
```

**Release checks** shows the active mode, how many admins may switch it, and whether Peer-to-Peer terms are published and
reviewed. The warning about these terms is expected until a lawyer wrote them.

## 13. Speed and long lists

Needs the migration `20270111010000_database_speed.sql`, then the admin panel from the same version. In this order: the new panel
and the new app ask for pages that an older database does not know. Older apps and panels keep working after the migration.
Creating the indexes blocks writes to a table for a moment (seconds at 100,000 accounts), so choose a quiet hour in production.

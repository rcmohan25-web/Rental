# Push notifications and e-mail

Do part 1 once, then parts 2 to 5 for **each** Supabase project (rental-dev first, then rental-demo).
Nothing here needs a paid plan. Never commit `google-services.json`, the Firebase service-account key or the Gmail app
password.

## How it works
- Every notification the database writes (the bell) also queues a **push** when the user has a registered phone,
  and an **e-mail** for: request accepted, payment verified, booking completed. Users can turn push, e-mail or single
  events off in Profile > Push and e-mail settings. The bell always shows everything.
- pg_cron checks every minute; when work is waiting it calls the Edge Function `deliver-notifications` through
  pg_net. The function sends pushes through Firebase Cloud Messaging and e-mails through Gmail (port 465).
- Sign-in e-mails (confirm sign-up, password reset) are sent by Supabase Auth through the same Gmail account
  (custom SMTP, part 4).
- Rental Admin > Overview has a **Push and e-mail** card: "Set up", or "Not sending" when messages have waited for more than an hour, counts for the last 24 hours, and the
  newest errors.

## 1. Firebase (once)
1. Firebase console > your project > Project settings > General > Your apps: the Android app must have the package
   name `com.sapati.rental`. Download `google-services.json` (keep it on your machine only).
2. Copy four values from it into `env/dev.json` and `env/demo.json` (both git-ignored):

   | Key in env file | Where in google-services.json |
   | --- | --- |
   | `FIREBASE_API_KEY` | `client[0].api_key[0].current_key` |
   | `FIREBASE_APP_ID` | `client[0].client_info.mobilesdk_app_id` |
   | `FIREBASE_SENDER_ID` | `project_info.project_number` |
   | `FIREBASE_PROJECT_ID` | `project_info.project_id` |

   The app reads them with `--dart-define-from-file`; no Gradle plugin and no `google-services.json` in the app.
3. Add the same four as GitHub secrets (`FIREBASE_API_KEY`, `FIREBASE_APP_ID`, `FIREBASE_SENDER_ID`,
   `FIREBASE_PROJECT_ID`) so the release APK has push.
4. Project settings > Service accounts > **Generate new private key**. A JSON file downloads. It is a secret: keep it
   in the password manager, never in the repository.

## 2. Gmail sender (once)
1. Use a Gmail account for Rental (for example a new `rental.sapati@gmail.com`).
2. Google Account > Security: turn on **2-Step Verification**.
3. Google Account > Security > **App passwords**: create one named "Rental". Copy the 16 characters (no spaces).
4. Limits: a normal Gmail account sends about 500 e-mails a day. Mails come from a gmail.com address and can land in
   spam until users mark them as safe. With a domain later, switch to a provider such as Resend.

## 3. Edge Function and its secrets (each project)
Quick way: `bash tools/setup_push_email.sh dev` (or `demo`, `both`). It asks for the Gmail address, the app password
(hidden), the path to the Firebase key and the cron secret, sets the secrets, deploys the function and prints the Vault
SQL and SMTP values for steps 4.2 and 5. By hand:

```bash
supabase link --project-ref <ref>
supabase secrets set --project-ref <ref> FCM_SERVICE_ACCOUNT="$(cat ~/Downloads/<your-firebase-adminsdk-key>.json)"
supabase secrets set --project-ref <ref> GMAIL_USER=rental.sapati@gmail.com GMAIL_APP_PASSWORD=<16 characters>
supabase secrets set --project-ref <ref> MAIL_FROM_NAME="Rental by Sapati"
supabase functions deploy deliver-notifications --project-ref <ref> --no-verify-jwt
supabase secrets list --project-ref <ref>
```
The last command should list `CRON_SECRET`, which purge-identity-photos also uses. If it is missing: `supabase secrets set --project-ref <ref> CRON_SECRET=<random,
16+ characters>`. `--no-verify-jwt` matches `supabase/config.toml`: the function accepts only the cron secret.

## 4. Database: migration, pg_net and Vault (each project)
1. `supabase db push --remote --dry-run`, then `supabase db push --remote` (applies
   `20261222010000_build12_push_and_email.sql`, which enables pg_net and schedules `rental-deliver-notifications`).
2. SQL Editor of the project, with the project ref and the **same** cron secret as above:
   ```sql
   SELECT vault.create_secret('https://<ref>.supabase.co/functions/v1', 'rental_functions_url');
   SELECT vault.create_secret('<the CRON_SECRET value>', 'rental_cron_secret');
   ```
   To change one later: `SELECT vault.update_secret(id, '<new value>') FROM vault.secrets WHERE name = '<name>';`
3. Check: `SELECT jobname, schedule FROM cron.job;` lists `rental-deliver-notifications` every minute.

## 5. Sign-in e-mails through Gmail (each project, dashboard)
Authentication > Emails > SMTP Settings > **Enable custom SMTP**:

| Field | Value |
| --- | --- |
| Sender e-mail | the Gmail address |
| Sender name | Rental by Sapati |
| Host | `smtp.gmail.com` |
| Port | `465` |
| Username | the Gmail address |
| Password | the app password |

### Codes, confirmation and password length
The app asks for a **code**, but Supabase's standard e-mails carry a **link**. Without this step password reset does not
work. It also turns **Confirm email** on, sets the minimum password to 8 characters and allows authenticator apps
(for admins).

1. Finish the SMTP table above first. The script refuses a project without it, because Supabase's own mail server writes
   only to your team.
2. Create a token at https://supabase.com/dashboard/account/tokens.
3. Look at what would change, then change it:
   ```bash
   SUPABASE_ACCESS_TOKEN=sbp_... node tools/setup_auth.mjs dev
   SUPABASE_ACCESS_TOKEN=sbp_... node tools/setup_auth.mjs dev --apply
   ```
4. Try **Forgot password?** and **Create account** in the app with your own address.
5. Repeat with `demo`, but only **after the new app version is published there**: version 1.0.0 tells a new user to open a
   link, and the e-mail no longer has one. Accounts that exist keep working.
6. Delete the token.

The texts are in `supabase/templates/` and the subjects in `supabase/config.toml`; run the script again after a change.

## 6. Test it
1. Run the app on a phone with the Firebase values in `env/dev.json`; sign in; allow notifications.
2. Admin panel > Overview > Push and e-mail shows "Set up" and "Registered phones: 1".
3. Make something happen for that user (for example verify a payment). Lock the phone: the push arrives within about a
   minute. Tapping it opens the booking.
4. The e-mail for "payment verified" reaches the user's address.
5. If not: the Overview card shows the error; `supabase functions logs deliver-notifications` has details.

## 7. Nothing arrives
The daily check reports `delivery_stuck` when messages waited for more than an hour. After a day a message is given up, so nobody gets
old news after a repair. See what the function answered:

```sql
SELECT status_code, left(content::text, 100), count(*), max(created) FROM net._http_response GROUP BY 1, 2;
SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name = 'rental_functions_url';
```

| Answer | Cause | Repair |
| --- | --- | --- |
| 401 `NOT_ALLOWED` | The cron secret in Vault is not the function's `CRON_SECRET`, or the address is another project's | `vault.update_secret` (part 4) with this project's address and the right secret |
| 404 | The function is not deployed, or the address is wrong | Part 3 |
| 200, but `last_error` is set in `notification_deliveries` | Firebase or Gmail refused | The secrets of part 3 |
| No rows | pg_cron or pg_net does not run, or a Vault entry is missing | Part 4 |

Both test projects had the first fault until 30 Dec 2026: the values were wrong from the start and nothing said so.

Honesty: push and e-mail are real; payments, payouts and refunds stay manual (labels unchanged).

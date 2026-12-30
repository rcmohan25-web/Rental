# Environments and secrets

| Environment | Purpose | Data | State |
| --- | --- | --- | --- |
| **Local** | Development without a backend | In memory | Works, no keys |
| **rental-dev** | Development against Supabase; may be reset | Invented | Exists |
| **rental-demo** | Shows the product; the release APK and the admin panel point here | Demo accounts only | Exists |
| **rental-prod** | Real customers | Real | **Does not exist.** Steps: [production-setup.md](operations/production-setup.md) |

Rules: changes go to development first, then demo, then production. Demo accounts and demo seeds never go into production.
Production data is never copied to another environment. Each environment has its own secrets.

## What an app build needs
Passed with `--dart-define-from-file=env/<name>.json`; examples are in `env/`.

| Key | Needed | Without it |
| --- | --- | --- |
| `SUPABASE_URL`, `SUPABASE_ANON_KEY` | always for a release; for development when you want a real backend | a **release build refuses to start** and the release and deploy workflows stop; a development build runs on in-memory data |
| `FIREBASE_API_KEY`, `FIREBASE_APP_ID`, `FIREBASE_SENDER_ID`, `FIREBASE_PROJECT_ID` | for push | push is off, the bell still works |
| `SENTRY_DSN`, `SENTRY_ENVIRONMENT` | for crash reports | crash reports are off |
| `APP_VERSION` | set by the release workflow | the version in the code |

### When a build refuses to start
Both apps and both workflows use the same rule (`packages/rental_core/lib/config/backend_keys.dart`).

| Code | Meaning | Fix |
| --- | --- | --- |
| `BACKEND_KEYS_MISSING` | the address or the key is empty | set both GitHub secrets, or both lines of the env file |
| `BACKEND_URL_INVALID` | the address is not a full `https://` address (`http://` is allowed in development) | copy the project URL again |
| `BACKEND_KEY_IS_SECRET` | the key is a secret or service-role key | use the publishable (anon) key, and replace the secret key |

Check the values without building: `SUPABASE_URL=... SUPABASE_ANON_KEY=... dart run tools/check_backend_keys.dart`.

## GitHub Actions secrets
| Secret | Value | Used by |
| --- | --- | --- |
| `SUPABASE_URL`, `SUPABASE_ANON_KEY` | the project the release points at (rental-demo today) | release, admin deploy, uptime |
| `SUPABASE_DEV_URL`, `SUPABASE_DEV_ANON_KEY`, `SUPABASE_DEMO_URL`, `SUPABASE_DEMO_ANON_KEY` | both projects | keep-alive, retention, operations check, bucket backup |
| `RETENTION_CRON_SECRET` | same value as the Edge Function secret `CRON_SECRET` | retention, operations check, bucket backup |
| `SUPABASE_PROD_URL`, `SUPABASE_PROD_ANON_KEY`, `PROD_CRON_SECRET` | rental-prod, all three together; not set today | retention, operations check, bucket backup |
| `SUPABASE_DB_URL` | session pooler connection string of rental-demo (later rental-prod). Give the database a password of letters and numbers only, and remove the square brackets of the template | database backup |
| `BACKUP_PASSPHRASE` | long random passphrase, also kept in the password manager | both backups and the restore test; without it they stop |
| `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID` | token with "Cloudflare Pages: Edit" | admin deploy |
| `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` | the upload key | release |
| `FIREBASE_*` (four), `SENTRY_DSN`, `SENTRY_DSN_ADMIN` | optional | release; `SENTRY_DSN_ADMIN` also admin deploy |

## Edge Function secrets (each Supabase project)
| Secret | Used by |
| --- | --- |
| `CRON_SECRET` | every scheduled function |
| `FCM_SERVICE_ACCOUNT`, `GMAIL_USER`, `GMAIL_APP_PASSWORD`, `MAIL_FROM_NAME` | `deliver-notifications` |
| `ESEWA_MODE`, `ESEWA_PRODUCT_CODE`, `ESEWA_SECRET_KEY`, `ESEWA_SUCCESS_URL`, `ESEWA_FAILURE_URL` | `esewa`; the defaults are eSewa's public test merchant |

Supabase provides `SUPABASE_SERVICE_ROLE_KEY` to the functions. Two Vault entries, `rental_functions_url` and
`rental_cron_secret`, let the database call `deliver-notifications` (`docs/operations/push-and-email.md`).

## Sign-in settings (each Supabase project)
E-mail confirmation, the e-mail texts and the password length live in `supabase/config.toml` and `supabase/templates/`. The
local stack reads them there; a hosted project gets them with `node tools/setup_auth.mjs dev|demo|prod`
(`docs/operations/push-and-email.md`, step 5).

## If a secret leaks
Replace it at its source first, then update GitHub and Supabase, then check the audit log and the access logs. The
Android upload key can be reset only through Play App Signing, so keep two copies of it, one offline.

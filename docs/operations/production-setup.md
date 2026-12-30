# Set up production

From nothing to `rental-prod`, the project for real customers ([ADR-004](../adr/ADR-004-supabase-environment-strategy.md)). About
half a day for one person. Nothing here has been done yet: it needs a paid plan, which only the owner can buy.

## 1. Buy and create (owner)
1. In the Supabase dashboard make a **new organisation** "Sapati" on the **Pro** plan (from $25 a month; keep the spend cap on). The two
   existing projects stay where they are, on the free plan.
2. In it, create the project **rental-prod**, region **Mumbai (`ap-south-1`)**. The region cannot be changed later.
3. Put the database password and the service-role key into the password manager that two people can open.
4. Turn on two-step sign-in for every member of the organisation.

## 2. Build it from the repository
1. `supabase link --project-ref <prod-ref>`, then `supabase db push`. All tables, rules, photo folders and jobs come from the
   migrations.
2. SQL editor: `supabase/seed/seed.sql` (settings and terms). **Never** run `demo_seed.sql`, `demo_scenario.sql` or
   `tools/create_demo_users.mjs` here, and never copy data from another project.
3. A **new** cron secret, not the one of dev and demo: `supabase secrets set CRON_SECRET=<random, 32 characters>`.
4. `supabase functions deploy` for every folder in `supabase/functions/` except `_shared`.
5. Push and e-mail: parts 3 to 5 of [push-and-email.md](push-and-email.md), with a sender that can take the volume.
6. Sign-in settings, after the SMTP part of step 5:
   `SUPABASE_PROD_REF=<prod-ref> SUPABASE_ACCESS_TOKEN=... node tools/setup_auth.mjs prod`, read it, then add `--apply`.
7. eSewa stays off or in test mode until the merchant account is live ([feature-setup.md](feature-setup.md)).

## 3. First admin
1. Create the account in the app, with a real address.
2. SQL editor: `UPDATE public.profiles SET role = 'admin' WHERE id = '<user id>';`
3. Sign in to the panel, set up the authenticator app, then require the second step from all admins in Settings.

## 4. GitHub
| Secret | Value |
| --- | --- |
| `SUPABASE_PROD_URL`, `SUPABASE_PROD_ANON_KEY` | rental-prod. From then on the daily check, the photo removal and the photo backup include it |
| `PROD_CRON_SECRET` | the cron secret of step 2.3 |
| `SUPABASE_DB_URL` | **replace** with the session pooler address of rental-prod: the weekly dump is then of production |
| `SUPABASE_URL`, `SUPABASE_ANON_KEY` | **replace last**, on the day of the release: app, panel and uptime check then use production |

Make the repository private before the first real customer, or decide on purpose not to: the encrypted backups are artifacts that any
signed-in GitHub user can download from a public one.

## 5. Check before the first customer
- [ ] `tools/check_production.sql` says ok on every line: no test or demo data
- [ ] Release checks in the panel has no red line
- [ ] Database > Backups shows a backup of today
- [ ] Actions > Backup database, Backup private buckets, then Restore test: all green
- [ ] Actions > Daily operations check lists `prod`
- [ ] Sign up, forgot password and change e-mail work with a real address
- [ ] A phone in Kathmandu opens Explore in under 2 seconds on mobile data
- [ ] The three QR images show Sapati's own accounts
- [ ] The project ref is in `NEVER` in `tools/load_test.mjs`

## Availability
Proposal, for the owner to decide with the support hours: **99.5% of a month**, so at most 3.6 hours down. The uptime workflow
asks twice an hour and notices an outage after up to an hour. Read what Supabase promises for the Pro plan before promising
more to customers.

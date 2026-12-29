# tools/

Helper scripts.

| Tool | What it does |
| --- | --- |
| `release_check.sh` | Release preflight: versions agree, no secret tracked, format, analyze, all Dart tests, all SQL suites. Run before tagging. |
| `check_backend_keys.dart` | Stops a release whose Supabase address or key is missing or wrong. Used by `release.yml` and `deploy-admin.yml`. |
| `sql_standalone/run_standalone.py` | Runs every migration and pgTAP suite on plain PostgreSQL without Docker (1,457 assertions); also the fast job of `db-ci.yml`. See its README. |
| `sql_standalone/speed_check.py` | Times every list on a large made-up database on your machine. |
| `sql_standalone/rpc_reference.py` | Regenerates Appendix A of `docs/api-contract.md` (every function, its arguments and grants) from a database kept by the runner. |
| `run_live_tests.sh` | Runs `packages/rental_data/live_test` against the local Supabase stack. |
| `setup_auth.mjs` | Gives a hosted project the sign-in settings of `supabase/config.toml`: codes in the e-mails, confirmation, password length. Shows the changes first; `--apply` makes them. Tested by `setup_auth.test.mjs`. |
| `ops_alerts.mjs` | The daily operations check and the uptime check: keeps one GitHub issue per problem, assigned to the owner. Used by `ops-check.yml` and `uptime.yml`. Tested by `ops_alerts.test.mjs`. |
| `create_demo_users.mjs` | Creates the five confirmed demo accounts on the demo project through the Auth admin API (service-role key in an environment variable on your machine only). |
| `cleanup_incomplete_data.sql` | Paste into the Supabase SQL editor to remove accounts without a real name and incomplete listings with everything that hangs on them. Dry run by default (`v_apply := FALSE`); never touches admins, the five demo accounts, terms or settings. Storage files are not removed. |
| `brand/make_icons.py` | Regenerates every icon and app-sized brand image from `docs/brand/source/`. |
| `brand/render_splash_video.py` | Renders `docs/brand/splash_motion.mp4` (same motion as the app splash). |

`setup_push_email.sh dev|demo|both`: sets the push and e-mail secrets, deploys `deliver-notifications`
and prints the Vault SQL and SMTP values. Secrets are typed in when asked; nothing is saved.

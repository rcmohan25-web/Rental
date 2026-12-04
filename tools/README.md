# tools/

Helper scripts. Owner: Mohan for CI and release helpers, Srijan for seed scripts. Build 0.8 added the first four.

| Tool | What it does |
| --- | --- |
| `release_check.sh` | Release preflight: versions agree, no secret tracked, format, analyze, all Dart tests, all SQL suites. Run before tagging `v1.0.0`. |
| `sql_standalone/` | Runs every migration and pgTAP suite on plain PostgreSQL without Docker (see its README). Also the fast job of `db-ci.yml`. |
| `create_demo_users.mjs` | Creates the five demo accounts (confirmed) on the demo project through the Auth admin API. Needs the service-role key in an environment variable on your own machine only. |
| `brand/make_icons.py` | Regenerates every icon and app-sized brand image (launcher, adaptive and round icons, splash marks, admin web icons, favicon, og image, app assets, README banner) from `docs/brand/source/`. |
| `brand/render_splash_video.py` | Renders the frames of `docs/brand/splash_motion.mp4` (same motion as the app splash). |

The scheduled GitHub Actions in `.github/workflows/` call these when they need shell logic.

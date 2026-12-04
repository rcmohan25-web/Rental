# Release pack (version 1.0.0)

Everything needed to ship Rental 1.0.0 (prototype), run the demo and write the report. Owner: Mohan; each member
checks their own code explanation (`docs/team/<member>/README.md`) and fills in their rows of the test log.

| Document | Use it for |
| --- | --- |
| [release-runbook.md](release-runbook.md) | Set up the demo project from zero, create the signing key and the GitHub secrets, tag `v1.0.0`, deploy the admin panel, install the APK, roll back |
| [backup-and-restore.md](backup-and-restore.md) | What the weekly backup contains, how to restore it, the restore test record |
| [demo-script.md](demo-script.md) | The timed demo (two phones and Chrome) with accounts, what to say and a fallback for each step |
| [rehearsal-and-recording.md](rehearsal-and-recording.md) | Checklists for the day before, the hour before, and the backup screen recording |
| [test-log.md](test-log.md) | Automated results and the manual test matrix (plan section 14) to fill in on devices |
| [limitations-and-future-work.md](limitations-and-future-work.md) | The report section that separates built, manual and planned items |
| [release-notes.md](release-notes.md) | What is in 1.0.0, known issues, upgrade notes |
| [user-guide.md](user-guide.md) | How Borrowers, Renters and admins use the app (screenshots go in the report) |
| [../team/](../team/) | One folder per member: the files to explain, the questions examiners ask, short answers, build log, evidence |

## Plan deliverables (section 15) and where they are

| Deliverable | Where |
| --- | --- |
| APK | GitHub release `v1.0.0` (signed by `.github/workflows/release.yml`); install steps in the runbook |
| Hosted admin web | Cloudflare Pages project `rental-admin` (`deploy-admin.yml`); zip also on the release |
| Repository with README and setup guide | `README.md`, `docs/00-START-HERE.md`, `docs/setup/` |
| SQL migrations and seed | `supabase/migrations/` (34), `supabase/seed/seed.sql`, `demo_seed.sql`, `demo_scenario.sql` |
| Architecture, data model and lifecycle diagrams | `docs/architecture.md`, `docs/data-model.md`, `docs/state-machine.md` |
| Test plan with results and security tests | `docs/test-plan.md`, `docs/release/test-log.md`, `supabase/tests/security_regression.test.sql`, `docs/team/*/EVIDENCE.md` |
| Figma updated to the brand theme | Team Figma file (not in the repo); the app theme is `packages/rental_core/lib/theme/` |
| Demo video | Recorded with `rehearsal-and-recording.md`; store the link in `docs/team/mohan/EVIDENCE.md` |
| Individual code explanations | `docs/team/<member>/README.md` |
| Limitations and Future Work | `docs/release/limitations-and-future-work.md` |

# Launch checklist

The gate before real customers. Every line needs a name, a date and proof (a link or a file). The reasons and the order of
work are in [roadmap.md](roadmap.md). The admin panel's **Release checks** covers the technical settings of one Supabase
project; this list covers everything else.

**State on 30 Dec 2026: not ready.** The technical steps for production are in
[production-setup.md](operations/production-setup.md).

## Before a closed pilot
### Data and access
- [ ] Production project exists, separate from demo, with no demo accounts or demo data
- [ ] `tools/check_production.sql` says ok on every line
- [ ] A release build without backend keys refuses to start
- [ ] Password reset and e-mail confirmation work
- [ ] Two-step sign-in is required for admins and every admin set it up (Release checks shows it)
- [ ] Automatic daily backup is on, and a restore was done and checked, photos included
- [ ] Secrets are in a password manager that two people can open
- [ ] The repository is private, or its licence and content were reviewed for being public
- [ ] Release checks has no red line, and an outsider reviewed the security

### Law and trust
- [ ] Company and platform are registered
- [ ] A lawyer approved the terms, the [Peer-to-Peer terms](legal/peer-to-peer-terms-draft.md) if that mode will be used, the privacy policy and refund rules, and answered the deposit question
- [ ] The people who wrote the code signed an agreement about it
- [ ] Contact, complaint route and company details are visible in the app
- [ ] The prohibited items list is published and enforced

### Money
- [ ] eSewa works in live mode, tested with small real payments and refunds
- [ ] The QR images show Sapati's own accounts, and each was scanned and tested
- [ ] Every "prototype" and "test mode" text was checked and is still true, or was removed
- [ ] Daily reconciliation has an owner and was practised
- [ ] Refund and payout deadlines are written down

### Operation
- [ ] Two admins are trained: ID check, payments, disputes, incident
- [ ] Alerts reach a person, also at night
- [ ] The full [test list](operations/release-test-matrix.md) passed on two phones and Chrome
- [ ] Version 1.1.0 or newer is published, and its first week was [watched](operations/release-runbook.md#8-watch-the-first-week)
- [ ] Rollback was practised once ([record](operations/release-runbook.md#9-roll-back))

## Before opening to everyone
- [ ] The pilot ran for the agreed time without an open serious problem
- [ ] Google Play closed testing is finished and the listing is approved
- [ ] The data safety form matches what the app does ([google-play.md](operations/google-play.md))
- [ ] Account deletion works from a web page
- [ ] Map tiles, SMS and e-mail have providers with enough volume
- [ ] The app is usable in Nepali, or the owner decided to launch in English
- [ ] Support hours and answer times are published
- [ ] There is a budget for monthly costs, and an alert before a limit is reached

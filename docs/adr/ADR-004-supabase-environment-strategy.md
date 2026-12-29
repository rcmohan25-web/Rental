# ADR-004: Neither existing project becomes production

**Status:** Accepted, 29 Dec 2026 · **Approver:** Mohan Rokaya

## Context
There are two Supabase projects, rental-dev and rental-demo. Both were audited on 29 Dec 2026, read only.

| Criterion | rental-dev | rental-demo |
| --- | --- | --- |
| Schema | All 47 migrations | The same; columns, rules, functions, indexes and grants are identical |
| Data | Test data | Demo and test accounts, with bookings that involved no real money |
| Row level security | On for every table | On for every table |
| Backups | None by Supabase | Weekly encrypted dump; restore never tried |
| Region | Tokyo | Tokyo |
| Plan | Free | Free |

The schemas are equal, so nothing technical favours either one. The data favours neither: test accounts, test ID photos and
test payouts must not be mixed with real ones, and deleting them safely is more work than starting clean.

## Decision
- **rental-prod** is a new project, built only from the migrations in this repository.
- **rental-dev** stays development. **rental-demo** becomes the preview and acceptance environment.
- Region: Mumbai (`ap-south-1`), the nearest Supabase region to Nepal. A region cannot be changed later, so it is measured
  against Tokyo from a phone in Kathmandu before the project is created.
- It goes into its own organisation on the Pro plan, so that the other two can stay on the free plan.
- It is bought when load tests and release preparation begin, not before.

## Alternatives
- *Clean rental-demo and promote it:* saves one set-up, but keeps the region and the risk of leftover test data, and leaves
  no preview environment.
- *Supabase branches instead of a preview project:* needs a paid plan and gains little here.

## Consequences
From $25 a month ([Supabase pricing](https://supabase.com/pricing.md): daily backups kept 7 days, 8 GB database, 100,000
monthly users). Restoring to any minute costs from $100 a month more and is not proposed for the pilot. If all three projects
shared one Pro organisation, each further project would add about $10 a month. Supabase does not state whether a paid project
counts towards the two free ones; check it before paying.

# ADR-007: Owner and Renter everywhere people read; old wire names stay

**Status:** Proposed, 29 Dec 2026 · **Approver:** Mohan Rokaya

## Context
Phase 2 fixes the words: the **Owner** lends, the **Renter** takes. Until now the product called the lender *Renter* and the
taker *Borrower*. So "Renter" changes sides. A plain search and replace would swap permissions and payouts.

In the database the main columns are neutral: `lender_id` and `borrower_id`. But some stored values and function names use
`renter` for the lender: the terms audience, `renter_accepted`, `renter_decide_booking`, `list_renter_inbox`, `reviewer_role`.
Installed apps send and read them, and signed terms and frozen agreements contain them.

## Decision
| Layer | Change |
| --- | --- |
| App, admin panel, push, e-mail, PDF, documents | Owner and Renter |
| Dart code | Renamed too: first Renter to Owner everywhere, tests green, then Borrower to Renter. Two separate commits |
| Existing tables, columns, stored values, functions | **Not renamed.** Contract section 1 gets a table: `lender_*` and the old value `renter` mean Owner; `borrower_*` means Renter |
| New tables and fields | `owner_id` and `renter_id`. No new stored value or function uses a bare `renter` for a role |
| Terms | New versions with the new words. Versions people accepted and agreements already issued never change |

Only `fromJson`, `toJson` and the Supabase repositories know the old names. A test checks each old value against its new
meaning, including who is paid and who gets the deposit back.

## Alternatives
- *Rename the database as well:* consistent, but it rewrites most of the database functions, needs a second set for installed apps,
  and risks exactly the swap we want to avoid. It would bring nothing a user can see. It gets harder with real customers, so
  this is the time to choose it if it is wanted.
- *Keep the old words:* contradicts the specification.

## Consequences
This is the first build, so everything after it uses one language. Developers need the table until the old names disappear.

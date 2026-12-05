# Rental 1.0.0 (prototype), release notes

First complete release of **Rental by Sapati** for the Kathmandu valley: the Android app for Borrowers and Renters
and the Rental Admin web panel for Sapati staff.

**This is a prototype.** Payments, payouts, ID checks and legal action are done by people, outside the app; the terms
are templates, not legal advice. Use demo data only.

## What you can do

- **Borrowers:** browse and filter listings, see the fee and the refundable deposit separately, request dates, pay
  Sapati by eSewa, Khalti or bank QR and upload proof, show the six-digit handover code, confirm receipt, follow the
  deposit refund, rate the Renter, re-read and save as PDF the terms you accepted.
- **Renters:** list items with photos, accept requests after reading the renter terms, check the Borrower's ID and
  record the handover with the code, record the return or report damage, follow earnings, rate the Borrower.
- **Sapati admins:** check IDs, approve orders, verify payments, settle bookings, record payouts and refunds, decide
  disputes, manage users, terms and settings, review reports, see analytics and the audit log, and run the release
  checks.

## New in 1.0.0 (Phase 5)

- "Terms you accepted" in Profile and on each booking, with Share as PDF and Print.
- About screen: version, what is manual in the prototype, your data in short, open source licences.
- "Please update" and service notice bars, set by Sapati in the admin panel.
- Admin **Release checks**: settings, terms, admins, storage privacy, row level security, function hardening,
  signed-out access, scheduled jobs, Vault, minimum version; record the legal review of each terms version.
- The handover code secret moved into Supabase Vault (existing codes keep working).
- Brand launcher icon and splash; signed, obfuscated release builds.
- mobile number required, double-pay protection

## Install

Download `rental-1.0.0-arm64-v8a.apk` (almost every phone of the last five years) or `rental-1.0.0.apk` (any phone)
from this release, allow the browser to install apps when Android asks, install, then turn that permission off again.
Check the file with `SHA256SUMS.txt` if you received it from someone else. Android 7 or newer.

## Known issues

See `docs/release/limitations-and-future-work.md` ("Known limitations of 1.0.0"). Notifications appear inside the
app only; English only; the free backend pauses after about a week without use.

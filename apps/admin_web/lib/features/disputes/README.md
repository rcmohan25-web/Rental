# disputes

**Owner: Mohan** (Build 0.6, Phase 3)

Every booking after payment that needs an admin, and the case page where the admin decides.

Layout
- `routes.dart`: `/disputes` (queues), `/disputes/:id` (one case).
- `application/case_providers.dart`: `adminCasesProvider(queue)`, `adminCaseDetailProvider(id)`, `refreshCases`, `decisionLabel`.
- `presentation/disputes_screen.dart`: "Needs a decision" (damage, return issue, Borrower concern, late, overdue, in dispute) and "Handover and codes" (verified payments and items out, locked codes).
- `presentation/case_detail_screen.dart`: money snapshot, handover code state (never the code), pickup photos with the Borrower face and original ID and the checklist, Borrower receipt, return photos, damage claims, case record, ledger, and the **Decision** panel: Settle (no issues), Open dispute, Close without a deduction, Close with a deduction (1 to the deposit), Escalate (after the legal action period), Reset handover code.
- `presentation/widgets/case_card.dart`: `CaseCard` (also used by Settlement) and `flagTone`.

Rules shown to the admin
- Every decision needs a note; it is audited and only admins see it.
- Deductions come only from the deposit; anything above it is recorded as a claim to recover offline (`HonestyTexts.claimsRecorded`).
- "Legal action is an offline process. The app records evidence, deadlines and the case status. It files nothing and enforces nothing." (`HonestyTexts.legalOffline`).
- A late return without other issues is settled in Settlement with the approved late fee; here the admin decides only late returns that also have damage, a concern or an overdue case.
- Evidence photos are private (admin-only bucket) and load through signed URLs that expire: reload the case if a photo stops loading.

Rules: use repository interfaces from `rental_data` (fakes first), no direct Supabase calls from screens,
handle loading, empty and error states, edit only this folder (open an issue for anything else).

# settlement

**Owner: Mohan** (Build 0.6, Phase 3)

Settle smooth returns, then record every payout (Renter earning) and refund (Borrower deposit) that an admin made **outside the app**.

Layout
- `routes.dart`: `/settlement`.
- `application/ledger_providers.dart`: `adminLedgerProvider(status)`, `SettlementTab` (Ready to settle, Payouts and refunds due, Paid, Closed bookings).
- `presentation/settlement_screen.dart`: Ready list (`settle_booking`, one click), ledger lists with totals and **Record payout** (reference required, `admin_mark_ledger_paid`), closed bookings with the decision and any claim to recover offline.

Rules shown to the admin
- "Payouts and refunds are recorded here, but paid outside the app by an admin."
- Late returns and returns with an issue never appear in Ready: the server refuses them (`LATE_RULE_NOT_APPROVED`, `OPEN_CASE_EXISTS`); they are decided in Disputes.
- A 0 NPR row (whole deposit deducted) is already marked paid with reference NOTHING_DUE.
- Payout proof upload: the RPC accepts it; the screen records the reference only (Phase 4 adds the upload).

Rules: use repository interfaces from `rental_data` (fakes first), no direct Supabase calls from screens,
handle loading, empty and error states, edit only this folder (open an issue for anything else).

## Build 0.7
**Record payout** now opens a dialog with the transfer reference (required) and an optional screenshot of the transfer
(`payout_proof_picker.dart`, browser file picker, JPEG, PNG or WebP up to 5 MB). The file goes to the private
`payment-proof/<admin>/payouts/` folder and its path is stored on the ledger row.

# Admin guide

How Sapati staff use **Rental Admin** in Chrome. Words in **bold** are the buttons and screens.

After the password the panel asks for a six-digit code. The first time, scan the QR code with an authenticator app (for
example Google Authenticator). Lost phone: ask the owner of the platform.

| Screen | Use |
| --- | --- |
| Overview | Counts that need work, platform size, scheduled checks and **Run checks now** |
| ID verification queue | Compare the ID and face photo, verify or reject with a reason |
| Orders | Approve or decline accepted requests (when auto-approval is off or an ID was pending) |
| Payment verification | Compare the amount with the booking, verify or reject with a reason |
| eSewa payments (test) | Every online attempt; "refund due" rows need a manual refund |
| Settlement and ledger | Settle returned bookings, record payouts and refunds with a reference and screenshot |
| Disputes | Locked codes (reset), overdue items, damage and concerns: compare pickup and return photos, decide with a note, escalate |
| Users | Search, suspend with a reason, reactivate |
| Complaints | Answer every complaint before its deadline (nearest first, late ones in red). The user reads your answer; it is final |
| Reports | Decide reports, pause a reported listing |
| Moderation | Hide reviews, handle reported chat messages |
| Rental agreements | Open, print and check the agreement of a booking |
| Prohibited items | Words that stop a listing title, in groups. Add, change or switch a group off; it applies at once |
| Terms manager | Publish a new version per audience (applies to new requests only), and the privacy policy (applies at once) |
| Marketplace Settings | The active mode, its history, and the switch (below) |
| Platform settings | Commission, deposit rate and minimum, late fee, grace, expiry, legal period, retention, auto-approval (new requests only) |
| Analytics, Audit log | Activity charts; every admin change with before and after |
| Release checks | Go-live checklist, legal review of the terms, minimum app version, service notice |

## Long lists

A list shows its first 50 rows (20 for IDs and payments with photos). When there are more, the end of the list says so and has the
button **Show more**. Work queues start with what waits longest; closed and paid rows start with the newest. The sums above the
ledger count every row, also the ones not shown yet. After a decision the list starts again from the top.

## Switching the marketplace mode

**Marketplace Settings** shows the one mode that is active for everyone, who switched it last, what each mode means and how
many rentals are still running. The rules: [business-rules.md](business-rules.md), section 13.

**Do not switch a real marketplace to Peer-to-Peer yet.** Its terms are only a [draft](legal/peer-to-peer-terms-draft.md) and apps
older than 1.1.0 have no screens for it.

Before the first switch to Peer-to-Peer:
1. **Terms manager**: publish the Peer-to-Peer terms the lawyer wrote. Without them the button stays off.
2. Publish app version 1.1.0 or newer, and give people time to install it.
3. **Release checks**: set that version as the minimum app version. Until then the page shows a warning, because older apps
   only show an error.

To switch:
1. Press **Switch to ...** and read what changes.
2. Write the reason, type the name of the new mode, and press **Switch the mode**. It applies at once.
3. Check the entry under **History**.

| You see | What to do |
| --- | --- |
| "You can look, but not switch" | Your account has no permission. The owner of the platform gives it in SQL ([feature-setup.md](operations/feature-setup.md), part 12) |
| "The mode was switched while this page was open" | Another admin was faster. The page has loaded again; read the history before you switch |
| "No connection" in the dialog | Press the button again. If the first try did arrive, the panel says that the mode was switched already |

A switch never touches what exists. Running rentals finish as Managed Rental: keep checking payments, returns and disputes.
Conversations go on after a switch back. To undo a switch, switch back; both entries stay in the history.

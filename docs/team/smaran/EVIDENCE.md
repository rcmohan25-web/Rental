# Smaran's evidence

Recorded test runs for the money library, the Borrower features and QA. The release matrix itself is in
`docs/release/test-log.md`.

| Date | Who | What | Result |
| --- | --- | --- | --- |
| 25 Nov 2026 | Smaran | Money logic and fixtures on the Dart SDK outside Flutter (15 cases, contract v0.3 rules) | 0 failures |
| 26 Nov 2026 | Smaran | `flutter test` in `apps/mobile` on Flutter 3.47.3 | 5 passed, 3 failed (small test screen); fixed with a tall test surface |
| 27 Nov 2026 | Build 0.4 build environment | Money rules with the minimum deposit through `money.dart` on the plain Dart SDK (34 checks) and the same 14 breakdown cases through SQL `calculate_money` on PostgreSQL 16 | 0 failures, 0 mismatches |
| 28 Nov 2026 | Smaran | `flutter analyze` after merging the Phase 1 identity PR | No issues found |
| 3 Dec 2026 | Mohan's machine (Build 0.7) | all mobile and admin tests, including the notifications, reviews, analytics and audit log screens | pass |

## To do (record here when done)

| Check | Command | Result |
| --- | --- | --- |
| Money parity after the late rule | `cd packages/rental_core && flutter test test/money_test.dart` | |
| Mobile and admin tests | `flutter test` in `apps/mobile` and `apps/admin_web` | |
| Integration test on a phone | `cd apps/mobile && flutter test integration_test/app_smoke_test.dart -d <device>` | |
| Manual matrix rows you own | `docs/release/test-log.md` | |
| Accessibility rows (text scale, TalkBack) | `docs/release/test-log.md` | |

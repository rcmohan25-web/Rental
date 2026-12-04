# shared/

Data shared by the Dart tests and the SQL tests so the two implementations cannot drift apart.

- `fixtures/money_cases.json` (Smaran, reviewed by Srijan): breakdown cases (days, fee, deposit with the minimum,
  commission, earning, total), the approved late-fee cases and invalid inputs. Read by
  `packages/rental_core/test/money_test.dart`; the SQL runners check the same cases (`supabase/tests/approved_money_cases.json`
  and the late-fee section of `phase4_regression.test.sql`). Add a case here first when a money rule changes.

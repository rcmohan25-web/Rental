"""One-off, safe to run twice. Run from the repo root:
    python supabase/tests/apply_build_0_5_patches.py

1. run_local_regression.py: add the phase2 suite (74 assertions) to the expected counts and the fresh run.
2. phase0_regression.test.sql: submit_payment_proof now takes the payment channel (contract order:
   channel before app version), and admin_approve_order(FALSE) is no longer "not approved": it needs a reason.
3. check_concurrent_overlap.py: renter_decide_booking now auto-declines overlapping pending requests, so the
   losing concurrent accept sees INVALID_STATE (its request was declined) instead of DATES_TAKEN. Both mean
   "rejected because the dates went to the other request".
"""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def patch(path, old, new, marker):
    file = ROOT / path
    text = file.read_text(encoding="utf-8")
    if marker in text:
        print(f"already patched: {path} ({marker[:30]})")
        return
    if old not in text:
        raise SystemExit(f"expected text not found in {path}: {old!r}")
    file.write_text(text.replace(old, new), encoding="utf-8")
    print(f"patched: {path}")


patch("supabase/tests/run_local_regression.py",
      '"phase1_regression.test.sql": 40}',
      '"phase1_regression.test.sql": 40, "phase2_regression.test.sql": 74}',
      '"phase2_regression.test.sql": 74')
patch("supabase/tests/run_local_regression.py",
      '"corrections_regression.test.sql", "phase1_regression.test.sql"]',
      '"corrections_regression.test.sql", "phase1_regression.test.sql", "phase2_regression.test.sql"]',
      '"phase1_regression.test.sql", "phase2_regression.test.sql"]')
patch("supabase/tests/phase0_regression.test.sql",
      "'ref','test')$$",
      "'ref','esewa','test')$$",
      "'ref','esewa','test')$$")
patch("supabase/tests/phase0_regression.test.sql",
      "admin_approve_order('c2400000-0000-0000-0000-000000000001',FALSE,'test')$$,'P0001','ORDER_REJECTION_NOT_APPROVED','undefined rejection is blocked'",
      "admin_approve_order('c2400000-0000-0000-0000-000000000001',FALSE)$$,'P0001','REASON_REQUIRED','rejection needs a reason'",
      "'REASON_REQUIRED','rejection needs a reason'")
patch("supabase/tests/check_concurrent_overlap.py",
      "if 'DATES_TAKEN' in str(error):",
      "if 'DATES_TAKEN' in str(error) or 'INVALID_STATE' in str(error):",
      "'INVALID_STATE' in str(error)")

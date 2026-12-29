"""Run every Rental migration and pgTAP suite on a plain PostgreSQL server, without Docker.

Use this when the Supabase CLI stack is not available (CI without Docker, a laptop,
the build environment). It is a check of the SQL only: pg_cron, Storage HTTP, Realtime, Auth
and the Edge Functions are NOT exercised. The Supabase stack run (run_local_regression.py) stays
the reference.

  python -B tools/sql_standalone/run_standalone.py [--install-shim] [--keep]

Needs: psql on PATH, a PostgreSQL 15+ server you can reach as a superuser (PGHOST, PGPORT,
PGUSER, PGPASSWORD as usual), and either real pgTAP or --install-shim (copies the pgTAP shim
into the server's extension folder; needs write access there, so normally a scratch server).
Each run creates a new database rental_standalone_<timestamp>; it is dropped at the end unless
--keep is given. Nothing else on the server is touched.
"""
import argparse
import json
import re
import shutil
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

import check_mode_switch
import check_requests

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
MIGRATIONS = ROOT / "supabase" / "migrations"
TESTS = ROOT / "supabase" / "tests"
# Suites in order, with the number of assertions each must report.
SUITES = [
    ("core_schema.test.sql", 101),
    ("integrity_rules.test.sql", 85),
    ("catalogue_and_settings.test.sql", 40),
    ("request_to_payment.test.sql", 74),
    ("handover_to_settlement.test.sql", 129),
    ("jobs_and_engagement.test.sql", 153),
    ("release_readiness.test.sql", None),
    ("security.test.sql", None),
    ("phone_and_retry_safety.test.sql", None),
    ("push_and_email.test.sql", None),
    ("esewa_gateway.test.sql", None),
    ("auto_accept_and_delivery.test.sql", None),
    ("trust_and_chat.test.sql", None),
    ("operations.test.sql", None),
    ("rental_agreement.test.sql", None),
    ("admin_two_step.test.sql", None),
    ("legal_info.test.sql", None),
    ("complaints.test.sql", None),
    ("prohibited_items.test.sql", None),
    ("marketplace_modes.test.sql", None),
    ("conversations.test.sql", None),
    ("speed_and_lists.test.sql", None),
]


def psql(db, sql=None, file=None):
    args = ["psql", "-X", "-q", "-A", "-t", "-v", "ON_ERROR_STOP=1", "-d", db]
    if file:
        args += ["-f", str(file)]
    run = subprocess.run(args, input=sql, text=True, capture_output=True)
    if run.returncode:
        raise SystemExit(f"psql failed on {file or 'inline SQL'}:\n{run.stderr}\n{run.stdout}")
    return run.stdout


def money_checks(test):
    """Same as run_local_regression.py: the shared money fixtures are appended to the integrity rules suite."""
    cases = json.loads((TESTS / "approved_money_cases.json").read_text())["cases"]
    checks = []
    for case in cases:
        days, daily, declared, commission, deposit = (
            case[k] for k in ("days", "daily_npr", "declared_npr", "commission_bps", "deposit_bps"))
        expected = json.dumps(case["expected"]).replace("'", "''")
        label = ("shared money fixture: " + case["id"]).replace("'", "''")
        checks.append(f"SELECT is(rental_private.calculate_money({days},{daily},{declared},"
                      f"{commission}/10000.0,{deposit}/10000.0),'{expected}'::jsonb,'{label}');")
    return test.replace("SELECT * FROM finish();", "\n".join(checks) + "\nSELECT * FROM finish();")


def expected_count(path, fixed):
    if fixed is not None:
        return fixed
    m = re.search(r"^-- assertions: (\d+)", path.read_text(), re.M)
    return int(m.group(1)) if m else None


def check_tap(name, out, expected):
    lines = re.findall(r"^(not )?ok (\d+)(?: - (.*))?$", out, re.M)
    failed = [(n, d) for bad, n, d in lines if bad]
    numbers = [int(n) for _, n, _ in lines]
    plan = re.findall(r"^1\.\.(\d+)$", out, re.M)
    problems = []
    if failed:
        problems.append("failed: " + "; ".join(f"#{n} {d}" for n, d in failed[:10]))
    if numbers != list(range(1, len(numbers) + 1)):
        problems.append("numbering is not 1..N")
    if plan != [str(len(numbers))]:
        problems.append(f"plan line {plan} does not match {len(numbers)} assertions")
    if expected is not None and len(numbers) != expected:
        problems.append(f"expected {expected} assertions, got {len(numbers)}")
    return len(numbers), problems


def install_shim():
    sharedir = ""
    try:
        sharedir = subprocess.run(["pg_config", "--sharedir"], text=True, capture_output=True).stdout.strip()
    except FileNotFoundError:
        pass
    if not sharedir:
        # The server knows its own share directory (needs a superuser, which this tool needs anyway).
        sharedir = psql("postgres", "SELECT setting FROM pg_config WHERE name = 'SHAREDIR';").strip()
    if not sharedir:
        raise SystemExit("Cannot find the PostgreSQL share directory: install the shim by hand (see README.md)")
    ext = Path(sharedir) / "extension"
    if (ext / "pgtap.control").exists() and "shim" not in (ext / "pgtap.control").read_text():
        print("real pgTAP is installed, shim not needed")
        return
    (ext / "pgtap.control").write_text(
        "# pgTAP shim for Rental standalone SQL checks\ncomment = 'pgTAP shim (Rental)'\n"
        "default_version = '0.0.1'\nrelocatable = false\nschema = extensions\nsuperuser = true\n")
    shutil.copy(HERE / "pgtap_shim.sql", ext / "pgtap--0.0.1.sql")
    print(f"pgTAP shim installed in {ext}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--install-shim", action="store_true")
    ap.add_argument("--keep", action="store_true", help="keep the database afterwards")
    ap.add_argument("--seed", action="store_true", help="also apply seed/seed.sql at the end")
    args = ap.parse_args()
    if args.install_shim:
        install_shim()
    db = "rental_standalone_" + datetime.now(timezone.utc).strftime("%Y%m%d%H%M%S")
    psql("postgres", f"CREATE DATABASE {db};")
    print(f"database {db}")
    total, bad = 0, False
    try:
        psql(db, file=HERE / "supabase_standin.sql")
        files = sorted(MIGRATIONS.glob("*.sql"))
        for f in files:
            psql(db, "BEGIN;\n" + f.read_text() + "\nCOMMIT;")
        print(f"{len(files)} migrations applied")
        for name, fixed in SUITES:
            path = TESTS / name
            if not path.exists():
                print(f"{name}: missing, skipped")
                continue
            test = path.read_text()
            if name == "integrity_rules.test.sql":
                test = money_checks(test)
            out = psql(db, test)
            count, problems = check_tap(name, out, expected_count(path, fixed))
            total += count
            print(f"{name}: {count} assertions, " + ("OK" if not problems else "PROBLEMS: " + " | ".join(problems)))
            bad = bad or bool(problems)
        # Last, because they keep their rows. They exit with an error themselves.
        check_requests.run(db)
        check_mode_switch.run(db)
        if args.seed:
            psql(db, file=ROOT / "supabase" / "seed" / "seed.sql")
            print("seed.sql applied")
        print(f"TOTAL {total} assertions, " + ("0 failures" if not bad else "FAILURES (see above)"))
    finally:
        if not args.keep:
            psql("postgres", f"DROP DATABASE IF EXISTS {db} WITH (FORCE);")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()

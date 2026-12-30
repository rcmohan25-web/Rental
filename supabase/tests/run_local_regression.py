"""Run SQL tests without resetting or deleting any database.

upgrade: apply pending source migrations and tests in one rolled-back transaction.
fresh: create a uniquely named local test database, bootstrap schema-only local
Supabase service schemas, and apply the full project chain. Never drops the DB.
Only the fixed local Docker container is addressed; no cloud credentials used.
"""
import argparse
import json
from datetime import datetime, timezone
from pathlib import Path
import re
import subprocess
import uuid

ROOT = Path(__file__).resolve().parents[2]
CONTAINER = "supabase_db_Rental"
RESULTS = ROOT / "supabase" / "tests" / "results"
EXPECTED = {"core_schema.test.sql": 101, "integrity_rules.test.sql": 85,
            "legacy_upgrade.test.sql": 10, "catalogue_and_settings.test.sql": 40, "request_to_payment.test.sql": 74, "handover_to_settlement.test.sql": 129,
            "jobs_and_engagement.test.sql": 153, "release_readiness.test.sql": 69, "security.test.sql": 74,
            "phone_and_retry_safety.test.sql": 54,
            "push_and_email.test.sql": 57, "esewa_gateway.test.sql": 49,
            "auto_accept_and_delivery.test.sql": 69, "trust_and_chat.test.sql": 64,
            "operations.test.sql": 16, "rental_agreement.test.sql": 25,
            "admin_two_step.test.sql": 26, "legal_info.test.sql": 34, "complaints.test.sql": 47,
            "prohibited_items.test.sql": 45, "marketplace_modes.test.sql": 70,
            "conversations.test.sql": 118, "speed_and_lists.test.sql": 67}


def command(args, sql=None):
    result = subprocess.run(args, input=sql, text=True, capture_output=True)
    if result.returncode:
        raise RuntimeError(result.stderr + "\n" + result.stdout)
    return result.stdout


def psql(database, sql):
    return command(["docker", "exec", "-i", CONTAINER, "psql", "-U", "postgres",
                    "-d", database, "-X", "-A", "-t", "-v", "ON_ERROR_STOP=1"], sql)


def check_tap(output, expected):
    assertions = re.findall(r"^(not )?ok (\d+)(?:\s|$)", output, re.M)
    plans = re.findall(r"^1\.\.(\d+)$", output, re.M)
    if (any(failed for failed, _ in assertions) or plans != [str(expected)]
            or [int(number) for _, number in assertions] != list(range(1, expected + 1))
            or re.search(r"^Bail out!", output, re.M)):
        raise RuntimeError("Incomplete or failing TAP output; see saved log")
    return len(assertions)


def run(mode):
    migrations = sorted((ROOT / "supabase" / "migrations").glob("*.sql"))
    suites = ["legacy_upgrade.test.sql"] if mode == "legacy" else ["core_schema.test.sql", "integrity_rules.test.sql", "catalogue_and_settings.test.sql", "request_to_payment.test.sql", "handover_to_settlement.test.sql", "jobs_and_engagement.test.sql", "release_readiness.test.sql", "security.test.sql", "phone_and_retry_safety.test.sql", "push_and_email.test.sql", "esewa_gateway.test.sql", "auto_accept_and_delivery.test.sql", "trust_and_chat.test.sql", "operations.test.sql", "rental_agreement.test.sql", "admin_two_step.test.sql", "legal_info.test.sql", "complaints.test.sql", "prohibited_items.test.sql", "marketplace_modes.test.sql", "conversations.test.sql", "speed_and_lists.test.sql"]
    run_id = datetime.now(timezone.utc).strftime("%Y%m%d%H%M%S") + "_" + uuid.uuid4().hex[:6]
    RESULTS.mkdir(exist_ok=True)
    database = "postgres"
    # Database health is checked without stopping, starting or resetting services.
    command(["docker", "exec", CONTAINER, "pg_isready", "-U", "postgres"])
    if mode in ("fresh", "legacy"):
        database = "rental_test_" + run_id
        service_schema = command(["docker", "exec", CONTAINER, "pg_dump", "-U", "postgres",
                                  "-d", "postgres", "--schema-only", "--schema=auth",
                                  "--schema=storage", "--schema=extensions", "--no-owner"])
        # These project objects will instead be installed by the original migration.
        service_schema = re.sub(r"^CREATE TRIGGER on_auth_user_created .*?;\n", "", service_schema, flags=re.M | re.S)
        service_schema = re.sub(r"^CREATE POLICY .*?;\n", "", service_schema, flags=re.M | re.S)
        # Service-role defaults belong to the service owners, not postgres.
        # Existing service-object grants above are retained for RLS tests.
        service_schema = re.sub(r"^ALTER DEFAULT PRIVILEGES .*?;\n", "", service_schema, flags=re.M | re.S)
        command(["docker", "exec", CONTAINER, "createdb", "-U", "postgres", database])
        psql(database, 'CREATE SCHEMA extensions; CREATE EXTENSION pgcrypto WITH SCHEMA extensions; '
                       'CREATE EXTENSION "uuid-ossp" WITH SCHEMA extensions;')
        service_schema = service_schema.replace("CREATE SCHEMA extensions;", "")
        psql(database, service_schema)
        psql(database, "CREATE PUBLICATION supabase_realtime;")
        print(f"isolated database={database}", flush=True)
        # Commit each file separately, matching migration transaction boundaries.
        for migration in migrations:
            if mode == "legacy" and migration.name.startswith("20261124011500"):
                psql(database, (Path(__file__).parent / "legacy_before_corrections.sql").read_text())
            psql(database, "BEGIN;\n" + migration.read_text() + "\nCOMMIT;")
    else:
        applied = set(psql(database, "SELECT version FROM supabase_migrations.schema_migrations;").splitlines())
        pending = [p for p in migrations if p.name.split("_")[0] not in applied]
    for name in suites:
        test = (Path(__file__).parent / name).read_text()
        if name == "integrity_rules.test.sql":
            cases = json.loads((Path(__file__).parent / "approved_money_cases.json").read_text())["cases"]
            checks = []
            for case in cases:
                values = [case[k] for k in ("days", "daily_npr", "declared_npr", "commission_bps", "deposit_bps")]
                if any(type(v) is not int for v in values):
                    raise ValueError("Money fixture inputs must be integers")
                days, daily, declared, commission, deposit = values
                expected = json.dumps(case["expected"]).replace("'", "''")
                label = ("shared money fixture: " + case["id"]).replace("'", "''")
                checks.append(f"SELECT is(rental_private.calculate_money({days},{daily},{declared},{commission}/10000.0,{deposit}/10000.0),'{expected}'::jsonb,'{label}');")
            test = test.replace("SELECT * FROM finish();", "\n".join(checks) + "\nSELECT * FROM finish();")
        if mode == "upgrade":
            # Reapply and roll back pending migrations independently for each suite.
            test = "BEGIN;\n" + "\n".join(p.read_text() for p in pending) + "\n" + test.replace("BEGIN;", "", 1)
        log = RESULTS / f"{run_id}_{mode}_{name}.log"
        try:
            output = psql(database, test)
        except RuntimeError as error:
            log.write_text(str(error), encoding="utf-8")
            raise
        log.write_text(f"database={database}\n" + output, encoding="utf-8")
        count = check_tap(output, EXPECTED[name])
        print(f"mode={mode} database={database} suite={name} assertions={count} failures=0 log={log}")
    if mode in ("fresh", "legacy"):
        print("Isolated test database retained; no database was reset or deleted.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("mode", choices=["upgrade", "fresh", "legacy"])
    run(parser.parse_args().mode)

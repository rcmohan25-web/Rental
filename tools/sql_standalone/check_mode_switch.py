"""Requests that run while the marketplace mode is switched, with several real connections.

run_standalone.py calls it after the suites, on its own throw-away database. By hand:
  python3 -B tools/sql_standalone/check_mode_switch.py <rental_standalone_... database>

1. A switch waits for a request in progress, and a request after the switch is refused.
2. Two admins switch at the same version: exactly one succeeds.
3. Many requests and first messages during many switches: every booking has a version in which Managed Rental was
   active, every conversation one in which Peer-to-Peer was.
4. One person starts conversations over several connections at once: the limit of 10 a day holds.
"""
import re
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor

ADMINS = ["a3900000-0000-0000-0000-000000000001", "a3900000-0000-0000-0000-000000000002"]
OWNER = "a3900000-0000-0000-0000-000000000003"
RENTERS = [f"a3900000-0000-0000-0000-00000000001{n}" for n in range(4)]
ITEM = "b3900000-0000-0000-0000-000000000001"
# People who write first messages: 10 each, the limit of a day.
TALKERS = [f"a3900000-0000-0000-0000-0000000001{n:02d}" for n in range(25)]
PLACES = [f"b3900000-0000-0000-0000-0000000001{n:02d}" for n in range(15)]
SWITCHES, REQUESTS = 40, 60


def psql(db, sql, stop=True):
    """Runs a script; every statement is its own transaction unless the script says otherwise."""
    run = subprocess.run(["psql", "-X", "-q", "-A", "-t", "-v", f"ON_ERROR_STOP={int(stop)}", "-d", db],
                         input=sql, text=True, capture_output=True)
    if stop and run.returncode:
        raise RuntimeError(run.stderr)
    return run.stdout, run.stderr


def sign_in(user):
    return ("SELECT set_config('request.jwt.claims','{\"sub\":\"%s\",\"role\":\"authenticated\"}',FALSE) \\g /dev/null\n"
            "SET ROLE authenticated;\n" % user)


def request(day):
    return f"public.create_booking_request('{ITEM}',CURRENT_DATE+{day},CURRENT_DATE+{day})->>'id'"


def first_message(place):
    return f"SELECT public.start_conversation('{place}','Hello')->>'conversation_id';\n"


def switch_sql(reason):
    """Switches to the other mode at the version read just before."""
    return ("SELECT public.admin_set_marketplace_mode(CASE c->>'active_mode' WHEN 'managed_rental' THEN 'peer_to_peer' "
            "ELSE 'managed_rental' END,(c->>'version')::BIGINT,'%s')->>'active_mode' "
            "FROM (SELECT public.get_marketplace_config() AS c) x;\n" % reason)


def set_up(db):
    people = ADMINS + [OWNER] + RENTERS + TALKERS
    psql(db, "BEGIN;\n" + "\n".join(
        f"INSERT INTO auth.users(id,email) VALUES('{p}','{p}@test.invalid');" for p in people) + f"""
UPDATE public.profiles SET role='admin' WHERE id = ANY('{{{",".join(ADMINS)}}}');
UPDATE public.profiles SET kyc_status='verified' WHERE id = ANY('{{{",".join([OWNER] + RENTERS + TALKERS)}}}');
INSERT INTO public.admin_permissions(user_id,permission) SELECT unnest('{{{",".join(ADMINS)}}}'::UUID[]),'marketplace_mode';
DELETE FROM public.app_settings WHERE key IN ('admin_two_step_required','phone_required');
INSERT INTO public.app_settings(key,value) VALUES ('commission_rate','0.1'),('deposit_rate','0.2'),('min_declared_value','2000'),
 ('min_deposit_amount','0'),('request_expiry_hours','48'),('auto_approve_orders','false')
 ON CONFLICT (key) DO UPDATE SET value=EXCLUDED.value;
INSERT INTO public.terms_documents(title,version,content,status,audience,is_active,published_at)
 SELECT a || ' terms','race','Test terms.','published',a,TRUE,NOW()
 FROM unnest(ARRAY['general','borrower','renter','peer_to_peer']) a
 WHERE NOT EXISTS (SELECT 1 FROM public.terms_documents t WHERE t.audience=a AND t.is_active);
INSERT INTO storage.objects(bucket_id,name) VALUES('item-photos','{OWNER}/a.jpg');
INSERT INTO public.items(id,lender_id,title,daily_rate,declared_value,pickup_area,status,category,condition,photo_paths)
 SELECT x,'{OWNER}','Race tent',100,2000,'Kathmandu','active','camping','good',ARRAY['{OWNER}/a.jpg']
 FROM unnest('{{{",".join([ITEM] + PLACES)}}}'::UUID[]) x;
INSERT INTO public.peer_terms_acceptances(user_id,terms_document_id,app_version)
 SELECT u,t.id,'race' FROM unnest('{{{",".join(TALKERS)}}}'::UUID[]) u, public.terms_documents t WHERE t.audience='peer_to_peer' AND t.is_active;
COMMIT;""")


def check(ok, text):
    if not ok:
        raise SystemExit(f"check_mode_switch: FAILED: {text}")
    print(f"mode switch: {text}, OK")


def run(db):
    if not re.fullmatch(r"rental_standalone_[0-9]+", db):
        raise SystemExit("Only a database created by run_standalone.py is allowed")
    set_up(db)
    with ThreadPoolExecutor(max_workers=10) as pool:
        # 1. The request keeps its transaction open; the switch starts in the meantime.
        slow = pool.submit(psql, db, sign_in(RENTERS[0]) + f"BEGIN; SELECT {request(1)}; SELECT pg_sleep(1.5) \\g /dev/null\nCOMMIT;")
        time.sleep(0.5)
        started = time.monotonic()
        # The switch and the count are two statements, so the count sees what was committed when the switch got through.
        out, _ = psql(db, sign_in(ADMINS[0]) + switch_sql("Race 1") + "RESET ROLE;\n"
                      f"SELECT count(*) FROM public.bookings WHERE item_id='{ITEM}';")
        waited = time.monotonic() - started
        slow.result()
        check(out.split() == ["peer_to_peer", "1"] and waited > 0.5, "a switch waits for the request in progress")
        _, err = psql(db, sign_in(RENTERS[1]) + f"SELECT {request(2)};", stop=False)
        check("MODE_NOT_ACTIVE" in err, "a request after the switch is refused")

        # 2. Both admins saw the same version.
        version = psql(db, "SELECT version FROM public.marketplace_config;")[0].strip()
        both = [pool.submit(psql, db, sign_in(a) + "BEGIN;\nSELECT public.admin_set_marketplace_mode('managed_rental',"
                            f"{version},'Race 2')->>'version';\nSELECT pg_sleep(0.5) \\g /dev/null\nCOMMIT;", False) for a in ADMINS]
        results = [f.result() for f in both]
        now = psql(db, "SELECT version FROM public.marketplace_config;")[0].strip()
        check(sorted("STALE_VERSION" in err for _, err in results) == [False, True] and int(now) == int(version) + 1,
              "of two admins at the same version exactly one switches")

        # 3. The storm. Refused requests are expected; any other error is not.
        storm = [pool.submit(psql, db, sign_in(r) + "".join(
            f"SELECT {request(10 + n * REQUESTS + i)};\nSELECT pg_sleep(0.01) \\g /dev/null\n" for i in range(REQUESTS)), False) for n, r in enumerate(RENTERS)]
        talk = [pool.submit(psql, db, "".join(
            sign_in(t) + "".join(first_message(p) + "SELECT pg_sleep(0.01) \\g /dev/null\n" for p in PLACES[:10]) + "RESET ROLE;\n"
            for t in TALKERS[n * 6:n * 6 + 6]), False) for n in range(3)]
        flips = pool.submit(psql, db, sign_in(ADMINS[0]) + (switch_sql("Race 3") + "SELECT pg_sleep(0.01) \\g /dev/null\n") * SWITCHES)
        errors = [line for f in storm for line in f.result()[1].splitlines() if line.startswith("ERROR")]
        talk_errors = [line for f in talk for line in f.result()[1].splitlines() if line.startswith("ERROR")]
        flips.result()
    made, wrong = map(int, psql(db, f"""
WITH modes AS (SELECT (after_value->>'version')::BIGINT AS version, after_value->>'active_mode' AS mode FROM public.audit_log
     WHERE action='set_marketplace_mode' UNION ALL SELECT 1,'managed_rental')
SELECT count(*) || ' ' || count(*) FILTER (WHERE m.mode IS DISTINCT FROM b.marketplace_mode)
FROM public.bookings b LEFT JOIN modes m ON m.version=b.marketplace_config_version WHERE b.item_id='{ITEM}';""")[0].split())
    refused = sum("MODE_NOT_ACTIVE" in e for e in errors)
    other = sorted({e for e in errors if "MODE_NOT_ACTIVE" not in e})
    check(not other and made - 1 + refused == len(RENTERS) * REQUESTS and made > 1 and refused > 0,
          f"{made - 1} requests made and {refused} refused during {SWITCHES} switches {other or ''}".rstrip())
    check(wrong == 0, "every booking has a version in which Managed Rental was active")
    begun, wrong = map(int, psql(db, """
WITH modes AS (SELECT (after_value->>'version')::BIGINT AS version, after_value->>'active_mode' AS mode FROM public.audit_log
     WHERE action='set_marketplace_mode')
SELECT count(*) || ' ' || count(*) FILTER (WHERE m.mode IS DISTINCT FROM c.marketplace_mode)
FROM public.conversations c LEFT JOIN modes m ON m.version=c.marketplace_config_version;""")[0].split())
    refused = sum("MODE_NOT_ACTIVE" in e for e in talk_errors)
    other = sorted({e for e in talk_errors if "MODE_NOT_ACTIVE" not in e})
    check(not other and begun + refused == 180 and begun > 0 and refused > 0 and wrong == 0,
          f"{begun} conversations begun and {refused} refused, each in a version with Peer-to-Peer {other or ''}".rstrip())

    # 4. The same person on three connections.
    if psql(db, "SELECT active_mode FROM public.marketplace_config;")[0].strip() == "managed_rental":
        psql(db, sign_in(ADMINS[0]) + switch_sql("Race 4"))
    with ThreadPoolExecutor(max_workers=3) as pool:
        list(pool.map(lambda n: psql(db, sign_in(TALKERS[-1]) + "".join(map(first_message, PLACES[n::3])), False), range(3)))
    begun = int(psql(db, f"SELECT count(*) FROM public.conversations WHERE renter_id='{TALKERS[-1]}';")[0])
    check(begun == 10, f"15 first messages at once make {begun} conversations")


if __name__ == "__main__":
    run(sys.argv[1])

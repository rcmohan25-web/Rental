"""Booking requests that run at the same time, with several real connections.

run_standalone.py calls it after the suites, on its own throw-away database. By hand:
  python3 -B tools/sql_standalone/check_requests.py <rental_standalone_... database>

1. A request for one listing does not wait for a request for another one, also when both belong to the same Owner.
2. A change of the settings waits for a request in progress, and a request waits for a change: no request mixes two rates.
3. A suspension of the Owner waits for the request in progress.
4. Many overlapping requests accepted at the same moment: exactly one becomes a booking.
"""
import re
import sys
import time
from concurrent.futures import ThreadPoolExecutor

from check_mode_switch import psql, sign_in

ADMIN = "a5200000-0000-0000-0000-000000000001"
OWNER = "a5200000-0000-0000-0000-000000000002"
RENTERS = [f"a5200000-0000-0000-0000-00000000001{n}" for n in range(8)]
ITEMS = [f"b5200000-0000-0000-0000-00000000000{n}" for n in range(4)]


def set_up(db):
    people = [ADMIN, OWNER] + RENTERS
    psql(db, "BEGIN;\n" + "\n".join(
        f"INSERT INTO auth.users(id,email) VALUES('{p}','{p}@test.invalid');" for p in people) + f"""
UPDATE public.profiles SET role='admin' WHERE id='{ADMIN}';
UPDATE public.profiles SET kyc_status='verified' WHERE id = ANY('{{{",".join([OWNER] + RENTERS)}}}');
DELETE FROM public.app_settings WHERE key IN ('admin_two_step_required','phone_required');
INSERT INTO public.app_settings(key,value) VALUES ('commission_rate','0.1'),('deposit_rate','0.2'),('min_declared_value','2000'),
 ('min_deposit_amount','0'),('request_expiry_hours','48'),('auto_approve_orders','false')
 ON CONFLICT (key) DO UPDATE SET value=EXCLUDED.value;
INSERT INTO public.terms_documents(title,version,content,status,audience,is_active,published_at)
 SELECT a || ' terms','race','Test terms.','published',a,TRUE,NOW() FROM unnest(ARRAY['general','borrower','renter']) a
 WHERE NOT EXISTS (SELECT 1 FROM public.terms_documents t WHERE t.audience=a AND t.is_active);
INSERT INTO storage.objects(bucket_id,name) VALUES('item-photos','{OWNER}/a.jpg');
INSERT INTO public.items(id,lender_id,title,daily_rate,declared_value,pickup_area,status,category,condition,photo_paths)
 SELECT x,'{OWNER}','Busy tent',100,2000,'Kathmandu','active','camping','good',ARRAY['{OWNER}/a.jpg']
 FROM unnest('{{{",".join(ITEMS)}}}'::UUID[]) x;
COMMIT;""")


def request(item, day):
    return f"public.create_booking_request('{item}',CURRENT_DATE+{day},CURRENT_DATE+{day}+2)"


def check(ok, text):
    if not ok:
        raise SystemExit(f"check_requests: FAILED: {text}")
    print(f"requests: {text}, OK")


def while_open(pool, db, renter, item, day, then):
    """Runs `then` while a request is in a transaction that stays open for 1.5 seconds. Gives its output and time."""
    slow = pool.submit(psql, db, sign_in(renter) + f"BEGIN; SELECT {request(item, day)}->>'id' \\g /dev/null\n"
                                                   "SELECT pg_sleep(1.5) \\g /dev/null\nCOMMIT;")
    time.sleep(0.5)
    started = time.monotonic()
    out, _ = psql(db, then)
    waited = time.monotonic() - started
    slow.result()
    return out.strip(), waited


def run(db):
    if not re.fullmatch(r"rental_standalone_[0-9]+", db):
        raise SystemExit("Only a database created by run_standalone.py is allowed")
    set_up(db)
    with ThreadPoolExecutor(max_workers=10) as pool:
        out, waited = while_open(pool, db, RENTERS[0], ITEMS[0], 1, sign_in(RENTERS[1]) + f"SELECT {request(ITEMS[1], 1)}->>'status';")
        check(out == "requested" and waited < 0.7, "two listings of one Owner are requested side by side")

        out, waited = while_open(pool, db, RENTERS[0], ITEMS[0], 11, sign_in(ADMIN)
                                 + "SELECT public.admin_update_setting('commission_rate','0.15') IS NOT NULL;")
        check(out == "t" and waited > 0.5, "a change of the settings waits for the request in progress")
        change = pool.submit(psql, db, sign_in(ADMIN) + "BEGIN; SELECT public.admin_update_setting('commission_rate','0.12') \\g /dev/null\n"
                             "SELECT pg_sleep(1) \\g /dev/null\nCOMMIT;")
        time.sleep(0.4)
        out, _ = psql(db, sign_in(RENTERS[2]) + f"SELECT ({request(ITEMS[1], 11)}->>'commission_rate')::NUMERIC;")
        change.result()
        check(float(out) == 0.12, "a request during a change waits and takes the new rate")

        out, waited = while_open(pool, db, RENTERS[0], ITEMS[0], 21, sign_in(ADMIN)
                                 + f"SELECT public.admin_set_user_status('{OWNER}','suspended','Race') IS NOT NULL;")
        check(waited > 0.5, "a suspension waits for the request in progress")
        psql(db, sign_in(ADMIN) + f"SELECT public.admin_set_user_status('{OWNER}','active','Race');"
                 f"RESET ROLE; UPDATE public.items SET status='active' WHERE lender_id='{OWNER}';")

        # Eight people ask for overlapping days at once; the Owner accepts all of them at once.
        made = list(pool.map(lambda r: psql(db, sign_in(r) + f"SELECT {request(ITEMS[3], 31 + RENTERS.index(r) % 3)}->>'id';")[0].strip(), RENTERS))
        check(len(set(made)) == len(RENTERS), f"{len(made)} people ask for the same days")
        results = list(pool.map(lambda b: psql(db, sign_in(OWNER) + f"""SELECT public.renter_decide_booking('{b}',TRUE,TRUE,
 (SELECT terms_document_id FROM public.booking_terms WHERE booking_id='{b}' AND audience='renter'),NULL,'race')->>'status';""", False), made))
        accepted = sum("renter_accepted" in out for out, _ in results)
        other = sorted({line for _, err in results for line in err.splitlines() if line.startswith("ERROR")
                        and not re.search("DATES_TAKEN|INVALID_STATE", line)})
        now = psql(db, f"SELECT count(*) FROM public.bookings WHERE item_id='{ITEMS[3]}' AND status='renter_accepted';")[0].strip()
        check(accepted == 1 and now == "1" and not other, f"exactly one of them gets the item {other or ''}".rstrip())
    # Leave the settings as the next check expects them.
    psql(db, "UPDATE public.app_settings SET value='0.1' WHERE key='commission_rate';")


if __name__ == "__main__":
    run(sys.argv[1])

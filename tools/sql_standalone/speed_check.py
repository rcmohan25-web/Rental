"""Time the reads that grow with the amount of data, as a signed-in person, on a throw-away database.

  python -B tools/sql_standalone/run_standalone.py --keep          (prints the database name)
  python -B tools/sql_standalone/speed_check.py <database> --seed  (fills it first, about two minutes)
  python -B tools/sql_standalone/speed_check.py <database>

--scale 10 with --seed gives one million accounts. Each number is the middle one of seven runs inside the database,
without the network. It shows which reads grow with the data; it is not a load test of Supabase.
"""
import argparse
import re
import statistics
import subprocess
from pathlib import Path

HERE = Path(__file__).resolve().parent
USER = "5eed0000-0000-4000-8000-000000000001"
ADMIN = "5eed0000-0000-4000-8000-00000000000a"

EXPLORE = "SELECT * FROM public.public_items WHERE TRUE"
AS_USER = [
    ("Explore, newest first", f"{EXPLORE} ORDER BY created_at DESC, id DESC LIMIT 13"),
    ("Explore, lowest price", f"{EXPLORE} ORDER BY daily_rate, id LIMIT 13"),
    ("Explore, highest price", f"{EXPLORE} ORDER BY daily_rate DESC, id DESC LIMIT 13"),
    ("Explore, category and area", f"{EXPLORE} AND category = 'Tools' AND pickup_area ILIKE '%Lalitpur%' "
                                   "ORDER BY created_at DESC, id DESC LIMIT 13"),
    ("Search, common word", f"{EXPLORE} AND title ILIKE '%tent%' ORDER BY created_at DESC, id DESC LIMIT 13"),
    ("Search, one listing", f"{EXPLORE} AND title ILIKE '%tent 4801%' ORDER BY created_at DESC, id DESC LIMIT 13"),
    ("Search, no result", f"{EXPLORE} AND title ILIKE '%zzzz%' ORDER BY created_at DESC, id DESC LIMIT 13"),
    ("Own bookings", f"SELECT * FROM public.bookings WHERE borrower_id = '{USER}' ORDER BY created_at DESC LIMIT 50"),
    ("Own bookings, no filter sent", "SELECT * FROM public.bookings ORDER BY created_at DESC LIMIT 50"),
    ("Own payouts, no filter sent", "SELECT * FROM public.ledger_entries ORDER BY created_at DESC LIMIT 50"),
    ("Own payments, no filter sent", "SELECT * FROM public.booking_payments ORDER BY submitted_at DESC LIMIT 50"),
    ("Requests for an Owner", "SELECT public.list_renter_inbox()"),
    ("Earnings of an Owner", "SELECT public.list_my_earnings()"),
    ("Notifications", "SELECT public.list_my_notifications(50)"),
]
AS_ADMIN = [
    ("Admin: overview", "SELECT public.admin_overview()"),
    ("Admin: orders to approve", "SELECT public.admin_list_bookings(ARRAY['renter_accepted'])"),
    ("Admin: closed orders", "SELECT public.admin_list_bookings(ARRAY['completed','declined','expired','cancelled'])"),
    ("Admin: cases to settle", "SELECT public.admin_list_cases('settle')"),
    ("Admin: disputes", "SELECT public.admin_list_cases('disputes')"),
    ("Admin: closed cases", "SELECT public.admin_list_cases('closed')"),
    ("Admin: payouts due", "SELECT public.admin_list_ledger('due')"),
    ("Admin: payouts paid", "SELECT public.admin_list_ledger('paid')"),
    ("Admin: users", "SELECT public.admin_list_users()"),
    ("Admin: find a user", "SELECT public.admin_list_users('Load 4801')"),
    ("Admin: reviews", "SELECT public.admin_list_reviews()"),
    ("Admin: reports", "SELECT public.admin_list_reports()"),
    ("Admin: IDs to check", "SELECT * FROM public.kyc_submissions WHERE status = 'pending' ORDER BY submitted_at LIMIT 50"),
    ("Admin: analytics, 30 days", "SELECT public.admin_analytics(30)"),
    ("Admin: release checks", "SELECT public.admin_release_status()"),
]


def timed(database, person, query, runs=7):
    sql = ("SET ROLE authenticated;"
           f"SELECT set_config('request.jwt.claims','{{\"sub\":\"{person}\",\"role\":\"authenticated\"}}',FALSE),"
           f"set_config('request.jwt.claim.sub','{person}',FALSE);"
           + f"EXPLAIN (ANALYZE, TIMING OFF) {query};" * runs)
    run = subprocess.run(["psql", "-X", "-q", "-A", "-t", "-v", "ON_ERROR_STOP=1", "-d", database],
                         input=sql, text=True, capture_output=True)
    if run.returncode:
        raise SystemExit(run.stderr)
    return statistics.median(float(t) for t in re.findall(r"Execution Time: ([\d.]+) ms", run.stdout))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("database")
    parser.add_argument("--seed", action="store_true", help="fill the database first (throw-away databases only)")
    parser.add_argument("--scale", type=int, default=1, help="1 is 100,000 accounts")
    args = parser.parse_args()
    if args.seed:
        if not args.database.startswith("rental_standalone_"):
            raise SystemExit("--seed fills only a database made by run_standalone.py --keep")
        subprocess.run(["psql", "-X", "-q", "-o", "/dev/null", "-d", args.database, "-v", f"scale={args.scale}",
                        "-f", str(HERE / "speed_seed.sql")], check=True)
    print("| Read | Time |\n| --- | --- |")
    for person, reads in ((USER, AS_USER), (ADMIN, AS_ADMIN)):
        for name, query in reads:
            print(f"| {name} | {timed(args.database, person, query):.1f} ms |", flush=True)


if __name__ == "__main__":
    main()

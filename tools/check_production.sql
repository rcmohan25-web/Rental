-- Is this project clean enough for real customers? Paste into the SQL editor of rental-prod, or:
--   psql -X -f tools/check_production.sql "$DB_URL"
-- Only reads. Every line must say ok. It looks for test and demo data; settings, access rules and jobs are checked by the
-- admin panel's Release checks.
WITH test_accounts AS (
    SELECT u.id FROM auth.users u LEFT JOIN public.profiles p ON p.id = u.id
    WHERE u.email ILIKE '%@sapati.test' OR u.email ILIKE '%.invalid' OR u.email ILIKE '%@example.%' OR p.display_name LIKE 'Load %'
), found(what, n) AS (
    VALUES
        ('Demo or test accounts', (SELECT count(*) FROM test_accounts)),
        ('Listings of such accounts', (SELECT count(*) FROM public.items WHERE lender_id IN (SELECT id FROM test_accounts))),
        ('Demo payments', (SELECT count(*) FROM public.booking_payments WHERE reference LIKE 'ESW-DEMO-%')),
        ('Photos in the database without a file', (SELECT count(*) FROM storage.objects WHERE metadata IS NULL))
)
SELECT what, n AS found, CASE WHEN n = 0 THEN 'ok' ELSE 'REMOVE' END AS result FROM found;

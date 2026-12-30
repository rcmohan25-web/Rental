-- What `supabase db dump` leaves out although the product needs it. It skips the schemas that Supabase owns, so these would
-- be missing after a restore: our triggers on auth and storage tables (without them a new account has no profile), the
-- access rules of the photos, the scheduled jobs and the list of applied migrations.
--
--   psql -X -q -At -v ON_ERROR_STOP=1 -f tools/backup/extras.sql -o backup/extras.sql "$DB_URL"
--
-- Only reads. The result is SQL that is run after schema.sql and data.sql (docs/operations/backup-and-restore.md).
-- Without a search path every name is written with its schema.
SET search_path = '';

SELECT pg_get_triggerdef(t.oid) || ';'
FROM pg_catalog.pg_trigger t
JOIN pg_catalog.pg_class c ON c.oid = t.tgrelid
JOIN pg_catalog.pg_proc p ON p.oid = t.tgfoid
WHERE NOT t.tgisinternal AND c.relnamespace::regnamespace::text IN ('auth', 'storage')
  AND p.pronamespace::regnamespace::text IN ('public', 'rental_private')
ORDER BY t.tgname;

SELECT format('CREATE POLICY %I ON %I.%I AS %s FOR %s TO %s%s%s;', policyname, schemaname, tablename, permissive, cmd,
    (SELECT string_agg(CASE r WHEN 'public' THEN 'PUBLIC' ELSE quote_ident(r) END, ', ') FROM unnest(roles) r),
    ' USING (' || qual || ')', ' WITH CHECK (' || with_check || ')')
FROM pg_catalog.pg_policies WHERE schemaname IN ('auth', 'storage') ORDER BY policyname;

SELECT format('SELECT cron.schedule(%L, %L, %L);', jobname, schedule, command)
FROM cron.job WHERE jobname LIKE 'rental-%' AND active ORDER BY jobname;

SELECT 'CREATE SCHEMA IF NOT EXISTS supabase_migrations;
CREATE TABLE IF NOT EXISTS supabase_migrations.schema_migrations (version TEXT NOT NULL PRIMARY KEY, statements TEXT[], name TEXT);';
SELECT format('INSERT INTO supabase_migrations.schema_migrations(version, name) VALUES (%L, %L) ON CONFLICT DO NOTHING;', version, name)
FROM supabase_migrations.schema_migrations ORDER BY version;

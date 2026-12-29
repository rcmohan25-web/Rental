-- The shared release checks, the daily operations status with its alerts (failed jobs, eSewa
-- refunds, waiting payments) and the private-bucket backup manifest. Test-only values, never configuration.
-- assertions: 16
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET search_path = public, extensions;
SELECT no_plan();

INSERT INTO auth.users(id,email,raw_user_meta_data) VALUES
 ('c1600000-0000-0000-0000-000000000001','b16-user@test.invalid','{"display_name":"User"}'),
 ('c1600000-0000-0000-0000-000000000002','b16-admin@test.invalid','{"display_name":"Admin"}');
UPDATE public.profiles SET role='admin' WHERE id='c1600000-0000-0000-0000-000000000002';
CREATE FUNCTION pg_temp.as_user(p TEXT) RETURNS VOID LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::TEXT, TRUE);
$$;

-- ---------------------------------------------------------------- release checks unchanged for the admin
SELECT pg_temp.as_user('c1600000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT is((SELECT string_agg(c->>'key',',' ORDER BY c->>'key' COLLATE "C") FROM jsonb_array_elements(public.admin_release_status()->'checks') c),
 'admin_two_step,admins,anon_surface,app_version,buckets,code_secret,company_details,definer_path,jobs,marketplace_mode,peer_terms,privacy_policy,prohibited_items,rls,settings,terms_active,terms_reviewed',
 'the admin Release checks keep the same seventeen checks');
SELECT is((SELECT c->>'level' FROM jsonb_array_elements(public.admin_release_status()->'checks') c WHERE c->>'key'='anon_surface'),
 'ok','signed-out access is still minimal');
SELECT throws_ok($$SELECT public.service_ops_status()$$,'42501',NULL,'an admin session cannot call the service status');
RESET ROLE;
SELECT pg_temp.as_user('c1600000-0000-0000-0000-000000000001');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.admin_release_status()$$,'P0001','NOT_ADMIN','users cannot read the checks');
RESET ROLE;
SET LOCAL ROLE anon;
SELECT throws_ok($$SELECT public.service_ops_status()$$,'42501',NULL,'signed out cannot read the status');
RESET ROLE;
SELECT ok(has_function_privilege('service_role','public.service_ops_status()','EXECUTE'),'the service role can');
SELECT ok(NOT has_function_privilege('authenticated','rental_private.release_checks()','EXECUTE'),
 'the shared checks are private');

-- ---------------------------------------------------------------- the daily status and its alerts
SELECT set_config('request.jwt.claims','{"role":"service_role"}',TRUE);
SET LOCAL ROLE service_role;
CREATE TEMP TABLE s1 AS SELECT public.service_ops_status() AS j;
RESET ROLE;
GRANT SELECT ON s1 TO PUBLIC;
SELECT ok((SELECT j->>'level' IN ('ok','warn','fail') FROM s1),'the status has a level');
SELECT is((SELECT jsonb_array_length(j->'checks') FROM s1),17,'with every release check');
SELECT is((SELECT count(*)::INTEGER FROM s1, jsonb_array_elements(j->'alerts') a WHERE a->>'key'='job_failures'),0,
 'no job failure yet');
INSERT INTO rental_private.job_runs(job,started_at,finished_at,error) VALUES ('send_reminders',NOW(),NOW(),'boom');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',TRUE);
SET LOCAL ROLE service_role;
CREATE TEMP TABLE s2 AS SELECT public.service_ops_status() AS j;
RESET ROLE;
GRANT SELECT ON s2 TO PUBLIC;
SELECT is((SELECT a->>'level' FROM s2, jsonb_array_elements(j->'alerts') a WHERE a->>'key'='job_failures'),'fail',
 'a failed job raises a fail alert');
SELECT is((SELECT j->>'level' FROM s2),'fail','and the whole status fails (the workflow alerts)');
SELECT ok((SELECT NOT (j::TEXT ~ '@test\.invalid') FROM s2),'no personal data in the status');

-- ---------------------------------------------------------------- bucket manifest
INSERT INTO storage.objects(bucket_id,name) VALUES ('kyc','c1600000-0000-0000-0000-000000000001/id.jpg'),
 ('kyc','c1600000-0000-0000-0000-000000000001/face.jpg');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',TRUE);
SET LOCAL ROLE service_role;
SELECT ok(jsonb_array_length(public.service_bucket_objects('kyc')) >= 2,'the private bucket files are listed');
SELECT is(jsonb_array_length(public.service_bucket_objects('kyc','c1600000-0000-0000-0000-000000000001/face.jpg')) >= 1,TRUE,
 'listing continues after a name (pages)');
SELECT throws_ok($$SELECT public.service_bucket_objects('item-photos')$$,'P0001','INVALID_VALUE',
 'only the private buckets are backed up this way');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;

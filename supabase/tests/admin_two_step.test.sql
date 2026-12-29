-- Two-step sign-in for admins: the second step decides whether is_admin() is true, so it covers every admin function,
-- every admin read policy and the ID photos.
-- assertions: 26
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET search_path = public, extensions;
SELECT no_plan();

INSERT INTO auth.users(id,email,raw_user_meta_data) VALUES
 ('a2500000-0000-0000-0000-000000000001','two-asha@test.invalid','{"display_name":"Asha Admin"}'),
 ('a2500000-0000-0000-0000-000000000002','two-bina@test.invalid','{"display_name":"Bina Admin"}'),
 ('a2500000-0000-0000-0000-000000000003','two-user@test.invalid','{"display_name":"Umesh User"}');
UPDATE public.profiles SET role='admin' WHERE id IN
 ('a2500000-0000-0000-0000-000000000001','a2500000-0000-0000-0000-000000000002');
DELETE FROM public.app_settings WHERE key='admin_two_step_required';
INSERT INTO storage.objects(bucket_id,name) VALUES ('kyc','a2500000-0000-0000-0000-000000000003/id.jpg');

-- p_aal NULL = a token without the claim, which counts as password only.
CREATE FUNCTION pg_temp.as_user(p_n INTEGER, p_aal TEXT) RETURNS VOID LANGUAGE sql AS $$
    SELECT set_config('request.jwt.claims', jsonb_strip_nulls(jsonb_build_object(
        'sub', 'a2500000-0000-0000-0000-00000000000' || p_n, 'role', 'authenticated', 'aal', p_aal))::TEXT, TRUE); $$;
GRANT EXECUTE ON FUNCTION pg_temp.as_user(INTEGER, TEXT) TO authenticated;
CREATE FUNCTION pg_temp.check_level() RETURNS TEXT LANGUAGE sql AS $$
    SELECT c->>'level' FROM jsonb_array_elements(rental_private.release_checks()->'checks') c
        WHERE c->>'key' = 'admin_two_step'; $$;

SELECT ok(NOT has_function_privilege('authenticated','rental_private.second_step_done()','EXECUTE'),'clients cannot call the helper');
SELECT ok(NOT has_function_privilege('anon','public.is_admin()','EXECUTE'),'is_admin stays closed to signed-out callers');

-- ---------------------------------------------------------------- before anyone set it up
SELECT pg_temp.as_user(1, 'aal1');
SELECT ok(public.is_admin(),'an admin without a second step still works while it is not required');
SELECT is(pg_temp.check_level(),'warn','Release checks warns while admins have only a password');

INSERT INTO auth.mfa_factors(id,user_id,friendly_name,factor_type,status,created_at,updated_at)
 VALUES ('f2500000-0000-0000-0000-000000000001','a2500000-0000-0000-0000-000000000001','Phone','totp','unverified',NOW(),NOW());
SELECT ok(public.is_admin(),'a set-up that was started but not finished does not lock the admin out');

-- ---------------------------------------------------------------- one admin has it
UPDATE auth.mfa_factors SET status='verified' WHERE id='f2500000-0000-0000-0000-000000000001';
SELECT ok(NOT public.is_admin(),'with the second step set up, the password alone is not enough');
SELECT throws_ok($$SELECT public.admin_release_status()$$,'P0001','NOT_ADMIN','admin functions refuse the password alone');
SELECT throws_ok($$SELECT public.admin_update_setting('deposit_rate','0.3')$$,'P0001','NOT_ADMIN','settings refuse it');
SELECT pg_temp.as_user(1, NULL);
SELECT ok(NOT public.is_admin(),'a token without a level counts as the password alone');

SET LOCAL ROLE authenticated;
SELECT pg_temp.as_user(1, 'aal1');
SELECT is((SELECT count(*)::INTEGER FROM storage.objects WHERE bucket_id='kyc'),0,'the password alone opens no ID photo');
SELECT is((SELECT count(*)::INTEGER FROM public.profiles),1,'and only the own profile');
SELECT pg_temp.as_user(1, 'aal2');
SELECT ok((SELECT count(*) FROM storage.objects WHERE bucket_id='kyc') >= 1,'the second step opens the ID photos');
SELECT ok((SELECT count(*) FROM public.profiles) >= 3,'and every profile');
RESET ROLE;
SELECT lives_ok($$SELECT public.admin_release_status()$$,'admin functions work after the second step');

SELECT pg_temp.as_user(2, 'aal1');
SELECT ok(public.is_admin(),'the other admin is not affected yet');

-- ---------------------------------------------------------------- required for everyone
SELECT throws_ok($$SELECT public.admin_update_setting('admin_two_step_required','true')$$,'P0001','TWO_STEP_REQUIRED',
    'only an admin who used the second step can require it, so nobody locks themselves out');
SELECT pg_temp.as_user(1, 'aal2');
SELECT throws_ok($$SELECT public.admin_update_setting('admin_two_step_required','"yes"')$$,'P0001','INVALID_VALUE','it is on or off');
SELECT lives_ok($$SELECT public.admin_update_setting('admin_two_step_required','true')$$,'an admin with the second step requires it');
SELECT is((SELECT count(*)::INTEGER FROM public.audit_log WHERE action='update_setting' AND target_id='admin_two_step_required'),1,
    'the change is audited');
SELECT is(pg_temp.check_level(),'warn','Release checks still warns: one admin has not set it up');
SELECT ok(rental_private.release_checks()::TEXT !~ '(Asha|Bina)',
    'without naming anyone: the daily check prints these results in public logs');
SELECT pg_temp.as_user(2, 'aal1');
SELECT ok(NOT public.is_admin(),'an admin who never set it up is now refused');

-- ---------------------------------------------------------------- the second step gives no rights by itself
SELECT pg_temp.as_user(3, 'aal2');
SELECT ok(NOT public.is_admin(),'a user with a second step is not an admin');
UPDATE public.profiles SET status='suspended' WHERE id='a2500000-0000-0000-0000-000000000001';
SELECT pg_temp.as_user(1, 'aal2');
SELECT ok(NOT public.is_admin(),'a suspended admin is refused after the second step too');
UPDATE public.profiles SET status='active' WHERE id='a2500000-0000-0000-0000-000000000001';

INSERT INTO auth.mfa_factors(id,user_id,friendly_name,factor_type,status,created_at,updated_at)
 SELECT extensions.gen_random_uuid(), p.id, 'Phone', 'totp', 'verified', NOW(), NOW() FROM public.profiles p
 WHERE p.role='admin' AND p.id <> 'a2500000-0000-0000-0000-000000000001';
SELECT is(pg_temp.check_level(),'ok','Release checks is green when it is required and every admin has it');
SELECT ok(NOT (public.get_public_settings() ? 'admin_two_step_required'),'users are not told about the setting');
SELECT * FROM finish();
ROLLBACK;

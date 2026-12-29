-- Handover code secret (Vault or private table), the release settings and
-- get_app_status, "My accepted terms", the legal review of terms and the admin go-live checklist.
-- On plain PostgreSQL, Vault is simulated inside this transaction by a stand-in vault.decrypted_secrets table; on
-- Supabase the real Vault is read but never modified.
-- assertions: 69
BEGIN;
-- The phone gate is tested in phone_and_retry_safety.test.sql; older suites run without it.
DELETE FROM public.app_settings WHERE key = 'phone_required';
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET search_path = public, extensions;
SELECT no_plan();

INSERT INTO auth.users(id,email,raw_user_meta_data) VALUES
 ('a7500000-0000-0000-0000-000000000001','p5-admin@test.invalid','{"display_name":"Asha Admin"}'),
 ('a7500000-0000-0000-0000-000000000002','p5-lender@test.invalid','{"display_name":"Lena Lender"}'),
 ('a7500000-0000-0000-0000-000000000003','p5-borrower@test.invalid','{"display_name":"Bikash Renter"}'),
 ('a7500000-0000-0000-0000-000000000004','p5-other@test.invalid','{"display_name":"Other Person"}');
UPDATE public.profiles SET role='admin' WHERE id='a7500000-0000-0000-0000-000000000001';
UPDATE public.profiles SET kyc_status='verified' WHERE id IN ('a7500000-0000-0000-0000-000000000002',
 'a7500000-0000-0000-0000-000000000003','a7500000-0000-0000-0000-000000000004');
INSERT INTO public.app_settings(key,value) VALUES ('commission_rate','0.1'),('deposit_rate','0.2'),
 ('min_declared_value','2000'),('min_deposit_amount','0'),('request_expiry_hours','48'),('auto_approve_orders','false'),
 ('return_grace_hours','24'),('legal_action_period_days','14'),('late_fee_multiplier','1.5'),('id_photo_retention_days','30')
 ON CONFLICT (key) DO UPDATE SET value=EXCLUDED.value;
INSERT INTO public.terms_documents(title,version,content,status,audience,is_active,published_at)
 SELECT a || ' terms','1','Prototype terms for ' || a || ', not legal advice.','published',a,TRUE,NOW()
 FROM unnest(ARRAY['general','borrower','renter']) a
 ON CONFLICT DO NOTHING;
INSERT INTO storage.objects(bucket_id,name) VALUES ('item-photos','a7500000-0000-0000-0000-000000000002/p1.jpg');
INSERT INTO public.items(id,lender_id,title,daily_rate,declared_value,pickup_area,status,category,condition,photo_paths) VALUES
 ('b7500000-0000-0000-0000-000000000001','a7500000-0000-0000-0000-000000000002','Tent',100,2000,'Jawalakhel, Lalitpur',
  'active','camping','good',ARRAY['a7500000-0000-0000-0000-000000000002/p1.jpg']);

CREATE FUNCTION pg_temp.as_user(p UUID) RETURNS VOID LANGUAGE sql AS $$
    SELECT set_config('request.jwt.claims', jsonb_build_object('sub', p, 'role', 'authenticated')::TEXT, TRUE); $$;
CREATE FUNCTION pg_temp.as_admin() RETURNS VOID LANGUAGE sql AS $$
    SELECT pg_temp.as_user('a7500000-0000-0000-0000-000000000001'); $$;
CREATE TEMP TABLE ids(name TEXT PRIMARY KEY, id UUID);

-- ---------------------------------------------------------------- A. privileges of the new functions
SELECT ok(has_function_privilege('anon','public.get_app_status()','EXECUTE'),'anon can read the app status');
SELECT ok(has_function_privilege('authenticated','public.get_app_status()','EXECUTE'),'signed-in users can read the app status');
SELECT ok(NOT has_function_privilege('anon','public.get_my_terms_acceptances(uuid)','EXECUTE'),'anon cannot read accepted terms');
SELECT ok(NOT has_function_privilege('anon','public.admin_release_status()','EXECUTE'),'anon cannot read the go-live checks');
SELECT ok(NOT has_function_privilege('anon','public.admin_record_terms_review(uuid,text)','EXECUTE'),'anon cannot record a terms review');
SELECT ok(NOT has_function_privilege('authenticated','rental_private.handover_secret()','EXECUTE'),'clients cannot read the code secret');
SELECT ok(NOT has_function_privilege('authenticated','rental_private.anon_allowed_functions()','EXECUTE'),'the allow-list helper is private');

-- ---------------------------------------------------------------- B. handover code secret
INSERT INTO ids VALUES ('nonce_booking', 'c7500000-0000-0000-0000-0000000000aa');
CREATE TEMP TABLE codes(stage TEXT PRIMARY KEY, code TEXT, verifier TEXT);
INSERT INTO codes SELECT 'plain', rental_private.derive_handover_code(id, 'n1'),
    rental_private.handover_code_hash(id, 'n1', '123456') FROM ids WHERE name = 'nonce_booking';
-- Works in both places: on the Supabase stack (CI) the real Vault exists and the migration has already moved the
-- secret there; on plain PostgreSQL (standalone runner) a stand-in vault.decrypted_secrets is created below.
-- The real Vault is never modified; every check reads it through pg_temp.vault_secret().
CREATE TEMP TABLE vault_mode AS SELECT to_regclass('vault.decrypted_secrets') IS NOT NULL AS real;
CREATE FUNCTION pg_temp.vault_secret() RETURNS BYTEA LANGUAGE plpgsql AS $$
DECLARE v BYTEA;
BEGIN
    IF to_regclass('vault.decrypted_secrets') IS NULL THEN RETURN NULL; END IF;
    EXECUTE 'SELECT decode(decrypted_secret, ''hex'') FROM vault.decrypted_secrets WHERE name = $1 LIMIT 1'
        INTO v USING 'rental_handover_code_secret';
    RETURN v;
END;
$$;
SELECT matches((SELECT code FROM codes WHERE stage='plain'),'^[0-9]{6}$','the handover code is six digits');
SELECT is(rental_private.handover_secret(),
    coalesce(pg_temp.vault_secret(), (SELECT secret FROM rental_private.handover_code_secret)),
    'the secret comes from Vault when present, otherwise from rental_private');

-- Plain PostgreSQL only: a stand-in for Supabase Vault holding the same secret.
DO $standin$
BEGIN
    IF NOT (SELECT real FROM vault_mode) THEN
        EXECUTE 'CREATE SCHEMA vault';
        EXECUTE 'CREATE TABLE vault.decrypted_secrets(name TEXT PRIMARY KEY, decrypted_secret TEXT)';
        EXECUTE 'INSERT INTO vault.decrypted_secrets SELECT ''rental_handover_code_secret'', encode(secret, ''hex'')
            FROM rental_private.handover_code_secret';
    END IF;
END;
$standin$;
SELECT is(rental_private.derive_handover_code((SELECT id FROM ids WHERE name='nonce_booking'), 'n1'),
    (SELECT code FROM codes WHERE stage='plain'), 'the same secret in Vault derives the same code');
SELECT is(rental_private.handover_code_hash((SELECT id FROM ids WHERE name='nonce_booking'), 'n1', '123456'),
    (SELECT verifier FROM codes WHERE stage='plain'), 'the same secret in Vault gives the same verifier');
-- Vault wins over the table: a different plain copy does not change the secret.
CREATE TEMP TABLE saved_secret AS SELECT secret FROM rental_private.handover_code_secret;
DELETE FROM rental_private.handover_code_secret;
INSERT INTO rental_private.handover_code_secret(secret) VALUES (extensions.digest('other', 'sha256'));
SELECT is(rental_private.handover_secret(), pg_temp.vault_secret(), 'Vault takes precedence over the table');
-- With the plain copy removed (what the migration does on Supabase), Vault alone is enough.
DELETE FROM rental_private.handover_code_secret;
SELECT is(rental_private.handover_secret(), pg_temp.vault_secret(), 'Vault alone serves the secret');
-- No secret anywhere is an error. Only checked with the stand-in, so the real Vault is never emptied.
DO $standin$
BEGIN
    IF NOT (SELECT real FROM vault_mode) THEN EXECUTE 'DELETE FROM vault.decrypted_secrets'; END IF;
END;
$standin$;
SELECT CASE WHEN real
    THEN pass('no secret anywhere is an error (checked on plain PostgreSQL; the real Vault is left untouched)')
    ELSE throws_ok($$SELECT rental_private.handover_secret()$$,'P0001','CODE_SECRET_MISSING',
        'no secret anywhere is an error, never an empty key') END
  FROM vault_mode;
INSERT INTO rental_private.handover_code_secret(secret) SELECT secret FROM saved_secret;
DO $standin$
BEGIN
    IF NOT (SELECT real FROM vault_mode) THEN EXECUTE 'DROP SCHEMA vault CASCADE'; END IF;
END;
$standin$;
SELECT is(rental_private.derive_handover_code((SELECT id FROM ids WHERE name='nonce_booking'), 'n1'),
    (SELECT code FROM codes WHERE stage='plain'), 'back to the starting state, the original code again');

-- ---------------------------------------------------------------- C. release settings and get_app_status
SELECT is(public.get_app_status(), '{"min_app_version":null,"service_notice":null}'::JSONB, 'unset status is two nulls');
SELECT pg_temp.as_user('a7500000-0000-0000-0000-000000000004');
SELECT throws_ok($$SELECT public.admin_update_setting('min_app_version','"1.0.0"')$$,'P0001','NOT_ADMIN','a user cannot set the minimum version');
SELECT pg_temp.as_admin();
SELECT lives_ok($$SELECT public.admin_update_setting('min_app_version','"1.0.0"')$$,'admin sets the minimum version');
SELECT is(public.get_app_status()->>'min_app_version','1.0.0','the status shows it');
SELECT throws_ok($$SELECT public.admin_update_setting('min_app_version','"1.0"')$$,'P0001','INVALID_VALUE','version needs three parts');
SELECT throws_ok($$SELECT public.admin_update_setting('min_app_version','"v1.0.0"')$$,'P0001','INVALID_VALUE','version is digits only');
SELECT throws_ok($$SELECT public.admin_update_setting('min_app_version','100')$$,'P0001','INVALID_VALUE','version is text, not a number');
SELECT lives_ok($$SELECT public.admin_update_setting('service_notice','"Payments are checked 9:00 to 18:00."')$$,'admin sets a notice');
SELECT is(public.get_app_status()->>'service_notice','Payments are checked 9:00 to 18:00.','the notice is public');
SELECT throws_ok(format($f$SELECT public.admin_update_setting('service_notice', %L)$f$, to_jsonb(repeat('x', 281))),
    'P0001','INVALID_VALUE','notice at most 280 characters');
SELECT throws_ok($$SELECT public.admin_update_setting('service_notice','" padded "')$$,'P0001','INVALID_VALUE','notice is trimmed');
SELECT lives_ok($$SELECT public.admin_update_setting('service_notice','""')$$,'an empty notice clears it');
SELECT is(public.get_app_status()->'service_notice','null'::JSONB,'an empty notice reads as null');
SELECT is((SELECT count(*)::INTEGER FROM public.audit_log WHERE action='update_setting' AND target_id='service_notice'),2,
    'notice changes are audited');
SELECT throws_ok($$SELECT public.admin_update_setting('commission_rate','"0.1"')$$,'P0001','INVALID_VALUE','numbers stay numbers');
SELECT ok(NOT (public.get_public_settings() ? 'service_notice'),'get_public_settings is unchanged');

-- ---------------------------------------------------------------- D. my accepted terms
SELECT pg_temp.as_user('a7500000-0000-0000-0000-000000000003');
INSERT INTO ids SELECT 'b1', (public.create_booking_request('b7500000-0000-0000-0000-000000000001',
    CURRENT_DATE + 10, CURRENT_DATE + 12)->>'id')::UUID;
SELECT is(public.get_my_terms_acceptances(), '[]'::JSONB, 'nothing accepted before the Owner accepts');
SELECT pg_temp.as_user('a7500000-0000-0000-0000-000000000002');
SELECT lives_ok($$SELECT public.renter_decide_booking((SELECT id FROM ids WHERE name='b1'), TRUE, TRUE,
    (SELECT terms_document_id FROM public.booking_terms WHERE booking_id=(SELECT id FROM ids WHERE name='b1') AND audience='renter'),
    NULL, '1.0.0+1')$$,'the Owner accepts with the tick');
SELECT ok(jsonb_array_length(public.get_my_terms_acceptances()) >= 1,'the Owner sees the accepted terms');
SELECT is(public.get_my_terms_acceptances()->0->>'role','renter','the row is the renter acceptance');
SELECT is(public.get_my_terms_acceptances()->0->>'item_title','Tent','with the item title');
SELECT is(public.get_my_terms_acceptances()->0->>'app_version','1.0.0+1','with the app version that ticked');
SELECT ok((SELECT bool_and(e->'terms'->>'content' LIKE 'Prototype terms for %') FROM jsonb_array_elements(public.get_my_terms_acceptances()) e),
    'with the full text of the accepted version');
SELECT is(jsonb_array_length(public.get_my_terms_acceptances((SELECT id FROM ids WHERE name='b1'))),
    jsonb_array_length(public.get_my_terms_acceptances()),'filter by booking works');
SELECT pg_temp.as_user('a7500000-0000-0000-0000-000000000003');
SELECT is(public.get_my_terms_acceptances(), '[]'::JSONB, 'the Renter does not see the Owner''s acceptance');
SELECT pg_temp.as_user('a7500000-0000-0000-0000-000000000004');
SELECT throws_ok($$SELECT public.get_my_terms_acceptances((SELECT id FROM ids WHERE name='b1'))$$,'P0001','NOT_ALLOWED',
    'an outsider cannot ask about the booking');
SELECT set_config('request.jwt.claims', '', TRUE);
SELECT throws_ok($$SELECT public.get_my_terms_acceptances()$$,'P0001','NOT_AUTHENTICATED','signed out is refused');
-- A new terms version later does not change what was accepted.
SELECT pg_temp.as_admin();
SELECT lives_ok($$SELECT public.admin_publish_terms('renter','New renter terms v2, not legal advice.')$$,'admin publishes renter terms v2');
SELECT pg_temp.as_user('a7500000-0000-0000-0000-000000000002');
SELECT ok((SELECT bool_and(e->'terms'->>'content' LIKE 'Prototype terms for %') FROM jsonb_array_elements(public.get_my_terms_acceptances()) e),
    'the accepted text is still the original version');
SELECT ok((SELECT bool_or((e->'terms'->>'archived')::BOOLEAN) FROM jsonb_array_elements(public.get_my_terms_acceptances()) e
    WHERE e->'terms'->>'audience' = 'renter'),'and it is marked archived');

-- ---------------------------------------------------------------- E. legal review of terms
INSERT INTO ids SELECT 'general_terms', id FROM public.terms_documents WHERE audience='general' AND is_active;
INSERT INTO ids SELECT 'old_renter', terms_document_id FROM public.booking_terms
    WHERE booking_id=(SELECT id FROM ids WHERE name='b1') AND audience='renter';
SELECT pg_temp.as_user('a7500000-0000-0000-0000-000000000004');
SELECT throws_ok($$SELECT public.admin_record_terms_review((SELECT id FROM ids WHERE name='general_terms'),'ok')$$,
    'P0001','NOT_ADMIN','a user cannot record a review');
SELECT pg_temp.as_admin();
SELECT throws_ok($$SELECT public.admin_record_terms_review((SELECT id FROM ids WHERE name='general_terms'),'  ')$$,
    'P0001','NOTE_REQUIRED','a review needs a note');
SELECT throws_ok($$SELECT public.admin_record_terms_review((SELECT id FROM ids WHERE name='old_renter'),'late')$$,
    'P0001','INVALID_STATE','only the active version can be reviewed');
SELECT throws_ok($$SELECT public.admin_record_terms_review('c7500000-0000-0000-0000-0000000000ff','x')$$,
    'P0001','NOT_FOUND','unknown terms');
SELECT lives_ok($$SELECT public.admin_record_terms_review((SELECT id FROM ids WHERE name='general_terms'),
    'Reviewed by Sapati legal, memo 12')$$,'admin records the review');
SELECT ok((SELECT reviewed_at IS NOT NULL AND reviewed_by='a7500000-0000-0000-0000-000000000001'
    AND content LIKE 'Prototype terms for general%' FROM public.terms_documents WHERE id=(SELECT id FROM ids WHERE name='general_terms')),
    'review recorded, text unchanged');
SELECT is((SELECT count(*)::INTEGER FROM public.audit_log WHERE action='record_terms_review'),1,'the review is audited');

-- ---------------------------------------------------------------- F. go-live checklist
SELECT pg_temp.as_user('a7500000-0000-0000-0000-000000000004');
SELECT throws_ok($$SELECT public.admin_release_status()$$,'P0001','NOT_ADMIN','only an admin sees the go-live checks');
SELECT pg_temp.as_admin();
CREATE TEMP TABLE rs AS SELECT e->>'key' AS key, e->>'level' AS level, e->>'detail' AS detail
    FROM jsonb_array_elements(public.admin_release_status()->'checks') e;
SELECT is((SELECT string_agg(key, ',' ORDER BY key COLLATE "C") FROM rs),
    'admin_two_step,admins,anon_surface,app_version,buckets,code_secret,company_details,definer_path,jobs,marketplace_mode,peer_terms,privacy_policy,prohibited_items,rls,settings,terms_active,terms_reviewed',
    'seventeen checks');
SELECT is((SELECT level FROM rs WHERE key='settings'),'ok','settings complete');
SELECT is((SELECT level FROM rs WHERE key='terms_active'),'ok','three active terms');
SELECT is((SELECT level FROM rs WHERE key='terms_reviewed'),'warn','borrower and renter v2 not reviewed yet');
SELECT is((SELECT level FROM rs WHERE key='rls'),'ok','RLS on every table');
SELECT is((SELECT level FROM rs WHERE key='definer_path'),'ok','every definer function pins search_path');
SELECT is((SELECT level FROM rs WHERE key='anon_surface'),'ok','anon surface is the allow-list');
SELECT is((SELECT level FROM rs WHERE key='buckets'),'ok','bucket visibility');
SELECT is((SELECT level FROM rs WHERE key='app_version'),'ok','minimum app version set');
SELECT is(jsonb_array_length(public.admin_release_status()->'terms'),3,'the three active terms are listed');
-- Each check really detects a problem (all undone by the final ROLLBACK).
CREATE TABLE public.p5_forgot_rls(id INTEGER);
UPDATE storage.buckets SET public = TRUE WHERE id = 'kyc';
CREATE FUNCTION public.p5_open() RETURNS INTEGER LANGUAGE sql SECURITY DEFINER AS $$ SELECT 1 $$;
GRANT EXECUTE ON FUNCTION public.p5_open() TO anon;
DELETE FROM public.app_settings WHERE key = 'id_photo_retention_days';
TRUNCATE rs;
INSERT INTO rs SELECT e->>'key', e->>'level', e->>'detail' FROM jsonb_array_elements(public.admin_release_status()->'checks') e;
SELECT is((SELECT level FROM rs WHERE key='rls'),'fail','a table without RLS is caught');
SELECT ok((SELECT detail LIKE '%p5_forgot_rls%' FROM rs WHERE key='rls'),'and named');
SELECT is((SELECT level FROM rs WHERE key='buckets'),'fail','a public ID bucket is caught');
SELECT is((SELECT level FROM rs WHERE key='definer_path'),'fail','a definer function without search_path is caught');
SELECT is((SELECT level FROM rs WHERE key='anon_surface'),'fail','a function open to anon is caught');
SELECT is((SELECT level FROM rs WHERE key='settings'),'fail','a missing setting is caught');

SELECT * FROM finish();
ROLLBACK;

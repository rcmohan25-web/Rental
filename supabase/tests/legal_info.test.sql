-- Company details, support contact and the privacy policy: who may read and change them, what is refused, and that the
-- policy never gets into a booking.
-- assertions: 34
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET search_path = public, extensions;
SELECT no_plan();

INSERT INTO auth.users(id,email,raw_user_meta_data) VALUES
 ('a2600000-0000-0000-0000-000000000001','legal-admin@test.invalid','{"display_name":"Asha Admin"}'),
 ('a2600000-0000-0000-0000-000000000002','legal-user@test.invalid','{"display_name":"Umesh User"}');
UPDATE public.profiles SET role='admin' WHERE id='a2600000-0000-0000-0000-000000000001';
DELETE FROM public.app_settings WHERE key = ANY (rental_private.company_setting_keys()) OR key='admin_two_step_required';

CREATE FUNCTION pg_temp.as_user(p_n INTEGER) RETURNS VOID LANGUAGE sql AS $$
    SELECT set_config('request.jwt.claims', jsonb_build_object(
        'sub', 'a2600000-0000-0000-0000-00000000000' || p_n, 'role', 'authenticated')::TEXT, TRUE); $$;
CREATE FUNCTION pg_temp.level(p_key TEXT) RETURNS TEXT LANGUAGE sql AS $$
    SELECT c->>'level' FROM jsonb_array_elements(rental_private.release_checks()->'checks') c WHERE c->>'key' = p_key; $$;
CREATE FUNCTION pg_temp.put(p_key TEXT, p_value JSONB) RETURNS TEXT LANGUAGE sql AS $$
    SELECT format('SELECT public.admin_update_setting(%L,%L)', p_key, p_value); $$;

-- ---------------------------------------------------------------- who may call what
SELECT ok(has_function_privilege('anon','public.get_legal_info()','EXECUTE'),'readable before sign-in');
SELECT ok(has_function_privilege('authenticated','public.get_legal_info()','EXECUTE'),'readable after sign-in');
SELECT ok(NOT has_function_privilege('authenticated','rental_private.company_setting_keys()','EXECUTE'),'the key list is private');
SELECT ok(NOT has_function_privilege('anon','public.admin_publish_terms(text,text)','EXECUTE'),'signed-out callers cannot publish');
SELECT is(pg_temp.level('anon_surface'),'ok','the signed-out surface is still the allow-list');

-- ---------------------------------------------------------------- nothing filled in
SELECT is((SELECT count(*)::INTEGER FROM jsonb_each(public.get_legal_info()->'company')),8,'eight details');
SELECT is((SELECT count(*)::INTEGER FROM jsonb_each(public.get_legal_info()->'company') WHERE value <> 'null'::JSONB),0,'none is invented');
SELECT is(public.get_legal_info()->'privacy','null'::JSONB,'no policy until one is published');
SELECT is(pg_temp.level('company_details'),'warn','Release checks warns about missing details');
SELECT is(pg_temp.level('privacy_policy'),'warn','and about the missing policy');

-- ---------------------------------------------------------------- a user changes nothing
SELECT pg_temp.as_user(2);
SELECT throws_ok(pg_temp.put('company_name','"Fake Ltd"'),'P0001','NOT_ADMIN','a user cannot change the company name');
SELECT throws_ok($$SELECT public.admin_publish_terms('privacy','We sell everything')$$,'P0001','NOT_ADMIN','nor the policy');

-- ---------------------------------------------------------------- an admin fills them in
SELECT pg_temp.as_user(1);
SELECT lives_ok(pg_temp.put('company_name','"Example Pvt. Ltd."'),'a name is saved');
SELECT throws_ok(pg_temp.put('company_name','12'),'P0001','INVALID_VALUE','a number is refused');
SELECT throws_ok(pg_temp.put('company_name','" padded "'),'P0001','INVALID_VALUE','spaces around it are refused');
SELECT throws_ok(pg_temp.put('company_name',to_jsonb(repeat('x',201))),'P0001','INVALID_VALUE','more than 200 characters are refused');
SELECT throws_ok(pg_temp.put('company_name',to_jsonb(E'two\nlines'::TEXT)),'P0001','INVALID_VALUE','two lines are refused');
SELECT throws_ok(pg_temp.put('support_email','"nobody"'),'P0001','INVALID_VALUE','the support e-mail must be an address');
SELECT throws_ok(pg_temp.put('support_phone','"call me"'),'P0001','INVALID_VALUE','the support phone must be a number');
SELECT lives_ok(pg_temp.put('support_phone','"+977 1 5550123"'),'a landline is fine');
SELECT is(public.get_legal_info()->'company'->>'company_name','Example Pvt. Ltd.','everyone sees the saved name');
SELECT lives_ok(pg_temp.put('company_name','""'),'a detail can be emptied');
SELECT is(public.get_legal_info()->'company'->'company_name','null'::JSONB,'and then reads as not filled in');
SELECT throws_ok(pg_temp.put('company_motto','"x"'),'P0001','INVALID_KEY','unknown keys stay refused');
INSERT INTO public.app_settings(key,value) SELECT k, CASE k WHEN 'support_email' THEN '"help@test.invalid"'::JSONB
    WHEN 'support_phone' THEN '"9800000000"'::JSONB ELSE '"Test"'::JSONB END
    FROM unnest(rental_private.company_setting_keys()) k ON CONFLICT (key) DO UPDATE SET value=EXCLUDED.value;
SELECT is(pg_temp.level('company_details'),'ok','complete details pass Release checks');

-- ---------------------------------------------------------------- the policy
SELECT is(public.admin_publish_terms('privacy','Policy one')->>'version','1','version 1 is published');
SELECT is(public.get_legal_info()->'privacy'->>'reviewed','false','without a review it counts as a draft');
SELECT is(pg_temp.level('privacy_policy'),'ok','Release checks sees it');
SELECT is(pg_temp.level('terms_reviewed'),'warn','and still asks for the legal review');
SELECT public.admin_record_terms_review((SELECT id FROM public.terms_documents WHERE audience='privacy' AND is_active),'Test memo');
SELECT is(public.get_legal_info()->'privacy'->>'reviewed','true','a recorded review removes the draft label');
SELECT is(public.admin_publish_terms('privacy','Policy two')->>'version','2','a new version replaces it');
SELECT is((public.get_legal_info()->'privacy') - 'published_at'::TEXT,'{"version":"2","content":"Policy two","reviewed":false}'::JSONB,
    'the new text is a draft again');
SELECT is((SELECT count(*)::INTEGER FROM public.terms_documents WHERE audience='privacy' AND status='archived'),1,'the old text is kept');
SELECT throws_ok($$INSERT INTO public.booking_terms(booking_id,audience,terms_document_id)
    SELECT gen_random_uuid(),'privacy',id FROM public.terms_documents WHERE audience='privacy' AND is_active$$,
    NULL,NULL,'the policy cannot become part of a booking');

SELECT * FROM finish();
ROLLBACK;

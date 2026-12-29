-- Prohibited items: which titles stop, that drafts are free, who may change the list, and the approval.
-- assertions: 45
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET search_path = public, extensions;
SELECT no_plan();

INSERT INTO auth.users(id,email,raw_user_meta_data) VALUES
 ('a2800000-0000-0000-0000-000000000001','proh-admin@test.invalid','{"display_name":"Asha Admin"}'),
 ('a2800000-0000-0000-0000-000000000002','proh-ram@test.invalid','{"display_name":"Ram Renter"}');
UPDATE public.profiles SET role='admin' WHERE id='a2800000-0000-0000-0000-000000000001';
UPDATE public.profiles SET kyc_status='pending' WHERE id='a2800000-0000-0000-0000-000000000002';
DELETE FROM public.app_settings WHERE key IN ('admin_two_step_required','phone_required','prohibited_items_approved');
INSERT INTO public.app_settings(key,value) VALUES('min_declared_value','2000') ON CONFLICT(key) DO UPDATE SET value='2000';
UPDATE public.items SET status='paused' WHERE status='active';
INSERT INTO storage.objects(bucket_id,name,owner_id)
 VALUES('item-photos','a2800000-0000-0000-0000-000000000002/a.jpg','a2800000-0000-0000-0000-000000000002');

CREATE FUNCTION pg_temp.as_user(p_n INTEGER) RETURNS VOID LANGUAGE sql AS $$
    SELECT set_config('request.jwt.claims', jsonb_build_object(
        'sub', 'a2800000-0000-0000-0000-00000000000' || p_n, 'role', 'authenticated')::TEXT, TRUE); $$;
CREATE FUNCTION pg_temp.list(p_title TEXT, p_status TEXT) RETURNS UUID LANGUAGE sql AS $$
    INSERT INTO public.items(lender_id,title,daily_rate,declared_value,pickup_area,status,category,condition,photo_paths)
    VALUES('a2800000-0000-0000-0000-000000000002',p_title,100,2000,'Patan, Lalitpur',p_status,'Tools','Good',
        ARRAY['a2800000-0000-0000-0000-000000000002/a.jpg']) RETURNING id; $$;
CREATE FUNCTION pg_temp.rc() RETURNS JSONB LANGUAGE sql AS $$
    SELECT c FROM jsonb_array_elements(rental_private.release_checks()->'checks') c WHERE c->>'key'='prohibited_items'; $$;
CREATE FUNCTION pg_temp.gid(p_name TEXT) RETURNS UUID LANGUAGE sql SECURITY DEFINER AS $$
    SELECT id FROM public.prohibited_items WHERE name=p_name; $$;
GRANT EXECUTE ON FUNCTION pg_temp.list(TEXT,TEXT), pg_temp.gid(TEXT) TO authenticated;

-- ---------------------------------------------------------------- closed doors
SELECT ok(NOT has_function_privilege('anon','public.get_prohibited_items()','EXECUTE'),'signed out: cannot read the list');
SELECT ok(NOT has_function_privilege('anon','public.admin_list_prohibited_items()','EXECUTE'),'nor the admin list');
SELECT ok(NOT has_function_privilege('anon','public.admin_save_prohibited_item(uuid,text,text,text[],text[],boolean)','EXECUTE'),'nor change it');
SELECT ok(NOT has_table_privilege('authenticated','public.prohibited_items','SELECT'),'nobody reads the table directly');
SELECT ok(NOT has_table_privilege('authenticated','public.prohibited_items','INSERT'),'nor adds to it');
SELECT ok(NOT has_table_privilege('authenticated','public.prohibited_items','UPDATE'),'nor changes it');

-- ---------------------------------------------------------------- matching
SELECT is(rental_private.prohibited_match('Air-Gun, barely used'),'Weapons and ammunition','case and punctuation do not matter');
SELECT is(rental_private.prohibited_match('Toyota CAR'),'Vehicles','a word at the end');
SELECT is(rental_private.prohibited_match('Card table'),NULL,'only whole words');
SELECT is(rental_private.prohibited_match('Motorcycle helmet, size L'),NULL,'an allowed phrase is fine');
SELECT is(rental_private.prohibited_match('Motorcycle with motorcycle helmet'),'Vehicles','but does not cover the rest');
SELECT is(rental_private.prohibited_match('Glue gun'),NULL,'a tool is not a weapon');
SELECT is(rental_private.prohibited_match('DJI Mini 3 Drone'),NULL,'drones: the group exists but is switched off');
SELECT is(rental_private.prohibited_match(''),NULL,'empty title');
SELECT is(rental_private.prohibited_match(NULL),NULL,'no title');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.prohibited_items p,unnest(p.words||p.allowed) w WHERE w<>rental_private.plain_words(w)),'every seeded word is in its plain form');

-- ---------------------------------------------------------------- the Renter
SELECT pg_temp.as_user(2);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT pg_temp.list('Hunting rifle','active')$$,'P0001','PROHIBITED_ITEM','cannot publish a rifle');
SELECT lives_ok($$SELECT pg_temp.list('Hunting rifle','draft')$$,'a draft is free');
SELECT throws_ok($$UPDATE public.items SET status='active' WHERE title='Hunting rifle'$$,'P0001','PROHIBITED_ITEM','but cannot be published');
SELECT lives_ok($$SELECT pg_temp.list('Camping tent','active')$$,'a tent is fine');
SELECT throws_ok($$UPDATE public.items SET title='Camping tent and pistol' WHERE title='Camping tent'$$,'P0001','PROHIBITED_ITEM','renaming a published listing is checked');
SELECT lives_ok($$SELECT pg_temp.list('Quadcopter','active')$$,'drones are allowed for now');
SELECT is((public.get_prohibited_items()->>'approved')::BOOLEAN,FALSE,'the list is a draft');
SELECT is(jsonb_array_length(public.get_prohibited_items()->'items'),8,'eight groups are switched on');
SELECT throws_ok($$SELECT public.admin_list_prohibited_items()$$,'P0001','NOT_ADMIN','a user cannot open the admin list');
SELECT throws_ok($$SELECT public.admin_save_prohibited_item(NULL,'Tents','',ARRAY['tent'],'{}',TRUE)$$,'P0001','NOT_ADMIN','nor change it');
RESET ROLE;
SELECT is(pg_temp.rc()->>'level','warn','Release checks warns about a draft list');

-- ---------------------------------------------------------------- the admin
SELECT pg_temp.as_user(1);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.admin_update_setting('prohibited_items_approved','true')$$,'the admin approves the list');
SELECT throws_ok($$SELECT public.admin_update_setting('prohibited_items_approved','"yes"')$$,'P0001','INVALID_VALUE','only true or false');
RESET ROLE;
SELECT is(pg_temp.rc()->>'level','ok','Release checks is content');
SET LOCAL ROLE authenticated;
SELECT is(jsonb_array_length(public.admin_list_prohibited_items()->'items'),9,'the admin sees switched off groups too');
SELECT throws_ok($$SELECT public.admin_save_prohibited_item(NULL,'Tents','','{}','{}',TRUE)$$,'P0001','INVALID_VALUE','a group needs a word');
SELECT throws_ok($$SELECT public.admin_save_prohibited_item(NULL,'Tents','',ARRAY['?!'],'{}',TRUE)$$,'P0001','INVALID_VALUE','punctuation is no word');
SELECT throws_ok($$SELECT public.admin_save_prohibited_item(NULL,'Tents','',ARRAY['a'],'{}',TRUE)$$,'P0001','INVALID_VALUE','one letter is too short');
SELECT throws_ok($$SELECT public.admin_save_prohibited_item(NULL,'vehicles','',ARRAY['boat'],'{}',TRUE)$$,'P0001','INVALID_VALUE','no second group with the same name');
SELECT throws_ok($$SELECT public.admin_save_prohibited_item(gen_random_uuid(),'Boats','',ARRAY['boat'],'{}',TRUE)$$,'P0001','NOT_FOUND','unknown group');
SELECT is(public.admin_save_prohibited_item(NULL,' Tents ','',ARRAY['Camping-Tent ','camping tent','TENT'],NULL,TRUE)->'words','["camping tent", "tent"]'::JSONB,'words are cleaned and unique');
SELECT is((public.admin_list_prohibited_items()->>'approved')::BOOLEAN,FALSE,'a change takes the approval back');
SELECT is(public.admin_list_prohibited_items()->'listings'->0->>'title','Camping tent','a published listing that matches now is shown');
SELECT is(jsonb_array_length(public.admin_list_prohibited_items()->'listings'),1,'drafts are not');
RESET ROLE;
SELECT is((SELECT status FROM public.items WHERE title='Camping tent'),'active','and it stays public');
SELECT lives_ok($$UPDATE public.items SET daily_rate=200 WHERE title='Camping tent'$$,'its price can still change');
SELECT ok(pg_temp.rc()->>'detail' LIKE '%1 published listing(s)%' AND pg_temp.rc()->>'detail' NOT LIKE '%Camping%','Release checks counts it without naming it');
SET LOCAL ROLE authenticated;
SELECT is((public.admin_save_prohibited_item(pg_temp.gid('Tents'),'Tents','',ARRAY['tent'],'{}',FALSE)->>'active')::BOOLEAN,FALSE,'switching a group off');
RESET ROLE;
SELECT is((SELECT count(*)::INTEGER FROM public.audit_log WHERE action='save_prohibited_item' AND actor_id='a2800000-0000-0000-0000-000000000001'),2,'both changes are in the audit log');
SELECT * FROM finish();
ROLLBACK;

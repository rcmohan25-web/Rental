-- Build 1.1 (Phase 6): signed-out surface, required phone number and its gate, retry key on
-- submit_payment_proof, general-terms acceptance rows. Test-only values, never configuration.
-- assertions: 54
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET search_path = public, extensions;
SELECT no_plan();
-- Written before Build 1.4: its bookings have no delivery address (Build 1.4 suite checks ADDRESS_REQUIRED).
UPDATE public.app_settings SET value='false' WHERE key='delivery_address_required';

-- ---------------------------------------------------------------- setup
INSERT INTO public.app_settings(key,value) VALUES ('commission_rate','0.1'),('deposit_rate','0.2'),
 ('min_declared_value','2000'),('min_deposit_amount','0'),('request_expiry_hours','48'),('auto_approve_orders','true'),
 ('phone_required','true')
 ON CONFLICT (key) DO UPDATE SET value=EXCLUDED.value;
INSERT INTO public.terms_documents(title,version,content,status,audience,is_active,published_at)
 SELECT a || ' terms','b11','Prototype terms, not legal advice.','published',a,TRUE,NOW()
 FROM unnest(ARRAY['general','borrower','renter']) a
 WHERE NOT EXISTS (SELECT 1 FROM public.terms_documents t WHERE t.audience = a AND t.is_active);
CREATE TEMP TABLE ids(name TEXT PRIMARY KEY, id UUID);
GRANT SELECT ON ids TO authenticated;

-- ---------------------------------------------------------------- phone format
SELECT is(rental_private.normalize_phone('+977 984-1234567'),'9841234567','+977 prefix, spaces and dashes normalised');
SELECT is(rental_private.normalize_phone('00977 9612345678'),'9612345678','00977 prefix normalised');
SELECT is(rental_private.normalize_phone('9712345678'),'9712345678','plain ten digits kept');
SELECT is(rental_private.normalize_phone('9512345678'),NULL,'95 is not a Nepali mobile prefix');
SELECT is(rental_private.normalize_phone('98123'),NULL,'too short refused');
SELECT is(rental_private.normalize_phone('abc'),NULL,'letters refused');

-- ---------------------------------------------------------------- sign-up keeps the phone
INSERT INTO auth.users(id,email,raw_user_meta_data) VALUES
 ('c1100000-0000-0000-0000-000000000001','b11-lender@test.invalid','{"display_name":"Lena","phone":"+977 9841111111"}'),
 ('c1100000-0000-0000-0000-000000000002','b11-borrower@test.invalid','{"display_name":"Bikash","phone":"9841111111"}'),
 ('c1100000-0000-0000-0000-000000000003','b11-nophone@test.invalid','{"display_name":"Nima"}'),
 ('c1100000-0000-0000-0000-000000000004','b11-badphone@test.invalid','{"display_name":"Bad","phone":"12345"}'),
 ('c1100000-0000-0000-0000-000000000005','b11-admin@test.invalid','{"display_name":"Admin"}');
UPDATE public.profiles SET role='admin' WHERE id='c1100000-0000-0000-0000-000000000005';
UPDATE public.profiles SET kyc_status='verified' WHERE id IN ('c1100000-0000-0000-0000-000000000001',
 'c1100000-0000-0000-0000-000000000002','c1100000-0000-0000-0000-000000000003');
SELECT is((SELECT phone FROM public.profile_private WHERE user_id='c1100000-0000-0000-0000-000000000001'),'9841111111',
 'sign-up stores the normalised phone from the form');
SELECT is((SELECT count(*)::INTEGER FROM public.profiles WHERE id='c1100000-0000-0000-0000-000000000002'),1,
 'a taken number does not block the sign-up');
SELECT is((SELECT phone FROM public.profile_private WHERE user_id='c1100000-0000-0000-0000-000000000002'),NULL,
 'a taken number is not stored for the second account');
SELECT is((SELECT count(*)::INTEGER FROM public.profile_private WHERE user_id='c1100000-0000-0000-0000-000000000004'),0,
 'an invalid number from the form is not stored');

-- ---------------------------------------------------------------- set_my_phone
SELECT set_config('request.jwt.claims','{"sub":"c1100000-0000-0000-0000-000000000002","role":"authenticated"}',TRUE);
SET LOCAL ROLE authenticated;
SELECT is(public.get_my_phone_status(),'{"has_phone": false, "required": true}'::JSONB,'status: no phone yet, required');
SELECT throws_ok($$SELECT public.set_my_phone('9841111111')$$,'P0001','PHONE_TAKEN','another account''s number refused');
SELECT throws_ok($$SELECT public.set_my_phone('+977 984')$$,'P0001','INVALID_PHONE','short number refused');
SELECT throws_ok($$INSERT INTO public.profile_private(user_id,phone) VALUES ('c1100000-0000-0000-0000-000000000002','hello')$$,
 'P0001','INVALID_PHONE','a direct write with a bad number is refused');
SELECT is(public.set_my_phone('+977-980-2222222')->>'phone','9802222222','own number saved in the ten-digit form');
SELECT is(public.get_my_phone_status()->>'has_phone','true','status: has phone');
SELECT is(public.set_my_phone('9802222223')->>'phone','9802222223','own number can be changed');
SELECT throws_ok($$SELECT public.set_my_phone(NULL)$$,'P0001','INVALID_PHONE','empty number refused');
RESET ROLE;
SELECT set_config('request.jwt.claims','',TRUE);
SET LOCAL ROLE anon;
SELECT throws_ok($$SELECT public.set_my_phone('9803333333')$$,'42501',NULL,'signed out cannot call set_my_phone');
RESET ROLE;

-- ---------------------------------------------------------------- publishing gate
INSERT INTO storage.objects(bucket_id,name) VALUES ('item-photos','c1100000-0000-0000-0000-000000000003/x.jpg'),
 ('item-photos','c1100000-0000-0000-0000-000000000001/a.jpg');
SELECT throws_ok($$INSERT INTO public.items(id,lender_id,title,daily_rate,declared_value,pickup_area,status,category,condition,photo_paths)
 VALUES ('d1100000-0000-0000-0000-000000000009','c1100000-0000-0000-0000-000000000003','Tent',100,2000,'Patan, Lalitpur','active','camera','good',
 ARRAY['c1100000-0000-0000-0000-000000000003/x.jpg'])$$,'P0001','PHONE_REQUIRED','publishing without a phone refused');
SELECT lives_ok($$INSERT INTO public.items(id,lender_id,title,daily_rate,declared_value,pickup_area,status,category,condition,photo_paths)
 VALUES ('d1100000-0000-0000-0000-000000000009','c1100000-0000-0000-0000-000000000003','Tent',100,2000,'Patan, Lalitpur','draft','camera','good',
 ARRAY['c1100000-0000-0000-0000-000000000003/x.jpg'])$$,'a draft needs no phone');
SELECT throws_ok($$UPDATE public.items SET status='active' WHERE id='d1100000-0000-0000-0000-000000000009'$$,
 'P0001','PHONE_REQUIRED','activating a draft without a phone refused');
SELECT lives_ok($$INSERT INTO public.items(id,lender_id,title,daily_rate,declared_value,pickup_area,status,category,condition,photo_paths)
 VALUES ('d1100000-0000-0000-0000-000000000001','c1100000-0000-0000-0000-000000000001','Camera',100,2000,'Jawalakhel, Lalitpur','active','camera','good',
 ARRAY['c1100000-0000-0000-0000-000000000001/a.jpg'])$$,'publishing with a phone works');

-- ---------------------------------------------------------------- request and accept gate
SELECT set_config('request.jwt.claims','{"sub":"c1100000-0000-0000-0000-000000000003","role":"authenticated"}',TRUE);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.create_booking_request('d1100000-0000-0000-0000-000000000001',CURRENT_DATE+5,CURRENT_DATE+6)$$,
 'P0001','PHONE_REQUIRED','a request without a phone refused');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"c1100000-0000-0000-0000-000000000002","role":"authenticated"}',TRUE);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.create_booking_request('d1100000-0000-0000-0000-000000000001',CURRENT_DATE+5,CURRENT_DATE+7)$$,
 'a request with a phone works');
SELECT lives_ok($$SELECT public.create_booking_request('d1100000-0000-0000-0000-000000000001',CURRENT_DATE+30,CURRENT_DATE+31)$$,
 'a second request for later dates');
RESET ROLE;
INSERT INTO ids SELECT 'b1',id FROM public.bookings WHERE borrower_id='c1100000-0000-0000-0000-000000000002' AND start_date=CURRENT_DATE+5;
INSERT INTO ids SELECT 'b2',id FROM public.bookings WHERE borrower_id='c1100000-0000-0000-0000-000000000002' AND start_date=CURRENT_DATE+30;
UPDATE public.profile_private SET phone=NULL WHERE user_id='c1100000-0000-0000-0000-000000000001';
SELECT set_config('request.jwt.claims','{"sub":"c1100000-0000-0000-0000-000000000001","role":"authenticated"}',TRUE);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.renter_decide_booking((SELECT id FROM ids WHERE name='b1'),TRUE,TRUE,(SELECT terms_document_id
 FROM public.booking_terms WHERE booking_id=(SELECT id FROM ids WHERE name='b1') AND audience='renter'),NULL,'test')$$,
 'P0001','PHONE_REQUIRED','accepting without a phone refused');
SELECT lives_ok($$SELECT public.set_my_phone('9841111111')$$,'the Renter adds the number again');
SELECT lives_ok($$SELECT public.renter_decide_booking((SELECT id FROM ids WHERE name='b1'),TRUE,TRUE,(SELECT terms_document_id
 FROM public.booking_terms WHERE booking_id=(SELECT id FROM ids WHERE name='b1') AND audience='renter'),NULL,'test')$$,
 'accepting with a phone works');
RESET ROLE;
SELECT is((SELECT status FROM public.bookings WHERE id=(SELECT id FROM ids WHERE name='b1')),'awaiting_payment',
 'auto-approval moves the order to awaiting payment');

-- ---------------------------------------------------------------- retry key on submit_payment_proof
INSERT INTO storage.objects(bucket_id,name) VALUES
 ('payment-proof','c1100000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='b1')::TEXT || '/p.jpg');
SELECT set_config('request.jwt.claims','{"sub":"c1100000-0000-0000-0000-000000000002","role":"authenticated"}',TRUE);
SET LOCAL ROLE authenticated;
CREATE TEMP TABLE pay AS SELECT public.submit_payment_proof((SELECT id FROM ids WHERE name='b1'),TRUE,
 (SELECT terms_document_id FROM public.booking_terms WHERE booking_id=(SELECT id FROM ids WHERE name='b1') AND audience='borrower'),
 'c1100000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='b1')::TEXT || '/p.jpg','REF-B11','esewa','test',
 'aaaaaaaa-1111-4111-8111-111111111111') AS r;
SELECT is((SELECT r->>'status' FROM pay),'payment_submitted','first submit with a retry key works');
SELECT is((SELECT public.submit_payment_proof((SELECT id FROM ids WHERE name='b1'),TRUE,
 (SELECT terms_document_id FROM public.booking_terms WHERE booking_id=(SELECT id FROM ids WHERE name='b1') AND audience='borrower'),
 'c1100000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='b1')::TEXT || '/p.jpg','REF-B11','esewa','test',
 'aaaaaaaa-1111-4111-8111-111111111111')->>'payment_id'),(SELECT r->>'payment_id' FROM pay),
 'the same key returns the same payment');
SELECT is((SELECT count(*)::INTEGER FROM public.booking_payments WHERE booking_id=(SELECT id FROM ids WHERE name='b1')),1,
 'a double tap creates one payment');
SELECT throws_ok($$SELECT public.submit_payment_proof((SELECT id FROM ids WHERE name='b1'),TRUE,
 (SELECT terms_document_id FROM public.booking_terms WHERE booking_id=(SELECT id FROM ids WHERE name='b1') AND audience='borrower'),
 'c1100000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='b1')::TEXT || '/p.jpg','REF-B11','esewa','test')$$,
 'P0001','INVALID_STATE','without a key a second submit is still refused');
SELECT throws_ok($$SELECT public.submit_payment_proof((SELECT id FROM ids WHERE name='b2'),TRUE,NULL,'x','REF','esewa','test',
 'aaaaaaaa-1111-4111-8111-111111111111')$$,'P0001','INVALID_VALUE','a key used for another booking is refused');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"c1100000-0000-0000-0000-000000000003","role":"authenticated"}',TRUE);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.submit_payment_proof((SELECT id FROM ids WHERE name='b1'),TRUE,NULL,'x','REF','esewa','test',
 'aaaaaaaa-1111-4111-8111-111111111111')$$,'P0001','NOT_ALLOWED','another user cannot replay the key');
RESET ROLE;

-- ---------------------------------------------------------------- general-terms acceptance
SELECT is((SELECT count(*)::INTEGER FROM public.general_terms_acceptances WHERE booking_id=(SELECT id FROM ids WHERE name='b1')),2,
 'Renter and Borrower ticks each wrote a general-terms row');
SELECT is((SELECT array_agg(DISTINCT g.terms_document_id) FROM public.general_terms_acceptances g
 WHERE g.booking_id=(SELECT id FROM ids WHERE name='b1')),
 (SELECT array_agg(terms_document_id) FROM public.booking_terms WHERE booking_id=(SELECT id FROM ids WHERE name='b1') AND audience='general'),
 'the row records the general version of the booking snapshot');
SELECT is((SELECT count(*)::INTEGER FROM public.general_terms_acceptances g JOIN public.terms_acceptances t ON t.id=g.source_acceptance_id
 WHERE g.booking_id=(SELECT id FROM ids WHERE name='b1') AND g.accepted_at=t.accepted_at AND g.app_version=t.app_version),2,
 'time and app version copied from the tick');
SELECT set_config('request.jwt.claims','{"sub":"c1100000-0000-0000-0000-000000000002","role":"authenticated"}',TRUE);
SET LOCAL ROLE authenticated;
SELECT is((SELECT count(*)::INTEGER FROM public.general_terms_acceptances),1,'a user reads only their own general-terms rows');
SELECT throws_ok($$UPDATE public.general_terms_acceptances SET app_version='x'$$,'42501',NULL,'rows cannot be changed');
SELECT throws_ok($$INSERT INTO public.general_terms_acceptances(booking_id,user_id,role,terms_document_id,accepted_version,accepted_at,
 app_version,source_acceptance_id) VALUES (gen_random_uuid(),auth.uid(),'borrower',gen_random_uuid(),'1',NOW(),'x',gen_random_uuid())$$,
 '42501',NULL,'rows cannot be written by clients');
RESET ROLE;
SELECT set_config('request.jwt.claims','',TRUE);
SET LOCAL ROLE anon;
SELECT throws_ok($$SELECT count(*) FROM public.general_terms_acceptances$$,'42501',NULL,'signed out cannot read them');
RESET ROLE;

-- ---------------------------------------------------------------- setting
SELECT throws_ok($$UPDATE public.app_settings SET value='"yes"' WHERE key='phone_required'$$,'P0001','INVALID_VALUE',
 'phone_required must be true or false');
SELECT set_config('request.jwt.claims','{"sub":"c1100000-0000-0000-0000-000000000005","role":"authenticated"}',TRUE);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.admin_update_setting('phone_required','false'::JSONB)$$,'an admin can switch the phone gate off');
RESET ROLE;
SELECT is((SELECT count(*)::INTEGER FROM public.audit_log WHERE target_id = 'phone_required' AND before_value::TEXT ILIKE '%true%'
 AND after_value::TEXT ILIKE '%false%'),1,'the change is audited');
SELECT lives_ok($$UPDATE public.items SET status='active' WHERE id='d1100000-0000-0000-0000-000000000009'$$,
 'with the setting off, publishing needs no phone');

-- ---------------------------------------------------------------- handover item photos for both parties
INSERT INTO storage.objects(bucket_id,name) VALUES
 ('handover','c1100000-0000-0000-0000-000000000001/' || (SELECT id FROM ids WHERE name='b1')::TEXT || '/item-1.jpg'),
 ('handover','c1100000-0000-0000-0000-000000000001/' || (SELECT id FROM ids WHERE name='b1')::TEXT || '/face-1.jpg'),
 ('handover','c1100000-0000-0000-0000-000000000001/' || (SELECT id FROM ids WHERE name='b1')::TEXT || '/id-1.jpg');
INSERT INTO public.handover_records(booking_id,stage,recorded_by,item_photo_paths,checklist,borrower_face_path,borrower_id_photo_path)
 SELECT id,'pickup','c1100000-0000-0000-0000-000000000001',
  ARRAY['c1100000-0000-0000-0000-000000000001/' || id::TEXT || '/item-1.jpg'],'{"a":true}'::JSONB,
  'c1100000-0000-0000-0000-000000000001/' || id::TEXT || '/face-1.jpg',
  'c1100000-0000-0000-0000-000000000001/' || id::TEXT || '/id-1.jpg' FROM ids WHERE name='b1';
SELECT set_config('request.jwt.claims','{"sub":"c1100000-0000-0000-0000-000000000002","role":"authenticated"}',TRUE);
SET LOCAL ROLE authenticated;
SELECT is((SELECT count(*)::INTEGER FROM storage.objects WHERE bucket_id='handover'),1,
 'the Borrower can read the pickup item photo only (not the face or ID photo)');
SELECT is(jsonb_array_length(public.get_handover_photos((SELECT id FROM ids WHERE name='b1'))->0->'paths'),1,
 'get_handover_photos lists the item photo paths');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"c1100000-0000-0000-0000-000000000003","role":"authenticated"}',TRUE);
SET LOCAL ROLE authenticated;
SELECT is((SELECT count(*)::INTEGER FROM storage.objects WHERE bucket_id='handover'),0,'another user reads no handover photo');
SELECT throws_ok($$SELECT public.get_handover_photos((SELECT id FROM ids WHERE name='b1'))$$,'P0001','NOT_ALLOWED',
 'another user cannot list them');
RESET ROLE;

-- ---------------------------------------------------------------- signed-out surface
SELECT is((SELECT count(*)::INTEGER FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace
 WHERE n.nspname='public' AND has_function_privilege('anon',p.oid,'EXECUTE')
   AND NOT EXISTS (SELECT 1 FROM pg_catalog.pg_depend d WHERE d.classid='pg_catalog.pg_proc'::regclass AND d.objid=p.oid AND d.deptype='e')
   AND 'public.' || p.oid::regprocedure::TEXT <> ALL (rental_private.anon_allowed_functions())),0,
 'signed out can execute only the allow-listed functions');
SELECT is((SELECT count(*)::INTEGER FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace
 WHERE n.nspname='public' AND p.prorettype::regtype::TEXT IN ('trigger','event_trigger')
   AND has_function_privilege('authenticated',p.oid,'EXECUTE')),0,'no trigger function is executable by app users');
SELECT set_config('request.jwt.claims','{"sub":"c1100000-0000-0000-0000-000000000005","role":"authenticated"}',TRUE);
SET LOCAL ROLE authenticated;
SELECT is((SELECT c->>'level' FROM jsonb_array_elements(public.admin_release_status()->'checks') c WHERE c->>'key'='anon_surface'),
 'ok','Release checks: signed-out access is minimal');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;

-- Build 0.8 (Phase 5): the security test list of the plan (section 14) in one suite, for the report and the release
-- gate. Every attack runs as the real client role (SET LOCAL ROLE anon or authenticated, with the JWT claims of a test
-- user), never as the database owner. Setup runs as the owner through the same RPCs the apps use.
-- Users: s1 admin, s2 Renter, s3 Borrower, s4 stranger, s5 no ID, s6 suspended.
-- assertions: 74
BEGIN;
-- Build 1.1: the phone gate is tested in build11_reliability.test.sql; older suites run without it.
DELETE FROM public.app_settings WHERE key = 'phone_required';
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET search_path = public, extensions;
SELECT no_plan();
-- Written before Build 1.4: its bookings have no delivery address (Build 1.4 suite checks ADDRESS_REQUIRED).
UPDATE public.app_settings SET value='false' WHERE key='delivery_address_required';

INSERT INTO auth.users(id,email,raw_user_meta_data) VALUES
 ('a7600000-0000-0000-0000-000000000001','sec-admin@test.invalid','{"display_name":"Sec Admin"}'),
 ('a7600000-0000-0000-0000-000000000002','sec-lender@test.invalid','{"display_name":"Rita Renter"}'),
 ('a7600000-0000-0000-0000-000000000003','sec-borrower@test.invalid','{"display_name":"Bina Borrower"}'),
 ('a7600000-0000-0000-0000-000000000004','sec-stranger@test.invalid','{"display_name":"Sam Stranger"}'),
 ('a7600000-0000-0000-0000-000000000005','sec-noid@test.invalid','{"display_name":"Nima NoId"}'),
 ('a7600000-0000-0000-0000-000000000006','sec-suspended@test.invalid','{"display_name":"Suman Suspended"}');
UPDATE public.profiles SET role='admin' WHERE id='a7600000-0000-0000-0000-000000000001';
UPDATE public.profiles SET kyc_status='verified' WHERE id IN ('a7600000-0000-0000-0000-000000000002',
 'a7600000-0000-0000-0000-000000000003','a7600000-0000-0000-0000-000000000004','a7600000-0000-0000-0000-000000000006');
UPDATE public.profiles SET status='suspended' WHERE id='a7600000-0000-0000-0000-000000000006';
INSERT INTO public.app_settings(key,value) VALUES ('commission_rate','0.1'),('deposit_rate','0.2'),
 ('min_declared_value','2000'),('min_deposit_amount','0'),('request_expiry_hours','48'),('auto_approve_orders','false'),
 ('return_grace_hours','24'),('legal_action_period_days','14'),('late_fee_multiplier','1.5'),('id_photo_retention_days','30')
 ON CONFLICT (key) DO UPDATE SET value=EXCLUDED.value;
INSERT INTO public.terms_documents(title,version,content,status,audience,is_active,published_at)
 SELECT a || ' terms','1','Prototype terms, not legal advice.','published',a,TRUE,NOW()
 FROM unnest(ARRAY['general','borrower','renter']) a
 ON CONFLICT DO NOTHING;
INSERT INTO public.profile_private(user_id,phone,area,payout_details) VALUES
 ('a7600000-0000-0000-0000-000000000002','9800000062','lalitpur','{"esewa":"9800000062"}'),
 ('a7600000-0000-0000-0000-000000000003','9800000063','kathmandu','{}')
 ON CONFLICT (user_id) DO UPDATE SET phone=EXCLUDED.phone, payout_details=EXCLUDED.payout_details;
INSERT INTO storage.objects(bucket_id,name) VALUES
 ('item-photos','a7600000-0000-0000-0000-000000000002/p1.jpg'),
 ('kyc','a7600000-0000-0000-0000-000000000003/id.jpg'),('kyc','a7600000-0000-0000-0000-000000000003/face.jpg');
INSERT INTO public.kyc_submissions(user_id,id_path,face_path,status) VALUES
 ('a7600000-0000-0000-0000-000000000003','a7600000-0000-0000-0000-000000000003/id.jpg',
  'a7600000-0000-0000-0000-000000000003/face.jpg','verified');
INSERT INTO public.items(id,lender_id,title,daily_rate,declared_value,pickup_area,status,category,condition,photo_paths) VALUES
 ('b7600000-0000-0000-0000-000000000001','a7600000-0000-0000-0000-000000000002','Tent',100,2000,'Jawalakhel, Lalitpur',
  'active','camping','good',ARRAY['a7600000-0000-0000-0000-000000000002/p1.jpg']);
INSERT INTO public.item_pickup_details(item_id, exact_address)
 SELECT 'b7600000-0000-0000-0000-000000000001','House 7, Jawalakhel' WHERE EXISTS (SELECT 1 FROM information_schema.columns
  WHERE table_schema='public' AND table_name='item_pickup_details' AND column_name='exact_address');

CREATE TEMP TABLE ids(name TEXT PRIMARY KEY, id UUID);
GRANT SELECT ON ids TO anon, authenticated;
CREATE FUNCTION pg_temp.as_user(p UUID) RETURNS VOID LANGUAGE sql AS $$
    SELECT set_config('request.jwt.claims', jsonb_build_object('sub', p, 'role', 'authenticated')::TEXT, TRUE); $$;
CREATE FUNCTION pg_temp.request(p_start INTEGER, p_end INTEGER) RETURNS UUID LANGUAGE plpgsql AS $$
BEGIN
    PERFORM pg_temp.as_user('a7600000-0000-0000-0000-000000000003');
    RETURN (public.create_booking_request('b7600000-0000-0000-0000-000000000001', CURRENT_DATE + p_start,
        CURRENT_DATE + p_end)->>'id')::UUID;
END; $$;
CREATE FUNCTION pg_temp.approved(p_start INTEGER, p_end INTEGER) RETURNS UUID LANGUAGE plpgsql AS $$
DECLARE v UUID;
BEGIN
    v := pg_temp.request(p_start, p_end);
    PERFORM pg_temp.as_user('a7600000-0000-0000-0000-000000000002');
    PERFORM public.renter_decide_booking(v, TRUE, TRUE, (SELECT terms_document_id FROM public.booking_terms
        WHERE booking_id = v AND audience = 'renter'), NULL, 'test');
    PERFORM pg_temp.as_user('a7600000-0000-0000-0000-000000000001');
    PERFORM public.admin_approve_order(v, TRUE);
    RETURN v;
END; $$;
CREATE FUNCTION pg_temp.paid(p_start INTEGER, p_end INTEGER) RETURNS UUID LANGUAGE plpgsql AS $$
DECLARE v UUID; v_proof TEXT;
BEGIN
    v := pg_temp.approved(p_start, p_end);
    PERFORM pg_temp.as_user('a7600000-0000-0000-0000-000000000003');
    v_proof := 'a7600000-0000-0000-0000-000000000003/' || v || '/proof.jpg';
    INSERT INTO storage.objects(bucket_id, name) VALUES ('payment-proof', v_proof);
    PERFORM public.submit_payment_proof(v, TRUE, (SELECT terms_document_id FROM public.booking_terms
        WHERE booking_id = v AND audience = 'borrower'), v_proof, 'REF-' || left(v::TEXT, 8), 'esewa', 'test');
    RETURN v;
END; $$;
CREATE FUNCTION pg_temp.verified(p_start INTEGER, p_end INTEGER) RETURNS UUID LANGUAGE plpgsql AS $$
DECLARE v UUID;
BEGIN
    v := pg_temp.paid(p_start, p_end);
    PERFORM pg_temp.as_user('a7600000-0000-0000-0000-000000000001');
    PERFORM public.admin_verify_payment(v, TRUE, (SELECT (rental_fee + deposit_amount)::INTEGER FROM public.bookings WHERE id = v));
    RETURN v;
END; $$;
-- Handover evidence uploaded by the Renter (owner inserts, like the Storage API would after the upload).
CREATE FUNCTION pg_temp.ev(p UUID, n TEXT) RETURNS TEXT LANGUAGE plpgsql AS $$
BEGIN
    INSERT INTO storage.objects(bucket_id, name) VALUES ('handover', 'a7600000-0000-0000-0000-000000000002/' || p || '/' || n)
        ON CONFLICT DO NOTHING;
    RETURN 'a7600000-0000-0000-0000-000000000002/' || p || '/' || n;
END; $$;
CREATE FUNCTION pg_temp.wrong(p UUID) RETURNS TEXT LANGUAGE plpgsql AS $$
DECLARE v_right TEXT;
BEGIN
    SELECT rental_private.derive_handover_code(p, nonce) INTO v_right FROM public.booking_handover_codes WHERE booking_id = p;
    RETURN CASE WHEN v_right = '000000' THEN '111111' ELSE '000000' END;
END; $$;

INSERT INTO ids VALUES ('pending', pg_temp.request(30, 31));
INSERT INTO ids VALUES ('approved', pg_temp.approved(2, 3));
INSERT INTO ids VALUES ('submitted', pg_temp.paid(5, 6));
INSERT INTO ids VALUES ('verified', pg_temp.verified(8, 9));
INSERT INTO ids VALUES ('verified2', pg_temp.verified(11, 12));
SELECT pg_temp.ev((SELECT id FROM ids WHERE name='verified'), 'item.jpg'),
       pg_temp.ev((SELECT id FROM ids WHERE name='verified'), 'face.jpg'),
       pg_temp.ev((SELECT id FROM ids WHERE name='verified'), 'id.jpg'),
       pg_temp.ev((SELECT id FROM ids WHERE name='verified2'), 'item.jpg'),
       pg_temp.ev((SELECT id FROM ids WHERE name='verified2'), 'face.jpg');

-- ================================================================ 1. signed out (anon)
SET LOCAL ROLE anon;
SELECT throws_ok($$SELECT count(*) FROM public.bookings$$,'42501',NULL,'anon cannot read bookings');
SELECT throws_ok($$SELECT count(*) FROM public.profile_private$$,'42501',NULL,'anon cannot read private profiles');
SELECT throws_ok($$SELECT count(*) FROM public.kyc_submissions$$,'42501',NULL,'anon cannot read ID submissions');
SELECT throws_ok($$SELECT public.create_booking_request('b7600000-0000-0000-0000-000000000001',CURRENT_DATE+40,CURRENT_DATE+41)$$,
    '42501',NULL,'anon cannot send a request');
SELECT throws_ok($$SELECT public.admin_update_setting('commission_rate','0.5')$$,'42501',NULL,'anon cannot change settings');
SELECT is((SELECT count(*)::INTEGER FROM storage.objects WHERE bucket_id IN ('kyc','handover','payment-proof')),0,
    'anon sees no private file');
SELECT ok((SELECT count(*) FROM public.public_items) >= 1,'anon can browse public listings');
SELECT lives_ok($$SELECT public.get_app_status()$$,'anon can read the app status');
RESET ROLE;

-- ================================================================ 2. privileged columns and tables
SELECT pg_temp.as_user('a7600000-0000-0000-0000-000000000004');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$UPDATE public.profiles SET role='admin' WHERE id='a7600000-0000-0000-0000-000000000004'$$,'42501',NULL,
    'a user cannot make themself admin');
SELECT throws_ok($$UPDATE public.profiles SET status='active' WHERE id='a7600000-0000-0000-0000-000000000004'$$,'42501',NULL,
    'a user cannot change their account status');
SELECT throws_ok($$UPDATE public.profiles SET kyc_status='verified' WHERE id='a7600000-0000-0000-0000-000000000004'$$,'42501',NULL,
    'a user cannot verify their own ID');
SELECT throws_ok($$UPDATE public.bookings SET status='completed' WHERE id=(SELECT id FROM ids WHERE name='approved')$$,'42501',NULL,
    'no client can write a booking status');
SELECT throws_ok($$INSERT INTO public.app_settings(key,value) VALUES ('commission_rate','0')$$,'42501',NULL,
    'no client can write settings directly');
SELECT throws_ok($$UPDATE public.ledger_entries SET status='paid'$$,'42501',NULL,'no client can mark ledger entries paid');
SELECT throws_ok($$SELECT count(*) FROM public.booking_handover_codes$$,'42501',NULL,'no client can read code hashes');
SELECT throws_ok($$INSERT INTO public.audit_log(actor_id,action,target_id) VALUES ('a7600000-0000-0000-0000-000000000004','x','y')$$,
    '42501',NULL,'no client can write the audit log');
SELECT throws_ok($$UPDATE public.terms_documents SET content='changed'$$,'42501',NULL,'no client can edit terms');
RESET ROLE;

-- ================================================================ 3. reading other people's data
SELECT pg_temp.as_user('a7600000-0000-0000-0000-000000000004');
SET LOCAL ROLE authenticated;
SELECT is((SELECT count(*)::INTEGER FROM public.bookings),0,'a stranger reads no booking');
SELECT is((SELECT count(*)::INTEGER FROM public.profile_private),0,'a stranger reads no private profile');
SELECT is((SELECT count(*)::INTEGER FROM public.kyc_submissions),0,'a stranger reads no ID submission');
SELECT is((SELECT count(*)::INTEGER FROM storage.objects WHERE bucket_id='kyc'),0,'a stranger opens no ID photo');
SELECT is((SELECT count(*)::INTEGER FROM storage.objects WHERE bucket_id='handover'),0,'a stranger opens no handover photo');
SELECT is((SELECT count(*)::INTEGER FROM storage.objects WHERE bucket_id='payment-proof'),0,'a stranger opens no payment proof');
SELECT is((SELECT count(*)::INTEGER FROM public.booking_payments),0,'a stranger reads no payment');
SELECT is((SELECT count(*)::INTEGER FROM public.ledger_entries),0,'a stranger reads no ledger entry');
SELECT is((SELECT count(*)::INTEGER FROM public.audit_log),0,'a non-admin reads no audit log');
SELECT is((SELECT count(*)::INTEGER FROM public.notifications),0,'a stranger reads no one else''s notifications');
SELECT is((SELECT count(*)::INTEGER FROM public.item_pickup_details),0,'a stranger reads no exact address');
SELECT throws_ok($$SELECT public.get_booking_contact((SELECT id FROM ids WHERE name='verified'))$$,'P0001','NOT_ALLOWED',
    'a stranger gets no contact details');
SELECT throws_ok($$INSERT INTO storage.objects(bucket_id,name) VALUES ('kyc','a7600000-0000-0000-0000-000000000003/fake.jpg')$$,
    '42501',NULL,'nobody uploads into another user''s ID folder');
RESET ROLE;

-- The Renter never sees the Borrower's payment proof or ID photos.
SELECT pg_temp.as_user('a7600000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT is((SELECT count(*)::INTEGER FROM public.booking_payments),0,'the Renter reads no payment proof row');
SELECT is((SELECT count(*)::INTEGER FROM storage.objects WHERE bucket_id='payment-proof'),0,'the Renter opens no payment proof file');
SELECT is((SELECT count(*)::INTEGER FROM storage.objects WHERE bucket_id='kyc'),0,'the Renter opens no Borrower ID photo');
SELECT is((SELECT count(*)::INTEGER FROM public.profile_private WHERE user_id='a7600000-0000-0000-0000-000000000003'),0,
    'the Renter reads no Borrower private profile');
RESET ROLE;

-- ================================================================ 4. ID gate and account status
SELECT pg_temp.as_user('a7600000-0000-0000-0000-000000000005');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.create_booking_request('b7600000-0000-0000-0000-000000000001',CURRENT_DATE+40,CURRENT_DATE+41)$$,
    'P0001','KYC_REQUIRED','no ID submitted: request refused');
RESET ROLE;
SELECT pg_temp.as_user('a7600000-0000-0000-0000-000000000006');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.create_booking_request('b7600000-0000-0000-0000-000000000001',CURRENT_DATE+40,CURRENT_DATE+41)$$,
    'P0001','ACCOUNT_RESTRICTED','a suspended user cannot request');
RESET ROLE;
SELECT pg_temp.as_user('a7600000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.create_booking_request('b7600000-0000-0000-0000-000000000001',CURRENT_DATE+40,CURRENT_DATE+41)$$,
    'P0001','OWN_ITEM','nobody rents their own item');
RESET ROLE;

-- ================================================================ 5. terms ticks cannot be skipped
SELECT pg_temp.as_user('a7600000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.renter_decide_booking((SELECT id FROM ids WHERE name='pending'),TRUE,FALSE,
    (SELECT terms_document_id FROM public.booking_terms WHERE booking_id=(SELECT id FROM ids WHERE name='pending') AND audience='renter'),
    NULL,'test')$$,'P0001','TERMS_NOT_ACCEPTED','the Renter cannot accept without the tick');
SELECT throws_ok($$SELECT public.renter_decide_booking((SELECT id FROM ids WHERE name='pending'),TRUE,TRUE,
    (SELECT terms_document_id FROM public.booking_terms WHERE booking_id=(SELECT id FROM ids WHERE name='pending') AND audience='borrower'),
    NULL,'test')$$,'P0001','TERMS_VERSION_MISMATCH','the Renter cannot tick the wrong terms');
RESET ROLE;
INSERT INTO storage.objects(bucket_id,name) SELECT 'payment-proof','a7600000-0000-0000-0000-000000000003/' || id || '/p.jpg'
    FROM ids WHERE name='approved';
INSERT INTO storage.objects(bucket_id,name) SELECT 'payment-proof','a7600000-0000-0000-0000-000000000004/' || id || '/p.jpg'
    FROM ids WHERE name='approved';
SELECT pg_temp.as_user('a7600000-0000-0000-0000-000000000003');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.submit_payment_proof((SELECT id FROM ids WHERE name='approved'),FALSE,
    (SELECT terms_document_id FROM public.booking_terms WHERE booking_id=(SELECT id FROM ids WHERE name='approved') AND audience='borrower'),
    'a7600000-0000-0000-0000-000000000003/' || (SELECT id FROM ids WHERE name='approved') || '/p.jpg','REF-1','esewa','test')$$,
    'P0001','TERMS_NOT_ACCEPTED','the Borrower cannot pay without the tick');
SELECT throws_ok($$SELECT public.submit_payment_proof((SELECT id FROM ids WHERE name='approved'),TRUE,
    (SELECT terms_document_id FROM public.booking_terms WHERE booking_id=(SELECT id FROM ids WHERE name='approved') AND audience='borrower'),
    'a7600000-0000-0000-0000-000000000004/' || (SELECT id FROM ids WHERE name='approved') || '/p.jpg','REF-1','esewa','test')$$,
    'P0001','PROOF_MISSING','a proof in someone else''s folder is refused');
RESET ROLE;

-- ================================================================ 6. contact and address hidden until payment is verified
SELECT pg_temp.as_user('a7600000-0000-0000-0000-000000000003');
SET LOCAL ROLE authenticated;
SELECT is(public.get_booking_contact((SELECT id FROM ids WHERE name='submitted'))->>'phone',NULL,'no Renter phone before verification');
SELECT is(public.get_booking_contact((SELECT id FROM ids WHERE name='submitted'))->>'exact_address',NULL,'no exact address before verification');
SELECT is((SELECT count(*)::INTEGER FROM public.item_pickup_details),0,'the Borrower cannot read the address table directly');
SELECT is((SELECT count(*)::INTEGER FROM public.profile_private WHERE user_id='a7600000-0000-0000-0000-000000000002'),0,
    'the Borrower cannot read the Renter phone directly');
SELECT is(public.get_booking_contact((SELECT id FROM ids WHERE name='verified'))->>'phone','9800000062','phone unlocks after verification');
RESET ROLE;

-- ================================================================ 7. handover code
SELECT pg_temp.as_user('a7600000-0000-0000-0000-000000000001');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.get_handover_code((SELECT id FROM ids WHERE name='verified'))$$,'P0001','NOT_ALLOWED',
    'the admin cannot read a handover code');
RESET ROLE;
SELECT pg_temp.as_user('a7600000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.get_handover_code((SELECT id FROM ids WHERE name='verified'))$$,'P0001','NOT_ALLOWED',
    'the Renter cannot read the handover code');
RESET ROLE;
SELECT pg_temp.as_user('a7600000-0000-0000-0000-000000000003');
SET LOCAL ROLE authenticated;
SELECT matches(public.get_handover_code((SELECT id FROM ids WHERE name='verified'))->>'code','^[0-9]{6}$','only the Borrower reads it');
SELECT throws_ok($$SELECT public.get_handover_code((SELECT id FROM ids WHERE name='submitted'))$$,'P0001','INVALID_STATE',
    'no code before the payment is verified');
RESET ROLE;
-- Handover without the ID photo is refused and costs no attempt.
SELECT pg_temp.as_user('a7600000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.record_handover((SELECT id FROM ids WHERE name='verified2'),'000000',
    ARRAY['a7600000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='verified2') || '/item.jpg'],'{"ok":true}'::JSONB,
    'a7600000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='verified2') || '/face.jpg', NULL)$$,
    'P0001','EVIDENCE_MISSING','no handover without the Borrower ID photo');
SELECT throws_ok($$SELECT public.record_handover((SELECT id FROM ids WHERE name='verified2'),'000000',
    ARRAY['a7600000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='verified2') || '/item.jpg'],'{"ok":true}'::JSONB,
    'a7600000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='verified2') || '/face.jpg',
    'a7600000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='verified2') || '/never-uploaded.jpg')$$,
    'P0001','EVIDENCE_MISSING','an ID photo path that was never uploaded is refused');
RESET ROLE;
-- Guessing: four wrong codes are counted, the fifth locks, then even the right code is refused.
CREATE TEMP TABLE guesses(n INTEGER PRIMARY KEY, result JSONB);
GRANT ALL ON guesses TO authenticated;
CREATE TEMP TABLE wrong_code AS SELECT pg_temp.wrong(id) AS code FROM ids WHERE name='verified';
GRANT SELECT ON wrong_code TO authenticated;
SELECT pg_temp.as_user('a7600000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
INSERT INTO guesses SELECT g, public.record_handover((SELECT id FROM ids WHERE name='verified'),
    (SELECT code FROM wrong_code),
    ARRAY['a7600000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='verified') || '/item.jpg'],'{"ok":true}'::JSONB,
    'a7600000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='verified') || '/face.jpg',
    'a7600000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='verified') || '/id.jpg')
    FROM generate_series(1, 5) g;
SELECT is((SELECT result->>'error' FROM guesses WHERE n=1),'CODE_INVALID','a wrong code is refused');
SELECT is((SELECT result->>'attempts_left' FROM guesses WHERE n=4),'1','attempts are counted down');
SELECT is((SELECT result->>'error' FROM guesses WHERE n=5),'CODE_LOCKED','the fifth wrong code locks');
SELECT throws_ok($$SELECT public.record_handover((SELECT id FROM ids WHERE name='verified'),'123456',
    ARRAY['a7600000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='verified') || '/item.jpg'],'{"ok":true}'::JSONB,
    'a7600000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='verified') || '/face.jpg',
    'a7600000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='verified') || '/id.jpg')$$,
    'P0001','CODE_LOCKED','after the lock no code is tried at all');
SELECT is((SELECT status FROM public.bookings WHERE id=(SELECT id FROM ids WHERE name='verified')),'payment_verified',
    'guessing never hands the item over');
RESET ROLE;
SELECT pg_temp.as_user('a7600000-0000-0000-0000-000000000003');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.get_handover_code((SELECT id FROM ids WHERE name='verified'))$$,'P0001','CODE_LOCKED',
    'a locked code is hidden from the Borrower too');
RESET ROLE;

-- ================================================================ 8. admin-only operations
SELECT pg_temp.as_user('a7600000-0000-0000-0000-000000000004');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.admin_update_setting('commission_rate','0.5')$$,'P0001','NOT_ADMIN','settings need an admin');
SELECT throws_ok($$SELECT public.admin_publish_terms('borrower','Sneaky terms')$$,'P0001','NOT_ADMIN','terms need an admin');
SELECT throws_ok($$SELECT public.admin_review_kyc('a7600000-0000-0000-0000-000000000004','verified')$$,'P0001','NOT_ADMIN',
    'ID review needs an admin');
SELECT throws_ok($$SELECT public.admin_set_user_status('a7600000-0000-0000-0000-000000000006','active','me')$$,'P0001','NOT_ADMIN',
    'reactivating a user needs an admin');
SELECT throws_ok($$SELECT public.admin_approve_order((SELECT id FROM ids WHERE name='pending'),TRUE)$$,'P0001','NOT_ADMIN',
    'order approval needs an admin');
SELECT throws_ok($$SELECT public.admin_verify_payment((SELECT id FROM ids WHERE name='submitted'),TRUE,100)$$,'P0001','NOT_ADMIN',
    'payment verification needs an admin');
SELECT throws_ok($$SELECT public.settle_booking((SELECT id FROM ids WHERE name='verified'))$$,'P0001','NOT_ADMIN',
    'settlement needs an admin');
SELECT throws_ok($$SELECT public.admin_reset_handover_code((SELECT id FROM ids WHERE name='verified'),'please')$$,'P0001','NOT_ADMIN',
    'a code reset needs an admin');
SELECT throws_ok($$SELECT public.admin_release_status()$$,'P0001','NOT_ADMIN','the go-live checks need an admin');
SELECT throws_ok($$SELECT public.admin_run_jobs()$$,'P0001','NOT_ADMIN','running the jobs needs an admin');
SELECT ok(NOT has_function_privilege('authenticated','public.service_identity_photos_due(integer)','EXECUTE'),
    'service-only functions are closed to clients');
RESET ROLE;

-- ================================================================ 9. money integrity
SELECT pg_temp.as_user('a7600000-0000-0000-0000-000000000001');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.admin_verify_payment((SELECT id FROM ids WHERE name='submitted'),TRUE,
    (SELECT (rental_fee + deposit_amount - 1)::INTEGER FROM public.bookings WHERE id=(SELECT id FROM ids WHERE name='submitted')))$$,
    'P0001','AMOUNT_MISMATCH','an admin cannot verify the wrong amount');
SELECT throws_ok($$SELECT public.admin_update_setting('commission_rate','1.5')$$,'P0001','INVALID_VALUE','a rate above 100% is refused');
SELECT throws_ok($$SELECT public.admin_update_setting('deposit_rate','-0.1')$$,'P0001','INVALID_VALUE','a negative rate is refused');
RESET ROLE;
-- Snapshot rule: a rate change after the request never changes that booking.
CREATE TEMP TABLE before_change AS SELECT id, commission_amount, deposit_amount FROM public.bookings;
SELECT pg_temp.as_user('a7600000-0000-0000-0000-000000000001');
SELECT public.admin_update_setting('commission_rate','0.25');
SELECT is((SELECT count(*)::INTEGER FROM public.bookings b JOIN before_change o USING (id)
    WHERE b.commission_amount <> o.commission_amount OR b.deposit_amount <> o.deposit_amount),0,
    'a rate change leaves existing bookings unchanged');
-- Double booking: dates that are already accepted cannot be requested (and could never be accepted twice).
SELECT pg_temp.as_user('a7600000-0000-0000-0000-000000000004');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.create_booking_request('b7600000-0000-0000-0000-000000000001',CURRENT_DATE+2,CURRENT_DATE+3)$$,
    'P0001','DATES_TAKEN','accepted dates cannot be booked again');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;

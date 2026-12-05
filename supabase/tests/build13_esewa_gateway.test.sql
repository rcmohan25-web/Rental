-- Build 1.3 (Phase 8): eSewa in test mode. Intents, the retry key (double tap), the service completion with
-- forged, replayed and mismatched callbacks, the QR proof closed by an eSewa payment, reads, the expiry job.
-- Test-only values, never configuration.
-- assertions: 49
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET search_path = public, extensions;
SELECT no_plan();
-- Written before Build 1.4: its bookings have no delivery address (Build 1.4 suite checks ADDRESS_REQUIRED).
UPDATE public.app_settings SET value='false' WHERE key='delivery_address_required';

-- ---------------------------------------------------------------- setup
INSERT INTO public.app_settings(key,value) VALUES ('commission_rate','0.1'),('deposit_rate','0.2'),
 ('min_declared_value','2000'),('min_deposit_amount','0'),('request_expiry_hours','48'),('auto_approve_orders','true'),
 ('phone_required','true'),('gateway_payments','true')
 ON CONFLICT (key) DO UPDATE SET value=EXCLUDED.value;
INSERT INTO public.terms_documents(title,version,content,status,audience,is_active,published_at)
 SELECT a || ' terms','b13','Prototype terms, not legal advice.','published',a,TRUE,NOW()
 FROM unnest(ARRAY['general','borrower','renter']) a
 WHERE NOT EXISTS (SELECT 1 FROM public.terms_documents t WHERE t.audience = a AND t.is_active);
INSERT INTO auth.users(id,email,raw_user_meta_data) VALUES
 ('c1300000-0000-0000-0000-000000000001','b13-renter@test.invalid','{"display_name":"Rita Renter","phone":"9841300001"}'),
 ('c1300000-0000-0000-0000-000000000002','b13-borrower@test.invalid','{"display_name":"Bina Borrower","phone":"9841300002"}'),
 ('c1300000-0000-0000-0000-000000000003','b13-stranger@test.invalid','{"display_name":"Sam","phone":"9841300003"}'),
 ('c1300000-0000-0000-0000-000000000004','b13-admin@test.invalid','{"display_name":"Admin"}');
UPDATE public.profiles SET role='admin' WHERE id='c1300000-0000-0000-0000-000000000004';
UPDATE public.profiles SET kyc_status='verified' WHERE id IN ('c1300000-0000-0000-0000-000000000001',
 'c1300000-0000-0000-0000-000000000002','c1300000-0000-0000-0000-000000000003');
INSERT INTO storage.objects(bucket_id,name) VALUES ('item-photos','c1300000-0000-0000-0000-000000000001/cam.jpg');
INSERT INTO public.items(id,lender_id,title,daily_rate,declared_value,pickup_area,status,category,condition,photo_paths)
 VALUES ('d1300000-0000-0000-0000-000000000001','c1300000-0000-0000-0000-000000000001','Camera',1000,20000,
 'Jawalakhel, Lalitpur','active','camera','good',ARRAY['c1300000-0000-0000-0000-000000000001/cam.jpg']);
CREATE TEMP TABLE ids(name TEXT PRIMARY KEY, id UUID);
GRANT SELECT ON ids TO authenticated;
CREATE FUNCTION pg_temp.as_user(p TEXT) RETURNS VOID LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::TEXT, TRUE);
$$;
CREATE FUNCTION pg_temp.as_service() RETURNS VOID LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims', '{"role":"service_role"}', TRUE);
$$;
-- Two bookings of 2 days each: 2,000 fee + 4,000 deposit = 6,000.
SELECT pg_temp.as_user('c1300000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT public.create_booking_request('d1300000-0000-0000-0000-000000000001',CURRENT_DATE+3,CURRENT_DATE+4);
SELECT public.create_booking_request('d1300000-0000-0000-0000-000000000001',CURRENT_DATE+10,CURRENT_DATE+11);
RESET ROLE;
INSERT INTO ids SELECT 'b1',id FROM public.bookings WHERE item_id='d1300000-0000-0000-0000-000000000001' AND start_date=CURRENT_DATE+3;
INSERT INTO ids SELECT 'b2',id FROM public.bookings WHERE item_id='d1300000-0000-0000-0000-000000000001' AND start_date=CURRENT_DATE+10;
INSERT INTO ids SELECT 'terms_b1',terms_document_id FROM public.booking_terms
 WHERE booking_id=(SELECT id FROM ids WHERE name='b1') AND audience='borrower';
INSERT INTO ids SELECT 'terms_b2',terms_document_id FROM public.booking_terms
 WHERE booking_id=(SELECT id FROM ids WHERE name='b2') AND audience='borrower';
SELECT pg_temp.as_user('c1300000-0000-0000-0000-000000000001');
SET LOCAL ROLE authenticated;
SELECT public.renter_decide_booking(b.id,TRUE,TRUE,bt.terms_document_id,NULL,'1.3.0')
 FROM public.bookings b JOIN public.booking_terms bt ON bt.booking_id=b.id AND bt.audience='renter'
 WHERE b.item_id='d1300000-0000-0000-0000-000000000001' ORDER BY b.start_date;
RESET ROLE;
SELECT is((SELECT array_agg(status ORDER BY start_date) FROM public.bookings WHERE item_id='d1300000-0000-0000-0000-000000000001'),
 ARRAY['awaiting_payment','awaiting_payment'],'both bookings wait for payment');

-- ---------------------------------------------------------------- settings
SELECT ok(public.get_public_settings() ? 'gateway_payments','the app can see whether eSewa is offered');
SELECT throws_ok($$INSERT INTO public.app_settings(key,value) VALUES ('gateway_payments','"yes"') ON CONFLICT (key)
 DO UPDATE SET value=EXCLUDED.value$$,'P0001','INVALID_VALUE','gateway_payments must be true or false');

-- ---------------------------------------------------------------- start_gateway_payment
SET LOCAL ROLE anon;
SELECT throws_ok($$SELECT public.start_gateway_payment(NULL,TRUE,NULL,'x')$$,'42501',NULL,'signed out cannot start a payment');
RESET ROLE;
SELECT pg_temp.as_user('c1300000-0000-0000-0000-000000000003');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.start_gateway_payment((SELECT id FROM ids WHERE name='b1'),TRUE,
 (SELECT id FROM ids WHERE name='terms_b1'),'1.3.0')$$,'P0001','NOT_ALLOWED','only the Borrower can pay');
RESET ROLE;
UPDATE public.app_settings SET value='false' WHERE key='gateway_payments';
SELECT pg_temp.as_user('c1300000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.start_gateway_payment((SELECT id FROM ids WHERE name='b1'),TRUE,
 (SELECT id FROM ids WHERE name='terms_b1'),'1.3.0')$$,'P0001','GATEWAY_DISABLED','switched off by the admin: refused');
RESET ROLE;
UPDATE public.app_settings SET value='true' WHERE key='gateway_payments';
SELECT pg_temp.as_user('c1300000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.start_gateway_payment((SELECT id FROM ids WHERE name='b1'),FALSE,
 (SELECT id FROM ids WHERE name='terms_b1'),'1.3.0')$$,'P0001','TERMS_NOT_ACCEPTED','no tick, no payment');
SELECT throws_ok($$SELECT public.start_gateway_payment((SELECT id FROM ids WHERE name='b1'),TRUE,
 (SELECT terms_document_id FROM public.booking_terms WHERE booking_id=(SELECT id FROM ids WHERE name='b1')
 AND audience='renter'),'1.3.0')$$,'P0001','TERMS_VERSION_MISMATCH','the renter terms are not the borrower terms');
CREATE TEMP TABLE start1 AS SELECT public.start_gateway_payment((SELECT id FROM ids WHERE name='b1'),TRUE,
 (SELECT id FROM ids WHERE name='terms_b1'),'1.3.0','bbbbbbbb-1313-4131-8131-131313131313') AS r;
SELECT is((SELECT (r->>'amount')::INTEGER FROM start1),6000,'the amount is the snapshot total (fee + deposit)');
SELECT ok((SELECT (r->>'test_mode')::BOOLEAN FROM start1),'the result says test mode');
SELECT ok((SELECT r->>'transaction_uuid' ~ '^RNT-[0-9]{6}-[0-9a-f]{20}$' FROM start1),'eSewa gets a safe transaction id');
SELECT is((SELECT public.start_gateway_payment((SELECT id FROM ids WHERE name='b1'),TRUE,
 (SELECT id FROM ids WHERE name='terms_b1'),'1.3.0','bbbbbbbb-1313-4131-8131-131313131313')->>'intent_id'),
 (SELECT r->>'intent_id' FROM start1),'a double tap with the same key returns the same payment');
SELECT throws_ok($$SELECT public.start_gateway_payment((SELECT id FROM ids WHERE name='b2'),TRUE,
 (SELECT id FROM ids WHERE name='terms_b2'),'1.3.0','bbbbbbbb-1313-4131-8131-131313131313')$$,'P0001','INVALID_VALUE',
 'a key used for another booking is refused');
SELECT throws_ok($$SELECT * FROM public.payment_intents$$,'42501',NULL,'apps cannot read intents directly');
SELECT throws_ok($$SELECT public.service_complete_gateway_payment((SELECT (r->>'intent_id')::UUID FROM start1),
 (SELECT r->>'transaction_uuid' FROM start1),'COMPLETE',6000,'REF1')$$,'42501',NULL,'apps cannot complete a payment');
RESET ROLE;
GRANT SELECT ON start1 TO PUBLIC;
SELECT is((SELECT count(*)::INTEGER FROM public.payment_intents WHERE booking_id=(SELECT id FROM ids WHERE name='b1')),1,
 'one intent for the double tap');
SELECT is((SELECT count(*)::INTEGER FROM public.terms_acceptances WHERE booking_id=(SELECT id FROM ids WHERE name='b1')
 AND role='borrower'),1,'the Borrower tick is recorded before paying');
SELECT ok(has_function_privilege('service_role','public.service_complete_gateway_payment(uuid,text,text,numeric,text)','EXECUTE'),
 'the service role may complete payments');

-- ---------------------------------------------------------------- forged, pending, mismatched amount
SELECT pg_temp.as_service();
SET LOCAL ROLE service_role;
SELECT throws_ok($$SELECT public.service_complete_gateway_payment((SELECT (r->>'intent_id')::UUID FROM start1),
 'RNT-000000-forgedforgedforgedforg','COMPLETE',6000,'REF1')$$,'P0001','GATEWAY_MISMATCH',
 'a callback for another transaction is refused');
SELECT is(public.service_complete_gateway_payment((SELECT (r->>'intent_id')::UUID FROM start1),
 (SELECT r->>'transaction_uuid' FROM start1),'PENDING',6000,NULL)->>'result','pending','eSewa still pending: wait');
SELECT is(public.service_complete_gateway_payment((SELECT (r->>'intent_id')::UUID FROM start1),
 (SELECT r->>'transaction_uuid' FROM start1),'COMPLETE',5000,'REF-LOW')->>'result','refund_due',
 'a different amount is never accepted');
RESET ROLE;
SELECT is((SELECT status FROM public.bookings WHERE id=(SELECT id FROM ids WHERE name='b1')),'awaiting_payment',
 'the booking is not verified by a wrong amount');
SELECT is((SELECT failure_reason FROM public.payment_intents WHERE id=(SELECT (r->>'intent_id')::UUID FROM start1)),
 'amount_mismatch','the reason is kept for the admin');
SELECT ok(EXISTS (SELECT 1 FROM public.notifications WHERE user_id='c1300000-0000-0000-0000-000000000004'
 AND event='gateway_refund_due'),'the admins are told to refund it');
SELECT pg_temp.as_service();
SET LOCAL ROLE service_role;
SELECT is(public.service_complete_gateway_payment((SELECT (r->>'intent_id')::UUID FROM start1),
 (SELECT r->>'transaction_uuid' FROM start1),'COMPLETE',6000,'REF1')->>'result','refund_due',
 'a closed attempt stays closed');
RESET ROLE;

-- ---------------------------------------------------------------- a good payment
SELECT pg_temp.as_user('c1300000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
CREATE TEMP TABLE start2 AS SELECT public.start_gateway_payment((SELECT id FROM ids WHERE name='b1'),TRUE,
 (SELECT id FROM ids WHERE name='terms_b1'),'1.3.0') AS r;
CREATE TEMP TABLE start3 AS SELECT public.start_gateway_payment((SELECT id FROM ids WHERE name='b1'),TRUE,
 (SELECT id FROM ids WHERE name='terms_b1'),'1.3.0') AS r;
RESET ROLE;
GRANT SELECT ON start2, start3 TO PUBLIC;
SELECT is((SELECT status FROM public.payment_intents WHERE id=(SELECT (r->>'intent_id')::UUID FROM start2)),'superseded',
 'a new attempt supersedes the open one');
SELECT pg_temp.as_service();
SET LOCAL ROLE service_role;
SELECT is(public.service_complete_gateway_payment((SELECT (r->>'intent_id')::UUID FROM start3),
 (SELECT r->>'transaction_uuid' FROM start3),'COMPLETE',6000,'0007ZJB')->>'result','completed','eSewa COMPLETE verifies');
SELECT is(public.service_complete_gateway_payment((SELECT (r->>'intent_id')::UUID FROM start3),
 (SELECT r->>'transaction_uuid' FROM start3),'COMPLETE',6000,'0007ZJB')->>'result','already_completed',
 'a replayed callback changes nothing');
SELECT is(public.service_complete_gateway_payment((SELECT (r->>'intent_id')::UUID FROM start2),
 (SELECT r->>'transaction_uuid' FROM start2),'COMPLETE',6000,'0007ZJC')->>'result','refund_due',
 'a second payment for a verified booking is refunded, not counted');
RESET ROLE;
SELECT is((SELECT status FROM public.bookings WHERE id=(SELECT id FROM ids WHERE name='b1')),'payment_verified',
 'the booking is verified without an admin');
SELECT is((SELECT count(*)::INTEGER FROM public.booking_payments WHERE booking_id=(SELECT id FROM ids WHERE name='b1')
 AND status='verified' AND source='gateway' AND amount_received=6000 AND reference='0007ZJB' AND channel='esewa'),1,
 'one verified eSewa payment row');
SELECT is((SELECT count(*)::INTEGER FROM public.booking_handover_codes WHERE booking_id=(SELECT id FROM ids WHERE name='b1')),1,
 'the handover code is issued');
SELECT ok(rental_private.payment_is_verified((SELECT b FROM public.bookings b WHERE id=(SELECT id FROM ids WHERE name='b1'))),
 'settlement accepts the eSewa payment');
SELECT ok(EXISTS (SELECT 1 FROM public.audit_log WHERE action='gateway_verify_payment'
 AND target_id=(SELECT id FROM ids WHERE name='b1')::TEXT),'the verification is audited');
SELECT pg_temp.as_user('c1300000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT is((public.get_booking_contact((SELECT id FROM ids WHERE name='b1'))->>'unlocked')::BOOLEAN,TRUE,
 'contact details are unlocked as after an admin check');
SELECT is(public.get_gateway_payment((SELECT id FROM ids WHERE name='b1'))->>'status','completed',
 'the Borrower sees the eSewa result');
RESET ROLE;
SELECT pg_temp.as_user('c1300000-0000-0000-0000-000000000001');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.get_gateway_payment((SELECT id FROM ids WHERE name='b1'))$$,'P0001','NOT_ALLOWED',
 'the Renter does not see the payment details');
SELECT throws_ok($$SELECT public.admin_list_gateway_payments()$$,'P0001','NOT_ADMIN','only admins list eSewa payments');
RESET ROLE;
SELECT pg_temp.as_user('c1300000-0000-0000-0000-000000000004');
SET LOCAL ROLE authenticated;
SELECT is(jsonb_array_length(public.admin_list_gateway_payments()),3,'the admin sees every attempt');
SELECT is(jsonb_array_length(public.admin_list_gateway_payments('refund_due')),2,'and can filter the refunds');
SELECT throws_ok($$SELECT public.admin_verify_payment((SELECT id FROM ids WHERE name='b1'),TRUE,6000)$$,'P0001',
 'INVALID_STATE','an eSewa-verified booking has nothing for the admin to verify');
RESET ROLE;

-- ---------------------------------------------------------------- QR proof first, then eSewa
INSERT INTO storage.objects(bucket_id,name) VALUES
 ('payment-proof','c1300000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='b2')::TEXT || '/p.jpg');
SELECT pg_temp.as_user('c1300000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
CREATE TEMP TABLE start4 AS SELECT public.start_gateway_payment((SELECT id FROM ids WHERE name='b2'),TRUE,
 (SELECT id FROM ids WHERE name='terms_b2'),'1.3.0') AS r;
SELECT lives_ok($$SELECT public.submit_payment_proof((SELECT id FROM ids WHERE name='b2'),TRUE,(SELECT id FROM ids
 WHERE name='terms_b2'),'c1300000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='b2')::TEXT || '/p.jpg',
 'QR-REF','khalti','1.3.0')$$,'the QR channel still works');
SELECT throws_ok($$SELECT public.start_gateway_payment((SELECT id FROM ids WHERE name='b2'),TRUE,
 (SELECT id FROM ids WHERE name='terms_b2'),'1.3.0')$$,'P0001','INVALID_STATE','no new eSewa attempt after a proof');
RESET ROLE;
GRANT SELECT ON start4 TO PUBLIC;
SELECT pg_temp.as_service();
SET LOCAL ROLE service_role;
SELECT is(public.service_complete_gateway_payment((SELECT (r->>'intent_id')::UUID FROM start4),
 (SELECT r->>'transaction_uuid' FROM start4),'COMPLETE',6000,'0008AAA')->>'result','completed',
 'an eSewa payment made before the proof still counts');
RESET ROLE;
SELECT is((SELECT status FROM public.booking_payments WHERE booking_id=(SELECT id FROM ids WHERE name='b2') AND source='manual'),
 'rejected','the uploaded proof is closed for a manual refund');
SELECT is((SELECT count(*)::INTEGER FROM public.booking_payments WHERE booking_id=(SELECT id FROM ids WHERE name='b2')
 AND status='verified'),1,'exactly one verified payment');

-- ---------------------------------------------------------------- expiry job
UPDATE public.app_settings SET value='true' WHERE key='gateway_payments';
INSERT INTO public.payment_intents(booking_id,borrower_id,transaction_uuid,amount,created_at,expires_at)
 VALUES ((SELECT id FROM ids WHERE name='b2'),'c1300000-0000-0000-0000-000000000002','RNT-OLD-000000000001',6000,
 NOW()-INTERVAL '1 hour',NOW()-INTERVAL '30 minutes');
SELECT ok(rental_private.run_job('expire_payment_intents') >= 1,'the job expires abandoned attempts');
SELECT is((SELECT status FROM public.payment_intents WHERE transaction_uuid='RNT-OLD-000000000001'),'expired',
 'an abandoned attempt is expired');
SELECT ok(rental_private.run_all_jobs() ? 'expire_payment_intents','"Run checks now" includes the new job');

SELECT * FROM finish();
ROLLBACK;

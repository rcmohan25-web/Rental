-- Build 1.4: delivery fee in the money formula and snapshot, the delivery address and its contact gate, Renter
-- auto-accept (standing renter terms tick, instant path to awaiting_payment, online payment only, 30-minute hold).
-- Test-only values, never configuration.
-- assertions: 69
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET search_path = public, extensions;
SELECT no_plan();

-- ---------------------------------------------------------------- setup
INSERT INTO public.app_settings(key,value) VALUES ('commission_rate','0.1'),('deposit_rate','0.2'),
 ('min_declared_value','2000'),('min_deposit_amount','0'),('request_expiry_hours','48'),('auto_approve_orders','true'),
 ('phone_required','true'),('gateway_payments','true'),('payment_hold_minutes','30'),('delivery_address_required','true')
 ON CONFLICT (key) DO UPDATE SET value=EXCLUDED.value;
INSERT INTO public.terms_documents(title,version,content,status,audience,is_active,published_at)
 SELECT a || ' terms','b14','Prototype terms, not legal advice.','published',a,TRUE,NOW()
 FROM unnest(ARRAY['general','borrower','renter']) a
 WHERE NOT EXISTS (SELECT 1 FROM public.terms_documents t WHERE t.audience = a AND t.is_active);
INSERT INTO auth.users(id,email,raw_user_meta_data) VALUES
 ('c1400000-0000-0000-0000-000000000001','b14-renter@test.invalid','{"display_name":"Ram Renter","phone":"9841400001"}'),
 ('c1400000-0000-0000-0000-000000000002','b14-borrower@test.invalid','{"display_name":"Bina Borrower","phone":"9841400002"}'),
 ('c1400000-0000-0000-0000-000000000003','b14-pending@test.invalid','{"display_name":"Pema Pending","phone":"9841400003"}'),
 ('c1400000-0000-0000-0000-000000000004','b14-admin@test.invalid','{"display_name":"Admin"}');
UPDATE public.profiles SET role='admin' WHERE id='c1400000-0000-0000-0000-000000000004';
UPDATE public.profiles SET kyc_status='verified' WHERE id IN ('c1400000-0000-0000-0000-000000000001',
 'c1400000-0000-0000-0000-000000000002');
UPDATE public.profiles SET kyc_status='pending' WHERE id='c1400000-0000-0000-0000-000000000003';
INSERT INTO storage.objects(bucket_id,name) VALUES ('item-photos','c1400000-0000-0000-0000-000000000001/a.jpg');
CREATE TEMP TABLE ids(name TEXT PRIMARY KEY, id UUID);
GRANT SELECT ON ids TO PUBLIC;
CREATE FUNCTION pg_temp.as_user(p TEXT) RETURNS VOID LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::TEXT, TRUE);
$$;

-- ---------------------------------------------------------------- money with a delivery fee (mirrors money_test.dart)
SELECT is(rental_private.calculate_money(3,3500,160000,0.1,0.2,0,300),
 '{"rental_fee":10500,"deposit_amount":32000,"commission_amount":1050,"lender_earning":9750,"borrower_total":42800,"delivery_fee":300}'::JSONB,
 'worked example with a 300 delivery fee: the Renter keeps all of it');
SELECT is(rental_private.calculate_money(1,100,2000,0.1,0.2,1000,150),
 '{"rental_fee":100,"deposit_amount":1000,"commission_amount":10,"lender_earning":240,"borrower_total":1250,"delivery_fee":150}'::JSONB,
 'minimum deposit and a delivery fee together');
SELECT is(rental_private.calculate_money(2,1000,20000,0.1,0.2,0,0) - 'delivery_fee',
 rental_private.calculate_money(2,1000,20000,0.1,0.2,0),'a zero delivery fee changes nothing');
SELECT is((rental_private.calculate_money(1,5,5,0.1,0.2,0,1)->>'commission_amount')::INTEGER,1,
 'no commission is taken on the delivery fee');
SELECT throws_ok($$SELECT rental_private.calculate_money(1,100,2000,0.1,0.2,0,-1)$$,'P0001','INVALID_MONEY',
 'a negative delivery fee is refused');
SELECT throws_ok($$SELECT rental_private.calculate_money(1,100,2000,0.1,0.2,0,12.5)$$,'P0001','INVALID_MONEY',
 'a fractional delivery fee is refused');
SELECT throws_ok($$SELECT rental_private.calculate_money(1,100,2000,0.1,0.2,0,100001)$$,'P0001','INVALID_MONEY',
 'a delivery fee above 100,000 is refused');

-- ---------------------------------------------------------------- listings: delivery fee and the auto-accept column
INSERT INTO public.items(id,lender_id,title,daily_rate,declared_value,pickup_area,status,category,condition,photo_paths)
 VALUES ('d1400000-0000-0000-0000-000000000001','c1400000-0000-0000-0000-000000000001','Drone',1000,20000,
 'Jawalakhel, Lalitpur','active','camera','good',ARRAY['c1400000-0000-0000-0000-000000000001/a.jpg']),
 ('d1400000-0000-0000-0000-000000000002','c1400000-0000-0000-0000-000000000001','Tent',500,10000,
 'Patan, Lalitpur','active','camping','good',ARRAY['c1400000-0000-0000-0000-000000000001/a.jpg']);
SELECT pg_temp.as_user('c1400000-0000-0000-0000-000000000001');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$UPDATE public.items SET delivery_fee=300 WHERE id='d1400000-0000-0000-0000-000000000001'$$,
 'the Renter sets a delivery fee on the listing');
SELECT lives_ok($$UPDATE public.items SET delivery_fee=200 WHERE id='d1400000-0000-0000-0000-000000000002'$$,
 'and on the second listing');
SELECT throws_ok($$UPDATE public.items SET delivery_fee=-5 WHERE id='d1400000-0000-0000-0000-000000000001'$$,'23514',NULL,
 'a negative delivery fee is refused');
SELECT throws_ok($$UPDATE public.items SET auto_accept=TRUE WHERE id='d1400000-0000-0000-0000-000000000001'$$,'42501',NULL,
 'auto-accept cannot be written directly');
SELECT is((SELECT delivery_fee::INTEGER FROM public.public_items WHERE id='d1400000-0000-0000-0000-000000000001'),300,
 'Explore shows the delivery fee');

-- ---------------------------------------------------------------- auto-accept switch
SELECT throws_ok($$SELECT public.set_auto_accept('d1400000-0000-0000-0000-000000000001',TRUE)$$,'P0001','TERMS_NOT_ACCEPTED',
 'auto-accept needs the standing renter terms tick');
SELECT is((public.get_auto_accept_status()->>'terms_accepted')::BOOLEAN,FALSE,'status: not ticked yet');
SELECT throws_ok($$SELECT public.accept_standing_renter_terms((SELECT id FROM public.terms_documents WHERE audience='borrower'
 AND is_active),'1.4.0')$$,'P0001','TERMS_VERSION_MISMATCH','only the active renter terms can be ticked');
SELECT is((public.accept_standing_renter_terms((SELECT id FROM public.terms_documents WHERE audience='renter' AND is_active),
 '1.4.0')->>'terms_accepted')::BOOLEAN,TRUE,'the standing tick is recorded');
RESET ROLE;
UPDATE public.app_settings SET value='false' WHERE key='gateway_payments';
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.set_auto_accept('d1400000-0000-0000-0000-000000000001',TRUE)$$,'P0001','GATEWAY_DISABLED',
 'instant booking is online only: eSewa must be on');
RESET ROLE;
UPDATE public.app_settings SET value='true' WHERE key='gateway_payments';
SET LOCAL ROLE authenticated;
SELECT is((public.set_auto_accept('d1400000-0000-0000-0000-000000000001',TRUE)->>'updated')::INTEGER,1,
 'auto-accept on for one listing');
SELECT is((public.set_auto_accept(NULL,TRUE)->>'updated')::INTEGER,1,'"apply to all" turns on the rest');
SELECT is((public.set_auto_accept(NULL,FALSE)->>'updated')::INTEGER,2,'and off for all');
SELECT lives_ok($$SELECT public.set_auto_accept('d1400000-0000-0000-0000-000000000001',TRUE)$$,'back on for the drone');
RESET ROLE;
SELECT pg_temp.as_user('c1400000-0000-0000-0000-000000000003');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.set_auto_accept('d1400000-0000-0000-0000-000000000001',TRUE)$$,'P0001','NOT_ALLOWED',
 'nobody else switches my listing');
RESET ROLE;

-- ---------------------------------------------------------------- the Borrower's address
SELECT pg_temp.as_user('c1400000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT is(public.get_my_address(),NULL,'no saved address yet');
SELECT throws_ok($$SELECT public.set_my_address('Somewhere far',51.5,-0.12)$$,'P0001','INVALID_VALUE',
 'a pin outside Nepal is refused');
SELECT throws_ok($$SELECT public.set_my_address('abc',27.67,85.31)$$,'P0001','INVALID_VALUE','a too short address is refused');
SELECT is(public.set_my_address('House 12, Jhamsikhel, Lalitpur',27.678901,85.312345,'Blue gate')->>'address',
 'House 12, Jhamsikhel, Lalitpur','the default address is saved with its pin');
SELECT throws_ok($$UPDATE public.profile_private SET address_text='x' WHERE user_id=auth.uid()$$,'42501',NULL,
 'the address columns are written only through the RPC');

-- ---------------------------------------------------------------- the instant path
SELECT lives_ok($$SELECT public.create_booking_request('d1400000-0000-0000-0000-000000000001',CURRENT_DATE+3,CURRENT_DATE+4)$$,
 'request for an auto-accept listing');
RESET ROLE;
INSERT INTO ids SELECT 'instant',id FROM public.bookings WHERE item_id='d1400000-0000-0000-0000-000000000001'
 AND borrower_id='c1400000-0000-0000-0000-000000000002' AND start_date=CURRENT_DATE+3;
SELECT is((SELECT status FROM public.bookings WHERE id=(SELECT id FROM ids WHERE name='instant')),'awaiting_payment',
 'both IDs verified: straight to payment, no Renter tap and no admin approval');
SELECT ok((SELECT instant AND payment_hold_until BETWEEN NOW()+INTERVAL '29 minutes' AND NOW()+INTERVAL '31 minutes'
 FROM public.bookings WHERE id=(SELECT id FROM ids WHERE name='instant')),'marked instant with a 30-minute hold');
SELECT is((SELECT array[rental_fee,deposit_amount,commission_amount,lender_earning,delivery_fee]::INTEGER[] FROM public.bookings
 WHERE id=(SELECT id FROM ids WHERE name='instant')),ARRAY[2000,4000,200,2100,300],
 'the delivery fee is snapshotted and added to the Renter earning');
SELECT is((SELECT rental_private.borrower_total(b)::INTEGER FROM public.bookings b WHERE id=(SELECT id FROM ids WHERE name='instant')),
 6300,'the Borrower pays fee + deposit + delivery');
SELECT is((SELECT app_version FROM public.terms_acceptances WHERE booking_id=(SELECT id FROM ids WHERE name='instant')
 AND role='renter'),'auto-accept 1.4.0','the standing tick is recorded as the Renter''s acceptance');
SELECT is((SELECT address_text FROM public.booking_delivery WHERE booking_id=(SELECT id FROM ids WHERE name='instant')),
 'House 12, Jhamsikhel, Lalitpur','the saved address is copied to the booking');
SELECT throws_ok($$UPDATE public.bookings SET delivery_fee=0 WHERE id=(SELECT id FROM ids WHERE name='instant')$$,'P0001',
 'SNAPSHOT_IMMUTABLE','the delivery fee snapshot cannot change');
SELECT pg_temp.as_user('c1400000-0000-0000-0000-000000000003');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.create_booking_request('d1400000-0000-0000-0000-000000000001',CURRENT_DATE+20,CURRENT_DATE+21)$$,
 'a Borrower whose ID is still pending can request');
RESET ROLE;
SELECT is((SELECT status FROM public.bookings WHERE borrower_id='c1400000-0000-0000-0000-000000000003'),'requested',
 'without both IDs verified there is no instant booking');

-- ---------------------------------------------------------------- payment rules
INSERT INTO storage.objects(bucket_id,name) VALUES
 ('payment-proof','c1400000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='instant')::TEXT || '/p.jpg');
SELECT pg_temp.as_user('c1400000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.submit_payment_proof((SELECT id FROM ids WHERE name='instant'),TRUE,(SELECT terms_document_id
 FROM public.booking_terms WHERE booking_id=(SELECT id FROM ids WHERE name='instant') AND audience='borrower'),
 'c1400000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='instant')::TEXT || '/p.jpg','QR','khalti','1.4.0')$$,
 'P0001','ONLINE_PAYMENT_ONLY','an instant booking is paid online only');
SELECT is((public.start_gateway_payment((SELECT id FROM ids WHERE name='instant'),TRUE,(SELECT terms_document_id
 FROM public.booking_terms WHERE booking_id=(SELECT id FROM ids WHERE name='instant') AND audience='borrower'),'1.4.0')
 ->>'amount')::INTEGER,6300,'eSewa is asked for fee + deposit + delivery');
RESET ROLE;

-- ---------------------------------------------------------------- the address gate
SELECT pg_temp.as_user('c1400000-0000-0000-0000-000000000001');
SET LOCAL ROLE authenticated;
SELECT is(public.get_booking_delivery((SELECT id FROM ids WHERE name='instant'))->>'address',NULL,
 'the Renter cannot read the address before payment_verified');
SELECT is((public.get_booking_delivery((SELECT id FROM ids WHERE name='instant'))->>'has_address')::BOOLEAN,TRUE,
 'but knows an address is set');
SELECT is(public.get_booking_contact((SELECT id FROM ids WHERE name='instant'))->>'exact_address',NULL,
 'the contact gate hides it too');
SELECT is(public.get_booking_contact((SELECT id FROM ids WHERE name='instant'))->>'latitude',NULL,'and the pin');
SELECT throws_ok($$SELECT public.set_booking_delivery((SELECT id FROM ids WHERE name='instant'),'Elsewhere 1',27.7,85.3)$$,
 'P0001','NOT_ALLOWED','only the Borrower sets the delivery address');
SELECT throws_ok($$SELECT * FROM public.booking_delivery$$,'42501',NULL,'no direct read of delivery addresses');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',TRUE);
SET LOCAL ROLE service_role;
SELECT is(public.service_complete_gateway_payment(i.id,i.transaction_uuid,'COMPLETE',6300,'0009XYZ')->>'result','completed',
 'eSewa verifies the instant booking') FROM public.payment_intents i WHERE i.booking_id=(SELECT id FROM ids WHERE name='instant');
RESET ROLE;
SELECT pg_temp.as_user('c1400000-0000-0000-0000-000000000001');
SET LOCAL ROLE authenticated;
SELECT is(public.get_booking_delivery((SELECT id FROM ids WHERE name='instant'))->>'address','House 12, Jhamsikhel, Lalitpur',
 'from payment_verified the Renter sees where to deliver');
SELECT is((public.get_booking_contact((SELECT id FROM ids WHERE name='instant'))->>'latitude')::NUMERIC,27.678901,
 'with the pin for "See on Google Maps"');
RESET ROLE;
SELECT pg_temp.as_user('c1400000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.set_booking_delivery((SELECT id FROM ids WHERE name='instant'),'New place 22',27.7,85.3)$$,
 'P0001','INVALID_STATE','the address is fixed once paid');

-- ---------------------------------------------------------------- a normal booking needs an address before paying
SELECT lives_ok($$SELECT public.set_my_address('House 12, Jhamsikhel, Lalitpur',27.678901,85.312345)$$,'address kept');
RESET ROLE;
UPDATE public.profile_private SET address_text=NULL,address_lat=NULL,address_lng=NULL WHERE user_id='c1400000-0000-0000-0000-000000000002';
SELECT pg_temp.as_user('c1400000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.create_booking_request('d1400000-0000-0000-0000-000000000002',CURRENT_DATE+5,CURRENT_DATE+5)$$,
 'request for a normal listing');
RESET ROLE;
INSERT INTO ids SELECT 'normal',id FROM public.bookings WHERE item_id='d1400000-0000-0000-0000-000000000002';
SELECT is((SELECT status FROM public.bookings WHERE id=(SELECT id FROM ids WHERE name='normal')),'requested',
 'auto-accept off: the Renter decides');
SELECT pg_temp.as_user('c1400000-0000-0000-0000-000000000001');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.renter_decide_booking((SELECT id FROM ids WHERE name='normal'),TRUE,TRUE,(SELECT terms_document_id
 FROM public.booking_terms WHERE booking_id=(SELECT id FROM ids WHERE name='normal') AND audience='renter'),NULL,'1.4.0')$$,
 'the Renter accepts');
RESET ROLE;
SELECT pg_temp.as_user('c1400000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.start_gateway_payment((SELECT id FROM ids WHERE name='normal'),TRUE,(SELECT terms_document_id
 FROM public.booking_terms WHERE booking_id=(SELECT id FROM ids WHERE name='normal') AND audience='borrower'),'1.4.0')$$,
 'P0001','ADDRESS_REQUIRED','no delivery address, no payment');
SELECT is(public.set_booking_delivery((SELECT id FROM ids WHERE name='normal'),'Flat 3, Baneshwor, Kathmandu',27.6915,85.3420,
 'Call at the gate',TRUE)->>'note','Call at the gate','the Borrower pins the address for this booking');
SELECT is(public.get_my_address()->>'address','Flat 3, Baneshwor, Kathmandu','and saves it as the default');
RESET ROLE;
INSERT INTO storage.objects(bucket_id,name) VALUES
 ('payment-proof','c1400000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='normal')::TEXT || '/p.jpg');
SELECT pg_temp.as_user('c1400000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT is(public.submit_payment_proof((SELECT id FROM ids WHERE name='normal'),TRUE,(SELECT terms_document_id
 FROM public.booking_terms WHERE booking_id=(SELECT id FROM ids WHERE name='normal') AND audience='borrower'),
 'c1400000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='normal')::TEXT || '/p.jpg','QR-14','bank','1.4.0')
 ->>'status','payment_submitted','with an address the QR payment works');
RESET ROLE;
SELECT pg_temp.as_user('c1400000-0000-0000-0000-000000000004');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.admin_verify_payment((SELECT id FROM ids WHERE name='normal'),TRUE,2500)$$,'P0001',
 'AMOUNT_MISMATCH','fee + deposit without the delivery fee is not the total');
SELECT is(public.admin_verify_payment((SELECT id FROM ids WHERE name='normal'),TRUE,2700)->>'status','payment_verified',
 'the exact total includes the delivery fee');
RESET ROLE;

-- ---------------------------------------------------------------- the 30-minute hold
SELECT pg_temp.as_user('c1400000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.create_booking_request('d1400000-0000-0000-0000-000000000001',CURRENT_DATE+40,CURRENT_DATE+41)$$,
 'a second instant booking');
RESET ROLE;
INSERT INTO ids SELECT 'held',id FROM public.bookings WHERE item_id='d1400000-0000-0000-0000-000000000001' AND start_date=CURRENT_DATE+40;
SELECT is(rental_private.release_payment_holds(),0,'nothing is released inside the hold');
UPDATE public.bookings SET payment_hold_until=NOW()-INTERVAL '1 minute' WHERE id=(SELECT id FROM ids WHERE name='held');
INSERT INTO public.payment_intents(booking_id,borrower_id,transaction_uuid,amount)
 VALUES ((SELECT id FROM ids WHERE name='held'),'c1400000-0000-0000-0000-000000000002','RNT-HELD-0000000001',2300);
SELECT is(rental_private.release_payment_holds(),0,'an open eSewa attempt keeps the hold');
UPDATE public.payment_intents SET status='expired' WHERE transaction_uuid='RNT-HELD-0000000001';
SELECT pg_temp.as_user('c1400000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.start_gateway_payment((SELECT id FROM ids WHERE name='held'),TRUE,(SELECT terms_document_id
 FROM public.booking_terms WHERE booking_id=(SELECT id FROM ids WHERE name='held') AND audience='borrower'),'1.4.0')$$,
 'P0001','INVALID_STATE','no new attempt after the hold ran out');
RESET ROLE;
SELECT is(rental_private.run_job('release_payment_holds'),1,'the job cancels the unpaid instant booking');
SELECT is((SELECT status || '/' || decline_reason FROM public.bookings WHERE id=(SELECT id FROM ids WHERE name='held')),
 'cancelled/payment_hold_expired','with the reason');
SELECT pg_temp.as_user('c1400000-0000-0000-0000-000000000003');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.create_booking_request('d1400000-0000-0000-0000-000000000001',CURRENT_DATE+40,CURRENT_DATE+41)$$,
 'the dates are free again');
RESET ROLE;
SELECT throws_ok($$INSERT INTO public.app_settings(key,value) VALUES ('payment_hold_minutes','2') ON CONFLICT (key)
 DO UPDATE SET value=EXCLUDED.value$$,'P0001','INVALID_VALUE','a hold under 5 minutes is refused');
SELECT ok(public.get_public_settings() ? 'payment_hold_minutes','the app can show the hold');
SELECT ok(rental_private.run_all_jobs() ? 'release_payment_holds','"Run checks now" includes the hold job');

SELECT * FROM finish();
ROLLBACK;

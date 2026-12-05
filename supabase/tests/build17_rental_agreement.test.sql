-- Build 1.7: the rental agreement (ready from payment_verified, parties and admins only, frozen with a fingerprint,
-- admin print audited). Test-only values, never configuration.
-- assertions: 25
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET search_path = public, extensions;
SELECT no_plan();
UPDATE public.app_settings SET value='false' WHERE key='delivery_address_required';

INSERT INTO public.app_settings(key,value) VALUES ('commission_rate','0.1'),('deposit_rate','0.2'),
 ('min_declared_value','2000'),('min_deposit_amount','0'),('request_expiry_hours','48'),('auto_approve_orders','true'),
 ('phone_required','true')
 ON CONFLICT (key) DO UPDATE SET value=EXCLUDED.value;
INSERT INTO public.terms_documents(title,version,content,status,audience,is_active,published_at)
 SELECT a || ' terms','b17','Prototype terms, not legal advice.','published',a,TRUE,NOW()
 FROM unnest(ARRAY['general','borrower','renter']) a
 WHERE NOT EXISTS (SELECT 1 FROM public.terms_documents t WHERE t.audience = a AND t.is_active);
INSERT INTO auth.users(id,email,raw_user_meta_data) VALUES
 ('c1700000-0000-0000-0000-000000000001','b17-renter@test.invalid','{"display_name":"Rita Renter","phone":"9841700001"}'),
 ('c1700000-0000-0000-0000-000000000002','b17-borrower@test.invalid','{"display_name":"Bina Borrower","phone":"9841700002"}'),
 ('c1700000-0000-0000-0000-000000000003','b17-stranger@test.invalid','{"display_name":"Sam Stranger","phone":"9841700003"}'),
 ('c1700000-0000-0000-0000-000000000004','b17-admin@test.invalid','{"display_name":"Admin"}');
UPDATE public.profiles SET role='admin' WHERE id='c1700000-0000-0000-0000-000000000004';
UPDATE public.profiles SET kyc_status='verified' WHERE id IN ('c1700000-0000-0000-0000-000000000001',
 'c1700000-0000-0000-0000-000000000002','c1700000-0000-0000-0000-000000000003');
UPDATE public.profile_private SET legal_name='Rita Kumari Shrestha' WHERE user_id='c1700000-0000-0000-0000-000000000001';
INSERT INTO storage.objects(bucket_id,name) VALUES ('item-photos','c1700000-0000-0000-0000-000000000001/a.jpg');
INSERT INTO public.items(id,lender_id,title,daily_rate,declared_value,pickup_area,status,category,condition,photo_paths)
 VALUES ('d1700000-0000-0000-0000-000000000001','c1700000-0000-0000-0000-000000000001','Camera',500,10000,
 'Thamel, Kathmandu','active','electronics','good',ARRAY['c1700000-0000-0000-0000-000000000001/a.jpg']);
CREATE TEMP TABLE ids(name TEXT PRIMARY KEY, id UUID);
GRANT SELECT ON ids TO PUBLIC;
CREATE FUNCTION pg_temp.as_user(p TEXT) RETURNS VOID LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::TEXT, TRUE);
$$;
SELECT pg_temp.as_user('c1700000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT public.create_booking_request('d1700000-0000-0000-0000-000000000001',CURRENT_DATE+2,CURRENT_DATE+3);
RESET ROLE;
INSERT INTO ids SELECT 'b',id FROM public.bookings WHERE item_id='d1700000-0000-0000-0000-000000000001';

-- ---------------------------------------------------------------- not ready before payment
SELECT pg_temp.as_user('c1700000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.get_rental_agreement((SELECT id FROM ids WHERE name='b'))$$,'P0001',
 'AGREEMENT_NOT_READY','no agreement while the request is open');
SELECT throws_ok($$SELECT public.verify_rental_agreement((SELECT id FROM ids WHERE name='b'),'00')$$,'P0001',
 'AGREEMENT_NOT_READY','nothing to verify yet');
RESET ROLE;
SELECT pg_temp.as_user('c1700000-0000-0000-0000-000000000001');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.renter_decide_booking((SELECT id FROM ids WHERE name='b'),TRUE,TRUE,(SELECT terms_document_id
 FROM public.booking_terms WHERE booking_id=(SELECT id FROM ids WHERE name='b') AND audience='renter'),NULL,'1.7.0')$$,
 'the Renter accepts');
SELECT throws_ok($$SELECT public.get_rental_agreement((SELECT id FROM ids WHERE name='b'))$$,'P0001',
 'AGREEMENT_NOT_READY','still not ready before the payment is verified');
RESET ROLE;
INSERT INTO storage.objects(bucket_id,name) VALUES
 ('payment-proof','c1700000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='b')::TEXT || '/p.jpg');
SELECT pg_temp.as_user('c1700000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.submit_payment_proof((SELECT id FROM ids WHERE name='b'),TRUE,(SELECT terms_document_id
 FROM public.booking_terms WHERE booking_id=(SELECT id FROM ids WHERE name='b') AND audience='borrower'),
 'c1700000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='b')::TEXT || '/p.jpg','QR17','esewa','1.7.0')$$,
 'the Borrower pays');
RESET ROLE;
SELECT pg_temp.as_user('c1700000-0000-0000-0000-000000000004');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.admin_verify_payment((SELECT id FROM ids WHERE name='b'),TRUE,3000)$$,'Sapati verifies it');
RESET ROLE;

-- ---------------------------------------------------------------- the parties read it
SELECT pg_temp.as_user('c1700000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
CREATE TEMP TABLE a1 AS SELECT public.get_rental_agreement((SELECT id FROM ids WHERE name='b')) AS j;
RESET ROLE;
GRANT SELECT ON a1 TO PUBLIC;
SELECT is((SELECT j->>'viewer' FROM a1),'borrower','the Borrower opens the agreement');
SELECT ok((SELECT j->>'agreement_number' ~ '^RA-[0-9A-F]{10}$' FROM a1),'it has an agreement number');
SELECT is((SELECT j->'renter'->>'legal_name' FROM a1),'Rita Kumari Shrestha','with the Renter''s verified legal name');
SELECT is((SELECT j->'borrower'->>'name' FROM a1),'Bina Borrower','and the Borrower''s name');
SELECT is((SELECT j->'renter'->>'phone' FROM a1),'9841700001','phone numbers are on it (payment verified)');
SELECT is((SELECT (j->'money'->>'borrower_total')::NUMERIC FROM a1),3000::NUMERIC,'the Borrower total from the snapshot');
SELECT is((SELECT (j->'money'->>'rental_fee')::NUMERIC FROM a1),1000::NUMERIC,'the rent for two days');
SELECT is((SELECT jsonb_array_length(j->'terms') FROM a1),2,'both accepted terms versions are listed');
SELECT ok((SELECT j->>'fingerprint' ~ '^[0-9a-f]{64}$' FROM a1),'with a SHA-256 fingerprint');
SELECT pg_temp.as_user('c1700000-0000-0000-0000-000000000001');
SET LOCAL ROLE authenticated;
SELECT is(public.get_rental_agreement((SELECT id FROM ids WHERE name='b'))->>'fingerprint',(SELECT j->>'fingerprint' FROM a1),
 'the Renter sees the same frozen agreement');
SELECT is(public.verify_rental_agreement((SELECT id FROM ids WHERE name='b'),upper((SELECT j->>'fingerprint' FROM a1)))->>'matches',
 'true','a printed fingerprint can be checked');
SELECT is(public.verify_rental_agreement((SELECT id FROM ids WHERE name='b'),'abc')->>'matches','false',
 'a wrong one does not match');
RESET ROLE;

-- ---------------------------------------------------------------- frozen
UPDATE public.profile_private SET legal_name='Changed Later' WHERE user_id='c1700000-0000-0000-0000-000000000001';
SELECT pg_temp.as_user('c1700000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT is(public.get_rental_agreement((SELECT id FROM ids WHERE name='b'))->'renter'->>'legal_name','Rita Kumari Shrestha',
 'a later change does not alter the issued agreement');
SELECT throws_ok($$SELECT * FROM public.rental_agreements$$,'42501',NULL,'the table is not readable directly');
RESET ROLE;
SELECT throws_ok($$UPDATE public.rental_agreements SET fingerprint=repeat('0',64)$$,'P0001','AGREEMENT_IMMUTABLE',
 'not even the owner role can change an agreement');

-- ---------------------------------------------------------------- outsiders and the admin
SELECT pg_temp.as_user('c1700000-0000-0000-0000-000000000003');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.get_rental_agreement((SELECT id FROM ids WHERE name='b'))$$,'P0001','NOT_ALLOWED',
 'a stranger cannot read it');
RESET ROLE;
SET LOCAL ROLE anon;
SELECT throws_ok($$SELECT public.get_rental_agreement((SELECT id FROM ids WHERE name='b'))$$,'42501',NULL,
 'signed out cannot call it');
RESET ROLE;
SELECT pg_temp.as_user('c1700000-0000-0000-0000-000000000004');
SET LOCAL ROLE authenticated;
SELECT is(public.get_rental_agreement((SELECT id FROM ids WHERE name='b'))->>'viewer','admin','an admin prints it');
RESET ROLE;
SELECT ok(EXISTS (SELECT 1 FROM public.audit_log WHERE action='print_agreement'),'the admin print is audited');

SELECT * FROM finish();
ROLLBACK;

-- Build 1.5 (Phase 10): avatars, verified legal name, trust summary, review moderation, booking chat with masking,
-- reports and the security cases (chat unreadable to non-parties, no direct writes, originals admin-only).
-- Test-only values, never configuration.
-- assertions: 64
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET search_path = public, extensions;
SELECT no_plan();
UPDATE public.app_settings SET value='false' WHERE key='delivery_address_required';

-- ---------------------------------------------------------------- setup
INSERT INTO public.app_settings(key,value) VALUES ('commission_rate','0.1'),('deposit_rate','0.2'),
 ('min_declared_value','2000'),('min_deposit_amount','0'),('request_expiry_hours','48'),('auto_approve_orders','true'),
 ('phone_required','true'),('gateway_payments','true')
 ON CONFLICT (key) DO UPDATE SET value=EXCLUDED.value;
INSERT INTO public.terms_documents(title,version,content,status,audience,is_active,published_at)
 SELECT a || ' terms','b15','Prototype terms, not legal advice.','published',a,TRUE,NOW()
 FROM unnest(ARRAY['general','borrower','renter']) a
 WHERE NOT EXISTS (SELECT 1 FROM public.terms_documents t WHERE t.audience = a AND t.is_active);
INSERT INTO auth.users(id,email,raw_user_meta_data) VALUES
 ('c1500000-0000-0000-0000-000000000001','b15-renter@test.invalid','{"display_name":"Rita Renter","phone":"9841500001"}'),
 ('c1500000-0000-0000-0000-000000000002','b15-borrower@test.invalid','{"display_name":"Bina Borrower","phone":"9841500002"}'),
 ('c1500000-0000-0000-0000-000000000003','b15-stranger@test.invalid','{"display_name":"Sam Stranger","phone":"9841500003"}'),
 ('c1500000-0000-0000-0000-000000000004','b15-admin@test.invalid','{"display_name":"Admin"}');
UPDATE public.profiles SET role='admin' WHERE id='c1500000-0000-0000-0000-000000000004';
UPDATE public.profiles SET kyc_status='verified' WHERE id IN ('c1500000-0000-0000-0000-000000000001',
 'c1500000-0000-0000-0000-000000000002','c1500000-0000-0000-0000-000000000003');
INSERT INTO storage.objects(bucket_id,name) VALUES ('item-photos','c1500000-0000-0000-0000-000000000001/a.jpg'),
 ('avatars','c1500000-0000-0000-0000-000000000001/me.jpg'),('avatars','c1500000-0000-0000-0000-000000000003/x.jpg');
INSERT INTO public.items(id,lender_id,title,daily_rate,declared_value,pickup_area,status,category,condition,photo_paths)
 VALUES ('d1500000-0000-0000-0000-000000000001','c1500000-0000-0000-0000-000000000001','Guitar',500,10000,
 'Thamel, Kathmandu','active','music','good',ARRAY['c1500000-0000-0000-0000-000000000001/a.jpg']);
CREATE TEMP TABLE ids(name TEXT PRIMARY KEY, id UUID);
GRANT SELECT ON ids TO PUBLIC;
CREATE FUNCTION pg_temp.as_user(p TEXT) RETURNS VOID LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::TEXT, TRUE);
$$;
SELECT pg_temp.as_user('c1500000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT public.create_booking_request('d1500000-0000-0000-0000-000000000001',CURRENT_DATE+2,CURRENT_DATE+3);
RESET ROLE;
INSERT INTO ids SELECT 'b',id FROM public.bookings WHERE item_id='d1500000-0000-0000-0000-000000000001';

-- ---------------------------------------------------------------- avatars and the legal name
SELECT ok((SELECT public FROM storage.buckets WHERE id='avatars'),'the avatars bucket is public');
SELECT pg_temp.as_user('c1500000-0000-0000-0000-000000000001');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.set_my_avatar('c1500000-0000-0000-0000-000000000003/x.jpg')$$,'P0001','EVIDENCE_MISSING',
 'someone else''s file cannot be my photo');
SELECT throws_ok($$SELECT public.set_my_avatar('c1500000-0000-0000-0000-000000000001/none.jpg')$$,'P0001','EVIDENCE_MISSING',
 'a file that was not uploaded is refused');
SELECT is(public.set_my_avatar('c1500000-0000-0000-0000-000000000001/me.jpg')->>'avatar_path',
 'c1500000-0000-0000-0000-000000000001/me.jpg','my own upload becomes my photo');
SELECT throws_ok($$UPDATE public.profiles SET avatar_path=NULL WHERE id=auth.uid()$$,'42501',NULL,
 'the photo column is written only through the RPC');
SELECT throws_ok($$SELECT public.admin_set_legal_name(auth.uid(),'Rita Kumari Shrestha')$$,'P0001','NOT_ADMIN',
 'users cannot set their own legal name');
RESET ROLE;
SELECT pg_temp.as_user('c1500000-0000-0000-0000-000000000004');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.admin_set_legal_name('c1500000-0000-0000-0000-000000000001','R')$$,'P0001','INVALID_VALUE',
 'a one-letter name is refused');
SELECT is(public.admin_set_legal_name('c1500000-0000-0000-0000-000000000001','  Rita   Kumari Shrestha ')->>'legal_name',
 'Rita Kumari Shrestha','the admin records the name on the ID (spaces tidied)');
SELECT is(public.admin_set_legal_name('c1500000-0000-0000-0000-000000000002','Bina Thapa')->>'legal_name','Bina Thapa',
 'and the Borrower''s');
RESET ROLE;
SELECT ok(EXISTS (SELECT 1 FROM public.audit_log WHERE action='set_legal_name'),'setting a legal name is audited');

-- ---------------------------------------------------------------- trust summary and Explore
SELECT pg_temp.as_user('c1500000-0000-0000-0000-000000000003');
SET LOCAL ROLE authenticated;
CREATE TEMP TABLE t1 AS SELECT public.get_user_trust('c1500000-0000-0000-0000-000000000001') AS j;
SELECT is((SELECT j->>'first_name' FROM t1),'Rita','trust shows the first name only');
SELECT is((SELECT j->'badges' FROM t1),'["id_verified", "phone_added"]'::JSONB,'ID and phone badges');
SELECT is((SELECT j->>'legal_name' FROM t1),NULL,'a stranger never sees the legal name');
SELECT is((SELECT lender_avatar_path FROM public.public_items WHERE id='d1500000-0000-0000-0000-000000000001'),
 'c1500000-0000-0000-0000-000000000001/me.jpg','Explore shows the Renter''s photo');
SELECT ok((SELECT lender_id_verified FROM public.public_items WHERE id='d1500000-0000-0000-0000-000000000001'),
 'and the ID badge');
RESET ROLE;
SELECT pg_temp.as_user('c1500000-0000-0000-0000-000000000001');
SET LOCAL ROLE authenticated;
SELECT is(public.get_user_trust(auth.uid())->>'legal_name','Rita Kumari Shrestha','I see my own verified name');
SELECT is(public.get_booking_contact((SELECT id FROM ids WHERE name='b'))->>'legal_name',NULL,
 'the other party''s legal name stays hidden before payment');
RESET ROLE;

-- ---------------------------------------------------------------- chat before payment: masked
SELECT is(rental_private.mask_contact('call me on 984-1234567 or +977 9812345678'),
 'call me on [number hidden] or [number hidden]','phone numbers are masked');
SELECT is(rental_private.mask_contact('mail bina.t@gmail.com'),'mail [email hidden]','e-mail addresses are masked');
SELECT is(rental_private.mask_contact('see https://wa.me/9779812345678 and fb.com/bina'),'see [link hidden] and [link hidden]',
 'links are masked');
SELECT is(rental_private.mask_contact('pickup on 2026-12-10 for Rs 1,500 at 5 pm'),'pickup on 2026-12-10 for Rs 1,500 at 5 pm',
 'dates, prices and times stay');
SELECT pg_temp.as_user('c1500000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
CREATE TEMP TABLE m1 AS SELECT public.send_booking_message((SELECT id FROM ids WHERE name='b'),
 'Hi! Is it free? My number is 9812345678','aaaaaaaa-1515-4151-8151-151515151515') AS j;
SELECT is((SELECT j->>'body' FROM m1),'Hi! Is it free? My number is [number hidden]','the number is masked before payment');
SELECT ok((SELECT (j->>'masked')::BOOLEAN FROM m1),'and the message says so');
SELECT is((SELECT public.send_booking_message((SELECT id FROM ids WHERE name='b'),'Hi! Is it free? My number is 9812345678',
 'aaaaaaaa-1515-4151-8151-151515151515')->>'id'),(SELECT j->>'id' FROM m1),'a retry with the same client id sends once');
SELECT throws_ok($$SELECT public.send_booking_message((SELECT id FROM ids WHERE name='b'),'   ')$$,'P0001','INVALID_VALUE',
 'an empty message is refused');
SELECT throws_ok($$SELECT public.send_booking_message((SELECT id FROM ids WHERE name='b'),repeat('x',1001))$$,'P0001',
 'INVALID_VALUE','a message over 1,000 characters is refused');
SELECT throws_ok($$INSERT INTO public.booking_messages(booking_id,sender_id,body) VALUES ((SELECT id FROM ids WHERE name='b'),
 auth.uid(),'direct')$$,'42501',NULL,'no direct writes');
SELECT throws_ok($$SELECT * FROM public.booking_message_originals$$,'42501',NULL,'the unmasked text is not readable');
RESET ROLE;
GRANT SELECT ON m1 TO PUBLIC;
SELECT is((SELECT count(*)::INTEGER FROM public.booking_messages WHERE booking_id=(SELECT id FROM ids WHERE name='b')),1,
 'one message stored');
SELECT is((SELECT body FROM public.booking_message_originals),'Hi! Is it free? My number is 9812345678',
 'the original is kept for admins only');
SELECT is((SELECT count(*)::INTEGER FROM public.notifications WHERE user_id='c1500000-0000-0000-0000-000000000001'
 AND event='chat_message'),1,'the Renter gets a chat notification (push)');
SELECT pg_temp.as_user('c1500000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.send_booking_message((SELECT id FROM ids WHERE name='b'),'Also, can you deliver at 6?')$$,
 'a second message');
RESET ROLE;
SELECT is((SELECT count(*)::INTEGER FROM public.notifications WHERE user_id='c1500000-0000-0000-0000-000000000001'
 AND event='chat_message'),1,'no second push while the first is unread');

-- ---------------------------------------------------------------- who can read
SELECT pg_temp.as_user('c1500000-0000-0000-0000-000000000003');
SET LOCAL ROLE authenticated;
SELECT is((SELECT count(*)::INTEGER FROM public.booking_messages),0,'a stranger reads no message (RLS, also realtime)');
SELECT throws_ok($$SELECT public.list_booking_messages((SELECT id FROM ids WHERE name='b'))$$,'P0001','NOT_ALLOWED',
 'a stranger cannot list the chat');
SELECT throws_ok($$SELECT public.send_booking_message((SELECT id FROM ids WHERE name='b'),'hello')$$,'P0001','NOT_ALLOWED',
 'a stranger cannot write into it');
SELECT throws_ok($$SELECT public.report_booking_message((SELECT j->>'id' FROM m1)::UUID,'spam spam')$$,'P0001','NOT_ALLOWED',
 'a stranger cannot report it');
RESET ROLE;
SET LOCAL ROLE anon;
SELECT throws_ok($$SELECT count(*) FROM public.booking_messages$$,'42501',NULL,'signed out reads nothing');
RESET ROLE;
SELECT pg_temp.as_user('c1500000-0000-0000-0000-000000000001');
SET LOCAL ROLE authenticated;
SELECT is((SELECT count(*)::INTEGER FROM public.booking_messages),2,'the Renter reads the conversation');
SELECT is((public.list_booking_messages((SELECT id FROM ids WHERE name='b'))->>'masking')::BOOLEAN,TRUE,
 'the chat says contact details are masked until payment');
SELECT is(public.mark_booking_messages_read((SELECT id FROM ids WHERE name='b')),2,'reading marks both messages read');
SELECT is((public.count_unread_messages()->>'total')::INTEGER,0,'nothing unread afterwards');
SELECT is((SELECT count(*)::INTEGER FROM public.notifications WHERE event='chat_message' AND read_at IS NULL),0,
 'and the chat notification is cleared');
SELECT is(public.report_booking_message((SELECT j->>'id' FROM m1)::UUID,'Asking to pay outside the app')->>'status','open',
 'the Renter reports a message');
SELECT throws_ok($$SELECT public.report_booking_message((SELECT j->>'id' FROM m1)::UUID,'again please')$$,'P0001',
 'ALREADY_REPORTED','one open report per message');
RESET ROLE;
SELECT pg_temp.as_user('c1500000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.report_booking_message((SELECT j->>'id' FROM m1)::UUID,'my own message')$$,'P0001',
 'NOT_ALLOWED','nobody reports their own message');
RESET ROLE;

-- ---------------------------------------------------------------- moderation of the report
SELECT pg_temp.as_user('c1500000-0000-0000-0000-000000000004');
SET LOCAL ROLE authenticated;
SELECT is((public.admin_list_message_reports()->0->>'original_body'),'Hi! Is it free? My number is 9812345678',
 'the admin sees the unmasked text of a reported message');
SELECT throws_ok($$SELECT public.admin_resolve_message_report((public.admin_list_message_reports()->0->>'id')::UUID,
 'actioned','',TRUE)$$,'P0001','NOTE_REQUIRED','a decision needs a note');
SELECT is(public.admin_resolve_message_report((public.admin_list_message_reports()->0->>'id')::UUID,'actioned',
 'Off-platform payment request',TRUE)->>'message_hidden','true','the admin hides the message');
RESET ROLE;
SELECT pg_temp.as_user('c1500000-0000-0000-0000-000000000001');
SET LOCAL ROLE authenticated;
SELECT is((public.list_booking_messages((SELECT id FROM ids WHERE name='b'))->'messages'->0->>'body'),'Removed by Sapati',
 'a hidden message shows as removed');
SELECT lives_ok($$SELECT public.renter_decide_booking((SELECT id FROM ids WHERE name='b'),TRUE,TRUE,(SELECT terms_document_id
 FROM public.booking_terms WHERE booking_id=(SELECT id FROM ids WHERE name='b') AND audience='renter'),NULL,'1.5.0')$$,
 'the Renter accepts');
RESET ROLE;

-- ---------------------------------------------------------------- after payment: plain text and the legal name
INSERT INTO storage.objects(bucket_id,name) VALUES
 ('payment-proof','c1500000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='b')::TEXT || '/p.jpg');
SELECT pg_temp.as_user('c1500000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.submit_payment_proof((SELECT id FROM ids WHERE name='b'),TRUE,(SELECT terms_document_id
 FROM public.booking_terms WHERE booking_id=(SELECT id FROM ids WHERE name='b') AND audience='borrower'),
 'c1500000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='b')::TEXT || '/p.jpg','QR15','esewa','1.5.0')$$,
 'the Borrower pays');
RESET ROLE;
SELECT pg_temp.as_user('c1500000-0000-0000-0000-000000000004');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.admin_verify_payment((SELECT id FROM ids WHERE name='b'),TRUE,3000)$$,'Sapati verifies it');
RESET ROLE;
SELECT pg_temp.as_user('c1500000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT is(public.send_booking_message((SELECT id FROM ids WHERE name='b'),'Call me on 9812345678')->>'body',
 'Call me on 9812345678','after payment numbers are shown');
SELECT is(public.get_booking_contact((SELECT id FROM ids WHERE name='b'))->>'legal_name','Rita Kumari Shrestha',
 'and each party sees the other''s verified legal name');
RESET ROLE;

-- ---------------------------------------------------------------- reviews: moderation
UPDATE public.bookings SET status='completed' WHERE id=(SELECT id FROM ids WHERE name='b');
INSERT INTO public.reviews(booking_id,reviewer_id,target_user_id,rating,comment,reviewer_role) VALUES
 ((SELECT id FROM ids WHERE name='b'),'c1500000-0000-0000-0000-000000000002','c1500000-0000-0000-0000-000000000001',1,
 'Rude words here','borrower');
SELECT pg_temp.as_user('c1500000-0000-0000-0000-000000000004');
SET LOCAL ROLE authenticated;
SELECT is(jsonb_array_length(public.admin_list_reviews()),1,'the admin lists reviews');
SELECT throws_ok($$SELECT public.admin_hide_review((public.admin_list_reviews()->0->>'id')::UUID,TRUE,NULL)$$,'P0001',
 'REASON_REQUIRED','hiding needs a reason');
SELECT is(public.admin_hide_review((public.admin_list_reviews()->0->>'id')::UUID,TRUE,'Abusive language')->>'hidden','true',
 'the admin hides the review');
SELECT throws_ok($$SELECT public.admin_hide_review((public.admin_list_reviews()->0->>'id')::UUID,TRUE,'again')$$,'P0001',
 'INVALID_STATE','hiding twice is refused');
RESET ROLE;
SELECT pg_temp.as_user('c1500000-0000-0000-0000-000000000003');
SET LOCAL ROLE authenticated;
SELECT is((public.get_user_rating('c1500000-0000-0000-0000-000000000001')->>'count')::INTEGER,0,
 'a hidden review leaves the rating');
SELECT is((public.get_item_reviews('d1500000-0000-0000-0000-000000000001')->>'count')::INTEGER,0,'and the listing reviews');
SELECT throws_ok($$SELECT public.admin_hide_review((SELECT id FROM public.reviews LIMIT 1),FALSE)$$,'P0001','NOT_ADMIN',
 'only admins moderate');
RESET ROLE;
SELECT ok(EXISTS (SELECT 1 FROM public.notifications WHERE user_id='c1500000-0000-0000-0000-000000000002'
 AND event='review_hidden'),'the reviewer is told');
SELECT pg_temp.as_user('c1500000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT is(public.send_booking_message((SELECT id FROM ids WHERE name='b'),'Thanks!')->>'body','Thanks!',
 'chat stays open after completion');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;

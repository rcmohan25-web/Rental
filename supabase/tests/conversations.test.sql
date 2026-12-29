-- Peer-to-Peer conversations: who may start, answer and read; terms, blocks, limits, reports, notifications, a switch
-- back and a deleted account. Conversations during a switch are tested by tools/sql_standalone/check_mode_switch.py.
-- assertions: 118
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET search_path = public, extensions;
SELECT no_plan();

-- 1 admin, 3 Owner, 4 Renter, 5 stranger, 6 suspended, 7 no ID, 8 busy Renter, 9 second Owner.
INSERT INTO auth.users(id,email,raw_user_meta_data)
 SELECT ('a4900000-0000-0000-0000-00000000000' || n)::UUID, 'talk-' || n || '@test.invalid',
   jsonb_build_object('display_name', (ARRAY['Asha Admin','','Olga Owner','Ravi Renter','Sunil Stranger','Sam Suspended','Nina New','Bikash Busy','Omar Owner'])[n])
 FROM unnest(ARRAY[1,3,4,5,6,7,8,9]) n;
UPDATE public.profiles SET role='admin' WHERE id='a4900000-0000-0000-0000-000000000001';
UPDATE public.profiles SET kyc_status='verified' WHERE id::TEXT LIKE 'a4900000%' AND right(id::TEXT,1) IN ('3','4','5','6','8','9');
UPDATE public.profiles SET status='suspended' WHERE id='a4900000-0000-0000-0000-000000000006';
DELETE FROM public.admin_permissions;
INSERT INTO public.admin_permissions(user_id,permission) VALUES ('a4900000-0000-0000-0000-000000000001','marketplace_mode');
DELETE FROM public.app_settings WHERE key IN ('admin_two_step_required','phone_required');
INSERT INTO public.app_settings(key,value) VALUES ('commission_rate','0.1'),('deposit_rate','0.2'),('min_declared_value','2000'),
 ('min_deposit_amount','0'),('request_expiry_hours','48'),('auto_approve_orders','false'),('return_grace_hours','24')
 ON CONFLICT (key) DO UPDATE SET value=EXCLUDED.value;
INSERT INTO public.terms_documents(title,version,content,status,audience,is_active,published_at)
 SELECT a || ' terms','b4','Prototype terms, not legal advice.','published',a,TRUE,NOW()
 FROM unnest(ARRAY['general','borrower','renter']) a
 WHERE NOT EXISTS (SELECT 1 FROM public.terms_documents t WHERE t.audience = a AND t.is_active);
INSERT INTO storage.objects(bucket_id,name) SELECT 'item-photos','a4900000-0000-0000-0000-00000000000' || n || '/a.jpg' FROM unnest(ARRAY[3,9]) n;
-- Items 1 to 12 belong to Owner 3, item 20 to Owner 9.
INSERT INTO public.items(id,lender_id,title,daily_rate,declared_value,pickup_area,status,category,condition,photo_paths)
 SELECT ('b4900000-0000-0000-0000-0000000000' || lpad(n::TEXT,2,'0'))::UUID, o, 'Tent ' || n,100,2000,'Patan, Lalitpur','active','camping','good',ARRAY[o || '/a.jpg']
 FROM (SELECT n, ('a4900000-0000-0000-0000-00000000000' || CASE WHEN n=20 THEN 9 ELSE 3 END)::UUID AS o
   FROM unnest(ARRAY[1,2,3,4,5,6,7,8,9,10,11,12,20]) n) x;

CREATE FUNCTION pg_temp.u(p_n INTEGER) RETURNS UUID LANGUAGE sql AS $$ SELECT ('a4900000-0000-0000-0000-00000000000' || p_n)::UUID; $$;
CREATE FUNCTION pg_temp.i(p_n INTEGER) RETURNS UUID LANGUAGE sql AS $$ SELECT ('b4900000-0000-0000-0000-0000000000' || lpad(p_n::TEXT,2,'0'))::UUID; $$;
CREATE FUNCTION pg_temp.as_user(p_n INTEGER) RETURNS VOID LANGUAGE sql AS $$
    SELECT set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(p_n), 'role', 'authenticated')::TEXT, TRUE); $$;
CREATE FUNCTION pg_temp.terms() RETURNS UUID LANGUAGE sql SECURITY DEFINER AS $$
    SELECT id FROM public.terms_documents WHERE audience='peer_to_peer' AND is_active; $$;
CREATE FUNCTION pg_temp.talk() RETURNS UUID LANGUAGE sql SECURITY DEFINER AS $$
    SELECT id FROM public.conversations WHERE item_id=pg_temp.i(1) AND renter_id=pg_temp.u(4); $$;
CREATE FUNCTION pg_temp.go(p_mode TEXT) RETURNS VOID LANGUAGE plpgsql AS $$
BEGIN
    PERFORM pg_temp.as_user(1);
    PERFORM public.admin_set_marketplace_mode(p_mode,(public.admin_get_marketplace_config()->>'version')::BIGINT,'Test switch');
END; $$;
CREATE FUNCTION pg_temp.rows_of_money() RETURNS BIGINT LANGUAGE sql SECURITY DEFINER AS $$
    SELECT (SELECT count(*) FROM public.bookings) + (SELECT count(*) FROM public.booking_payments)
      + (SELECT count(*) FROM public.ledger_entries) + (SELECT count(*) FROM public.payment_intents); $$;
GRANT EXECUTE ON FUNCTION pg_temp.u(INTEGER), pg_temp.i(INTEGER), pg_temp.terms(), pg_temp.talk() TO authenticated;
CREATE TEMP TABLE before AS SELECT pg_temp.rows_of_money() AS n;

-- ---------------------------------------------------------------- closed doors
SELECT is((SELECT count(*)::INTEGER FROM unnest(ARRAY['get_peer_terms()','start_conversation(uuid,text,uuid,text,uuid)',
 'send_conversation_message(uuid,text,uuid,uuid,text)','list_my_conversations(timestamptz,integer)',
 'list_conversation_messages(uuid,timestamptz,integer)','mark_conversation_read(uuid)','set_user_block(uuid,boolean)','list_my_blocks()']) f
 WHERE has_function_privilege('anon','public.' || f,'EXECUTE') OR NOT has_function_privilege('authenticated','public.' || f,'EXECUTE')),0,
 'every function needs a signed-in user');
SELECT ok(NOT has_table_privilege('anon','public.conversations','SELECT'),'signed out: no conversation');
SELECT ok(NOT has_table_privilege('authenticated','public.conversations','INSERT,UPDATE,DELETE'),'nobody writes conversations directly');
SELECT ok(NOT has_table_privilege('authenticated','public.user_blocks','SELECT,INSERT,UPDATE,DELETE'),'nor reads or writes blocks');
SELECT ok(NOT has_table_privilege('authenticated','public.peer_terms_acceptances','SELECT,INSERT,UPDATE,DELETE'),'nor acceptances');
SELECT is((SELECT count(*)::INTEGER FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='rental_private'
 AND p.proname IN ('is_blocked','first_name','peer_terms_needed','accept_peer_terms','lock_peer_sender','sent_peer_message','add_peer_message')
 AND has_function_privilege('authenticated',p.oid,'EXECUTE')),0,'the helpers are private');

-- ---------------------------------------------------------------- Managed Rental is active: nothing can start
SELECT pg_temp.as_user(4);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.get_peer_terms()$$,'P0001','TERMS_UNAVAILABLE','no Peer-to-Peer terms yet');
SELECT throws_ok($$SELECT public.start_conversation(pg_temp.i(1),'Hello')$$,'P0001','MODE_NOT_ACTIVE','no conversation while Managed Rental is active');
RESET ROLE;
SELECT pg_temp.as_user(1);
SELECT lives_ok($$SELECT public.admin_publish_terms('peer_to_peer','Prototype Peer-to-Peer terms.')$$,'an admin publishes the terms');
SELECT lives_ok($$SELECT pg_temp.go('peer_to_peer')$$,'and switches to Peer-to-Peer');

-- ---------------------------------------------------------------- who may start
CREATE FUNCTION pg_temp.ask(p_item INTEGER, p_body TEXT DEFAULT 'Is it free on Saturday?') RETURNS JSONB LANGUAGE sql AS $$
    SELECT public.start_conversation(pg_temp.i(p_item),p_body,pg_temp.terms(),'2.0.0'); $$;
GRANT EXECUTE ON FUNCTION pg_temp.ask(INTEGER,TEXT) TO authenticated;
SELECT pg_temp.as_user(6);
SELECT throws_ok($$SELECT pg_temp.ask(1)$$,'P0001','ACCOUNT_RESTRICTED','a suspended person cannot start');
SELECT pg_temp.as_user(7);
SELECT throws_ok($$SELECT pg_temp.ask(1)$$,'P0001','KYC_REQUIRED','an ID is needed first');
SELECT pg_temp.as_user(3);
SELECT throws_ok($$SELECT pg_temp.ask(1)$$,'P0001','OWN_ITEM','nobody writes to themselves');
SELECT pg_temp.as_user(4);
SET LOCAL ROLE authenticated;
SELECT is((public.get_peer_terms()->>'accepted')::BOOLEAN,FALSE,'the Renter has not accepted the terms');
SELECT throws_ok($$SELECT public.start_conversation(pg_temp.i(1),'Hello')$$,'P0001','TERMS_NOT_ACCEPTED','the terms come first');
SELECT throws_ok($$SELECT public.start_conversation(pg_temp.i(1),'Hello',gen_random_uuid(),'2.0.0')$$,'P0001','TERMS_VERSION_MISMATCH','and in the published version');
SELECT throws_ok($$SELECT public.start_conversation(pg_temp.i(1),'Hello',pg_temp.terms(),' ')$$,'P0001','INVALID_VALUE','with the app version');
SELECT throws_ok($$SELECT public.start_conversation(gen_random_uuid(),'Hello',pg_temp.terms(),'2.0.0')$$,'P0001','ITEM_UNAVAILABLE','an unknown listing');
SELECT throws_ok($$SELECT pg_temp.ask(1,'  ')$$,'P0001','INVALID_VALUE','an empty message');
SELECT throws_ok($$SELECT pg_temp.ask(1,repeat('x',1001))$$,'P0001','INVALID_VALUE','a message over 1,000 characters');
RESET ROLE;
SELECT is((SELECT count(*)::INTEGER FROM public.conversations),0,'a refused message leaves no empty conversation');
SELECT is((SELECT count(*)::INTEGER FROM public.peer_terms_acceptances),0,'and no acceptance');
UPDATE public.items SET status='paused' WHERE id=pg_temp.i(2);
SELECT throws_ok($$SELECT pg_temp.ask(2)$$,'P0001','ITEM_UNAVAILABLE','a paused listing');
UPDATE public.items SET status='active' WHERE id=pg_temp.i(2);
INSERT INTO public.app_settings(key,value) VALUES ('phone_required','true');
SELECT throws_ok($$SELECT pg_temp.ask(1)$$,'P0001','PHONE_REQUIRED','a phone number is needed when the setting says so');
UPDATE public.app_settings SET value='false' WHERE key='phone_required';

-- ---------------------------------------------------------------- the first message
SET LOCAL ROLE authenticated;
CREATE TEMP TABLE first_message AS SELECT public.start_conversation(pg_temp.i(1),'  Free on Saturday? Call 9812345678  ',
 pg_temp.terms(),'2.0.0','aaaaaaaa-4949-4949-8949-494949494949') AS j;
SELECT is((SELECT j->'message'->>'body' FROM first_message),'Free on Saturday? Call 9812345678','the message is stored, and the phone number is not hidden');
SELECT is((SELECT (j->'message'->>'masked')::BOOLEAN FROM first_message),FALSE,'and says so');
SELECT is(public.start_conversation(pg_temp.i(1),'Free on Saturday? Call 9812345678',NULL,NULL,'aaaaaaaa-4949-4949-8949-494949494949'),
 (SELECT j FROM first_message),'a retry with the same client id sends once');
SELECT throws_ok($$SELECT public.start_conversation(pg_temp.i(2),'Hello',NULL,NULL,'aaaaaaaa-4949-4949-8949-494949494949')$$,'P0001','INVALID_VALUE',
 'the same client id for another listing is refused');
SELECT is((public.get_peer_terms()->>'accepted')::BOOLEAN,TRUE,'the terms count as accepted');
SELECT is(public.start_conversation(pg_temp.i(1),'Also Sunday?')->>'conversation_id',(SELECT j->>'conversation_id' FROM first_message),
 'a second message about the listing continues the conversation, without a new tick');
SELECT throws_ok($$INSERT INTO public.conversations(item_id,owner_id,renter_id,marketplace_config_version) VALUES (pg_temp.i(3),pg_temp.u(3),pg_temp.u(4),1)$$,
 '42501',NULL,'no direct writes');
RESET ROLE;
SELECT is((SELECT marketplace_mode || ' ' || (marketplace_config_version = (SELECT version FROM public.marketplace_config))::TEXT FROM public.conversations),
 'peer_to_peer true','the conversation stores mode and version');
SELECT is((SELECT app_version FROM public.peer_terms_acceptances WHERE user_id=pg_temp.u(4)),'2.0.0','one acceptance is recorded');
SELECT throws_ok($$UPDATE public.conversations SET marketplace_config_version=99$$,'P0001','SNAPSHOT_IMMUTABLE','the version never changes');
SELECT throws_ok($$UPDATE public.conversations SET renter_id=pg_temp.u(5)$$,'P0001','SNAPSHOT_IMMUTABLE','nor do the people');
SELECT throws_ok($$DELETE FROM public.peer_terms_acceptances$$,'P0001','TERMS_IMMUTABLE','an acceptance stays');
SELECT throws_ok($$INSERT INTO public.booking_messages(sender_id,body) VALUES (pg_temp.u(4),'nowhere')$$,'23514',NULL,'a message belongs somewhere');
SELECT is((SELECT count(*)::INTEGER FROM public.notifications WHERE user_id=pg_temp.u(3) AND event='conversation_message'),1,
 'the Owner gets one notification for two unread messages');

-- ---------------------------------------------------------------- the Owner
SELECT pg_temp.as_user(3);
SET LOCAL ROLE authenticated;
SELECT is((SELECT count(*)::INTEGER FROM public.booking_messages),2,'the Owner reads both messages (also live)');
SELECT is((SELECT jsonb_build_object('n',jsonb_array_length(l),'t',l->0->>'item_title','o',l->0->'i_am_owner','f',l->0->>'other_first_name',
 'u',l->0->'unread','b',l->0->'last_message'->>'body','p',l->0->>'item_photo_path') FROM (SELECT public.list_my_conversations() AS l) x),
 jsonb_build_object('n',1,'t','Tent 1','o',TRUE,'f','Ravi','u',2,'b','Also Sunday?','p',pg_temp.u(3) || '/a.jpg'),
 'the list shows listing, first name, last message and unread count');
SELECT is((SELECT jsonb_build_object('n',jsonb_array_length(l->'messages'),'m',l->'masking','s',l->'can_send','t',l->'terms_needed','x',l->'closed','b',l->'blocked_by_me')
 FROM (SELECT public.list_conversation_messages(pg_temp.talk()) AS l) x),
 '{"n":2,"m":false,"s":true,"t":true,"x":false,"b":false}'::JSONB,'the Owner may answer after accepting the terms');
SELECT is((SELECT jsonb_build_object('t',c->'total','c',c->'conversations_total','b',c->'by_booking','k',c->'by_conversation'->(pg_temp.talk()::TEXT))
 FROM (SELECT public.count_unread_messages() AS c) x),'{"t":0,"c":2,"b":{},"k":2}'::JSONB,'unread conversations are counted apart from bookings');
SELECT is((SELECT jsonb_build_object('c',n->>'conversation_id','b',n->>'booking_id','r',n->>'role','t',n->>'item_title') FROM
 (SELECT n FROM jsonb_array_elements(public.list_my_notifications()) n WHERE n->>'event'='conversation_message') x),
 jsonb_build_object('c',pg_temp.talk(),'b',NULL,'r','renter','t','Tent 1'),'the notification names conversation, side and listing');
SELECT throws_ok($$SELECT public.send_conversation_message(pg_temp.talk(),'Yes')$$,'P0001','TERMS_NOT_ACCEPTED','the Owner accepts the terms with the first answer');
SELECT is(public.send_conversation_message(pg_temp.talk(),'Yes, it is free.',NULL,pg_temp.terms(),'2.0.0')->>'body','Yes, it is free.','and answers');
SELECT is((SELECT array_agg(public.mark_conversation_read(pg_temp.talk())::TEXT)),ARRAY['2'],'reading marks both messages');
SELECT is((public.count_unread_messages()->>'conversations_total')::INTEGER,0,'nothing unread');
RESET ROLE;
SELECT is((SELECT count(*)::INTEGER FROM public.notifications WHERE user_id=pg_temp.u(3) AND event='conversation_message' AND read_at IS NULL),0,'the notification is cleared');
SELECT is((SELECT count(*)::INTEGER FROM public.notifications WHERE user_id=pg_temp.u(4) AND event='conversation_message'),1,'the Renter is told about the answer');

-- ---------------------------------------------------------------- strangers, suspended people, admins
SELECT pg_temp.as_user(5);
SET LOCAL ROLE authenticated;
SELECT is((SELECT count(*)::INTEGER FROM public.conversations),0,'a stranger sees no conversation');
SELECT is((SELECT count(*)::INTEGER FROM public.booking_messages),0,'and no message');
SELECT is(public.list_my_conversations(),'[]'::JSONB,'an empty list');
SELECT throws_ok($$SELECT public.list_conversation_messages(pg_temp.talk())$$,'P0001','NOT_ALLOWED','a stranger cannot open it');
SELECT throws_ok($$SELECT public.list_conversation_messages(gen_random_uuid())$$,'P0001','NOT_ALLOWED','an unknown one looks the same');
SELECT throws_ok($$SELECT public.send_conversation_message(pg_temp.talk(),'Hi',NULL,pg_temp.terms(),'2.0.0')$$,'P0001','NOT_ALLOWED','nor write into it');
SELECT throws_ok($$SELECT public.mark_conversation_read(pg_temp.talk())$$,'P0001','NOT_ALLOWED','nor mark it read');
SELECT throws_ok($$SELECT public.report_booking_message((SELECT (j->'message'->>'id')::UUID FROM first_message),'spam')$$,'P0001','NOT_ALLOWED','nor report it');
SELECT throws_ok($$SELECT public.set_user_block(pg_temp.u(4),TRUE)$$,'P0001','NOT_ALLOWED','nor block somebody unknown');
RESET ROLE;
UPDATE public.profiles SET status='suspended' WHERE id=pg_temp.u(4);
SELECT pg_temp.as_user(4);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.send_conversation_message(pg_temp.talk(),'Hello?')$$,'P0001','ACCOUNT_RESTRICTED','a suspended person cannot answer');
SELECT is((public.list_conversation_messages(pg_temp.talk())->>'can_send')::BOOLEAN,FALSE,'but can still read');
RESET ROLE;
UPDATE public.profiles SET status='active' WHERE id=pg_temp.u(4);
SELECT pg_temp.as_user(1);
SET LOCAL ROLE authenticated;
SELECT is((SELECT jsonb_build_object('n',jsonb_array_length(l->'messages'),'s',l->'can_send','o',l->'other_user_id') FROM (SELECT public.list_conversation_messages(pg_temp.talk()) AS l) x),
 '{"n":3,"s":false,"o":null}'::JSONB,'an admin reads it for a report, and cannot write');
SELECT throws_ok($$SELECT public.send_conversation_message(pg_temp.talk(),'Hi',NULL,pg_temp.terms(),'2.0.0')$$,'P0001','NOT_ALLOWED','as the server says too');
RESET ROLE;

-- ---------------------------------------------------------------- reports and moderation
SELECT pg_temp.as_user(3);
SET LOCAL ROLE authenticated;
SELECT is(public.report_booking_message((SELECT (j->'message'->>'id')::UUID FROM first_message),'Rude message')->>'status','open','the Owner reports a message');
SELECT throws_ok($$SELECT public.report_booking_message((SELECT (j->'message'->>'id')::UUID FROM first_message),'Again')$$,'P0001','ALREADY_REPORTED','once');
SELECT is(public.submit_report(NULL,pg_temp.u(4),'Asked for money first')->>'status','open','and the person');
RESET ROLE;
SELECT is((SELECT conversation_id FROM public.notifications WHERE user_id=pg_temp.u(1) AND event='message_reported'),pg_temp.talk(),'admins are told which conversation');
SELECT pg_temp.as_user(1);
SET LOCAL ROLE authenticated;
SELECT is((SELECT jsonb_build_object('c',r->>'conversation_id','b',r->>'booking_id','t',r->>'item_title','s',r->>'sender_name') FROM (SELECT public.admin_list_message_reports()->0 AS r) x),
 jsonb_build_object('c',pg_temp.talk(),'b',NULL,'t','Tent 1','s','Ravi Renter'),'the admin sees the reported message');
SELECT is(public.admin_resolve_message_report((public.admin_list_message_reports()->0->>'id')::UUID,'actioned','Removed',TRUE)->>'message_hidden','true','and removes it');
RESET ROLE;
SELECT pg_temp.as_user(3);
SELECT is(public.list_conversation_messages(pg_temp.talk())->'messages'->0->>'body','Removed by Sapati','the text is gone for both');

-- ---------------------------------------------------------------- push
INSERT INTO public.device_tokens(token,user_id,platform) VALUES (repeat('t',40),pg_temp.u(4),'android');
SELECT pg_temp.as_user(4);
SELECT public.mark_conversation_read(pg_temp.talk());
SELECT pg_temp.as_user(3);
SELECT lives_ok($$SELECT public.send_conversation_message(pg_temp.talk(),'Come at 10.')$$,'the next answer needs no terms');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',TRUE);
SELECT is((SELECT jsonb_build_object('c',d->>'conversation_id','b',d->>'booking_id','r',d->>'role','t',d->>'item_title') FROM jsonb_array_elements(public.service_claim_deliveries()) d
 WHERE d->>'event'='conversation_message' AND d->>'channel'='push'),jsonb_build_object('c',pg_temp.talk(),'b',NULL,'r','borrower','t','Tent 1'),'the push knows conversation and side');
SELECT ok('conversation_message' = ANY (rental_private.notification_events()),'it can be muted');

-- ---------------------------------------------------------------- blocking
SELECT pg_temp.as_user(4);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.set_user_block(pg_temp.u(4),TRUE)$$,'P0001','INVALID_VALUE','nobody blocks themselves');
SELECT is(public.set_user_block(pg_temp.u(3),TRUE),'{"blocked":true}'::JSONB,'the Renter blocks the Owner');
SELECT is(public.set_user_block(pg_temp.u(3),TRUE),'{"blocked":true}'::JSONB,'twice is fine');
SELECT is((SELECT (b->0->>'first_name') || jsonb_array_length(b) FROM (SELECT public.list_my_blocks() AS b) x),'Olga1','and sees the block');
SELECT is((SELECT (l->>'blocked_by_me') || (l->>'can_send') FROM (SELECT public.list_conversation_messages(pg_temp.talk()) AS l) x),'truefalse','also in the conversation');
SELECT throws_ok($$SELECT public.send_conversation_message(pg_temp.talk(),'One more')$$,'P0001','USER_BLOCKED','the one who blocked cannot write');
SELECT throws_ok($$SELECT public.start_conversation(pg_temp.i(2),'Another listing')$$,'P0001','USER_BLOCKED','nor start about another listing');
SELECT throws_ok($$SELECT public.start_conversation(pg_temp.i(1),'Same listing')$$,'P0001','USER_BLOCKED','nor continue through the listing');
RESET ROLE;
SELECT pg_temp.as_user(3);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.send_conversation_message(pg_temp.talk(),'Hello?')$$,'P0001','USER_BLOCKED','the other side gets the same answer');
SELECT is(public.list_my_blocks(),'[]'::JSONB,'and does not see who blocked');
SELECT is((public.set_user_block(pg_temp.u(4),FALSE)->>'blocked'),'false','unblocking somebody else''s block');
RESET ROLE;
SELECT ok(rental_private.is_blocked(pg_temp.u(3),pg_temp.u(4)),'does not lift it');

-- ---------------------------------------------------------------- back to Managed Rental, with the block and with the conversation
SELECT pg_temp.go('managed_rental');
SELECT pg_temp.as_user(4);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.create_booking_request(pg_temp.i(1),CURRENT_DATE+5,CURRENT_DATE+6)$$,'P0001','ITEM_UNAVAILABLE','a block stops a booking request, without saying so');
SELECT is(public.set_user_block(pg_temp.u(3),FALSE),'{"blocked":false}'::JSONB,'the Renter lifts the block');
SELECT lives_ok($$SELECT public.send_conversation_message(pg_temp.talk(),'Still there?')$$,'an open conversation continues');
SELECT lives_ok($$SELECT public.start_conversation(pg_temp.i(1),'From the listing')$$,'also when opened from the listing');
SELECT throws_ok($$SELECT public.start_conversation(pg_temp.i(2),'New')$$,'P0001','MODE_NOT_ACTIVE','a new one cannot start');
RESET ROLE;
SELECT is(pg_temp.rows_of_money(),(SELECT n FROM before),'no booking, payment or ledger entry was made by all this');
SELECT pg_temp.as_user(4);
SET LOCAL ROLE authenticated;
CREATE TEMP TABLE booked AS SELECT (public.create_booking_request(pg_temp.i(1),CURRENT_DATE+5,CURRENT_DATE+6)->>'id')::UUID AS id;
SELECT ok((SELECT id FROM booked) IS NOT NULL,'without the block the request works');
SELECT is(public.set_user_block(pg_temp.u(3),TRUE)->>'blocked','true','a block after the request');
SELECT is(public.send_booking_message((SELECT id FROM booked),'Call 9812345678')->>'body','Call [number hidden]','leaves the booking chat open and masked');
SELECT is(public.set_user_block(pg_temp.u(3),FALSE)->>'blocked','false','and is lifted again');
RESET ROLE;

-- ---------------------------------------------------------------- limits
SELECT pg_temp.go('peer_to_peer');
SELECT pg_temp.as_user(8);
SET LOCAL ROLE authenticated;
SELECT lives_ok(format($$SELECT pg_temp.ask(%s)$$,n),'conversation ' || n || ' of 10') FROM generate_series(1,10) n;
SELECT throws_ok($$SELECT pg_temp.ask(11)$$,'P0001','RATE_LIMITED','the eleventh in a day is refused');
SELECT lives_ok($$SELECT pg_temp.ask(1,'Message ' || n) FROM generate_series(11,20) n$$,'twenty messages in a minute');
SELECT throws_ok($$SELECT pg_temp.ask(2,'One too many')$$,'P0001','RATE_LIMITED','the next is refused, also in another conversation');
SELECT is((SELECT jsonb_array_length(public.list_my_conversations(NULL,4)) || ' ' || jsonb_array_length(public.list_my_conversations((public.list_my_conversations(NULL,4)->3->>'last_message_at')::TIMESTAMPTZ,20))),
 '4 6','the list comes in pages');
RESET ROLE;

-- ---------------------------------------------------------------- new terms, and a deleted account
SELECT pg_temp.as_user(1);
SELECT public.admin_publish_terms('peer_to_peer','Second version.');
SELECT pg_temp.as_user(4);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.send_conversation_message(pg_temp.talk(),'Hi again')$$,'P0001','TERMS_NOT_ACCEPTED','a new version is accepted again');
SELECT lives_ok($$SELECT public.send_conversation_message(pg_temp.talk(),'Hi again',NULL,pg_temp.terms(),'2.0.1')$$,'then writing works');
SELECT is(public.cancel_booking((SELECT id FROM booked))->>'status','cancelled','the Renter cancels the booking');
SELECT lives_ok($$SELECT public.set_user_block(pg_temp.u(3),TRUE)$$,'a block');
SELECT is((public.request_account_deletion()->>'ok')::BOOLEAN,TRUE,'and deletes the account');
RESET ROLE;
SELECT is((SELECT closed_reason FROM public.conversations WHERE id=pg_temp.talk()),'account_deleted','the conversation is closed');
SELECT is((SELECT count(*)::INTEGER FROM public.user_blocks),0,'the block is removed');
SELECT is((SELECT count(*)::INTEGER FROM public.peer_terms_acceptances WHERE user_id=pg_temp.u(4)),2,'the acceptances stay as a record');
SELECT pg_temp.as_user(3);
SET LOCAL ROLE authenticated;
SELECT is((SELECT (l->>'closed') || (l->>'can_send') || (l->>'other_first_name') FROM (SELECT public.list_conversation_messages(pg_temp.talk()) AS l) x),'truefalseDeleted',
 'the Owner can read it, not write');
SELECT throws_ok($$SELECT public.send_conversation_message(pg_temp.talk(),'Hello?',NULL,pg_temp.terms(),'2.0.0')$$,'P0001','INVALID_STATE','as the server says too');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;

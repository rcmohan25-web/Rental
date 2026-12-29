-- Marketplace mode: who may read and switch it, versions, history, the check on new requests, and one booking that goes
-- through the whole Managed Rental workflow while the mode is switched after every step.
-- Requests that run during a switch are tested by tools/sql_standalone/check_mode_switch.py (needs several connections).
-- assertions: 70
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET search_path = public, extensions;
SELECT no_plan();

-- 1 admin with the permission, 2 admin without, 3 Owner, 4 Renter, 5 suspended admin with the permission.
INSERT INTO auth.users(id,email,raw_user_meta_data)
 SELECT ('a2900000-0000-0000-0000-00000000000' || n)::UUID, 'mode-' || n || '@test.invalid',
   jsonb_build_object('display_name', (ARRAY['Asha Admin','Bina Admin','Olga Owner','Ravi Renter','Sam Suspended'])[n])
 FROM generate_series(1,5) n;
UPDATE public.profiles SET role='admin' WHERE id IN ('a2900000-0000-0000-0000-000000000001',
 'a2900000-0000-0000-0000-000000000002','a2900000-0000-0000-0000-000000000005');
UPDATE public.profiles SET status='suspended' WHERE id='a2900000-0000-0000-0000-000000000005';
UPDATE public.profiles SET kyc_status='verified' WHERE id IN ('a2900000-0000-0000-0000-000000000003','a2900000-0000-0000-0000-000000000004');
DELETE FROM public.admin_permissions;
INSERT INTO public.admin_permissions(user_id,permission) VALUES
 ('a2900000-0000-0000-0000-000000000001','marketplace_mode'),('a2900000-0000-0000-0000-000000000005','marketplace_mode');
DELETE FROM public.app_settings WHERE key IN ('admin_two_step_required','phone_required');
INSERT INTO public.app_settings(key,value) VALUES ('commission_rate','0.1'),('deposit_rate','0.2'),('min_declared_value','2000'),
 ('min_deposit_amount','0'),('request_expiry_hours','48'),('auto_approve_orders','false'),('return_grace_hours','24'),
 ('delivery_address_required','false')
 ON CONFLICT (key) DO UPDATE SET value=EXCLUDED.value;
INSERT INTO public.terms_documents(title,version,content,status,audience,is_active,published_at)
 SELECT a || ' terms','b3','Prototype terms, not legal advice.','published',a,TRUE,NOW()
 FROM unnest(ARRAY['general','borrower','renter']) a
 WHERE NOT EXISTS (SELECT 1 FROM public.terms_documents t WHERE t.audience = a AND t.is_active);
INSERT INTO storage.objects(bucket_id,name) VALUES ('item-photos','a2900000-0000-0000-0000-000000000003/a.jpg');
INSERT INTO public.items(id,lender_id,title,daily_rate,declared_value,pickup_area,status,category,condition,photo_paths)
 VALUES ('b2900000-0000-0000-0000-000000000001','a2900000-0000-0000-0000-000000000003','Tent',100,2000,'Patan, Lalitpur','active',
 'camping','good',ARRAY['a2900000-0000-0000-0000-000000000003/a.jpg']);

CREATE FUNCTION pg_temp.as_user(p_n INTEGER) RETURNS VOID LANGUAGE sql AS $$
    SELECT set_config('request.jwt.claims', jsonb_build_object(
        'sub', 'a2900000-0000-0000-0000-00000000000' || p_n, 'role', 'authenticated')::TEXT, TRUE); $$;
CREATE FUNCTION pg_temp.v() RETURNS BIGINT LANGUAGE sql SECURITY DEFINER AS $$ SELECT version FROM public.marketplace_config; $$;
CREATE FUNCTION pg_temp.mode() RETURNS TEXT LANGUAGE sql SECURITY DEFINER AS $$ SELECT active_mode FROM public.marketplace_config; $$;
CREATE FUNCTION pg_temp.rc(p_key TEXT) RETURNS JSONB LANGUAGE sql AS $$
    SELECT c FROM jsonb_array_elements(rental_private.release_checks()->'checks') c WHERE c->>'key'=p_key; $$;
-- Switches to the other mode as admin 1, keeping whoever was signed in.
CREATE FUNCTION pg_temp.flip() RETURNS TEXT LANGUAGE plpgsql AS $$
DECLARE v_claims TEXT := current_setting('request.jwt.claims', TRUE); v_mode TEXT;
BEGIN
    PERFORM pg_temp.as_user(1);
    v_mode := public.admin_set_marketplace_mode(CASE pg_temp.mode() WHEN 'managed_rental' THEN 'peer_to_peer'
        ELSE 'managed_rental' END, pg_temp.v(), 'Test switch')->>'active_mode';
    PERFORM set_config('request.jwt.claims', v_claims, TRUE);
    RETURN v_mode;
END; $$;
GRANT EXECUTE ON FUNCTION pg_temp.v(), pg_temp.mode() TO authenticated;

-- ---------------------------------------------------------------- closed doors
SELECT ok(NOT has_function_privilege('anon','public.get_marketplace_config()','EXECUTE'),'signed out: cannot read the mode');
SELECT ok(NOT has_function_privilege('anon','public.admin_get_marketplace_config()','EXECUTE'),'nor the admin page');
SELECT ok(NOT has_function_privilege('anon','public.admin_set_marketplace_mode(text,bigint,text)','EXECUTE'),'nor switch it');
SELECT ok(NOT has_function_privilege('authenticated','rental_private.require_marketplace_mode(text)','EXECUTE'),'the lock helper is private');
SELECT ok(NOT has_table_privilege('authenticated','public.marketplace_config','SELECT,INSERT,UPDATE,DELETE'),'nobody touches the configuration directly');
SELECT ok(NOT has_table_privilege('authenticated','public.admin_permissions','SELECT,INSERT,UPDATE,DELETE'),'nor the permissions');
SELECT throws_ok($$INSERT INTO public.marketplace_config(id,active_mode,version) VALUES(2,'peer_to_peer',1)$$,'23514',NULL,'there is only one row');

-- ---------------------------------------------------------------- a normal user
SELECT pg_temp.as_user(4);
SET LOCAL ROLE authenticated;
SELECT is(public.get_marketplace_config(),jsonb_build_object('active_mode','managed_rental','version',pg_temp.v()),'a user reads the mode and its version, nothing else');
SELECT throws_ok($$SELECT public.admin_get_marketplace_config()$$,'P0001','NOT_ADMIN','a user cannot open the admin page');
SELECT throws_ok($$SELECT public.admin_set_marketplace_mode('peer_to_peer',pg_temp.v(),'Because')$$,'P0001','NOT_ADMIN','a user cannot switch');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"authenticated"}',TRUE);
SELECT throws_ok($$SELECT public.get_marketplace_config()$$,'P0001','NOT_AUTHENTICATED','no user, no mode');

-- ---------------------------------------------------------------- admins
SELECT pg_temp.as_user(5);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.admin_set_marketplace_mode('peer_to_peer',pg_temp.v(),'Because')$$,'P0001','NOT_ADMIN','a suspended admin cannot switch');
RESET ROLE;
SELECT pg_temp.as_user(2);
SET LOCAL ROLE authenticated;
SELECT is((public.admin_get_marketplace_config()->>'can_change')::BOOLEAN,FALSE,'an admin without the permission may look');
SELECT throws_ok($$SELECT public.admin_set_marketplace_mode('peer_to_peer',pg_temp.v(),'Because')$$,'P0001','PERMISSION_REQUIRED','but not switch');
SELECT throws_ok($$SELECT public.admin_update_setting('active_mode','"peer_to_peer"')$$,'P0001',NULL,'nor go around it through the settings');
RESET ROLE;
SELECT is(pg_temp.mode(),'managed_rental','the mode did not move');

-- Written past the settings trigger, which wants an admin with an authenticator app.
SET LOCAL session_replication_role = replica;
INSERT INTO public.app_settings(key,value) VALUES('admin_two_step_required','true') ON CONFLICT(key) DO UPDATE SET value='true';
SET LOCAL session_replication_role = origin;
SELECT pg_temp.as_user(1);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.admin_set_marketplace_mode('peer_to_peer',pg_temp.v(),'Because')$$,'P0001','NOT_ADMIN','an admin who owes the second step cannot switch');
RESET ROLE;
DELETE FROM public.app_settings WHERE key='admin_two_step_required';

SET LOCAL ROLE authenticated;
SELECT is((public.admin_get_marketplace_config()->>'can_change')::BOOLEAN,TRUE,'the admin with the permission may switch');
SELECT is(public.admin_get_marketplace_config()->'history','[]'::JSONB,'no switch yet');
SELECT throws_ok($$SELECT public.admin_set_marketplace_mode('barter',pg_temp.v(),'Because')$$,'P0001','INVALID_VALUE','unknown mode');
SELECT throws_ok($$SELECT public.admin_set_marketplace_mode('peer_to_peer',NULL,'Because')$$,'P0001','INVALID_VALUE','the version is needed');
SELECT throws_ok($$SELECT public.admin_set_marketplace_mode('peer_to_peer',pg_temp.v(),'  ')$$,'P0001','REASON_REQUIRED','a reason is needed');
SELECT throws_ok($$SELECT public.admin_set_marketplace_mode('peer_to_peer',pg_temp.v(),repeat('x',501))$$,'P0001','INVALID_VALUE','of at most 500 characters');
SELECT throws_ok($$SELECT public.admin_set_marketplace_mode('managed_rental',pg_temp.v(),'Because')$$,'P0001','INVALID_STATE','this mode is active already');
SELECT throws_ok($$SELECT public.admin_set_marketplace_mode('peer_to_peer',pg_temp.v()+1,'Because')$$,'P0001','STALE_VERSION','another version is refused');
SELECT throws_ok($$SELECT public.admin_set_marketplace_mode('peer_to_peer',pg_temp.v(),'Because')$$,'P0001','TERMS_UNAVAILABLE','no Peer-to-Peer without its terms');
RESET ROLE;
SELECT is(pg_temp.rc('peer_terms')->>'level','warn','Release checks says the terms are missing');
SELECT is(pg_temp.rc('marketplace_mode')->>'level','ok','and that the mode is fine');
SELECT ok(pg_temp.rc('marketplace_mode')->>'detail' LIKE 'Managed Rental is active (version %). 1 admin(s) may switch it.','a suspended admin does not count');

SET LOCAL ROLE authenticated;
SELECT is(public.admin_publish_terms('peer_to_peer','You deal with each other.')->>'version','1','the admin publishes Peer-to-Peer terms');
SELECT is((public.admin_get_marketplace_config()->>'peer_terms_published')::BOOLEAN,TRUE,'the page knows');
RESET ROLE;
SELECT is((SELECT title FROM public.terms_documents WHERE audience='peer_to_peer' AND is_active),'Peer-to-Peer terms','with a readable title');
SELECT is(pg_temp.rc('peer_terms')->>'level','warn','still a warning until the review');
UPDATE public.terms_documents SET reviewed_at=NOW(), reviewed_by='a2900000-0000-0000-0000-000000000001' WHERE audience='peer_to_peer';
SELECT is(pg_temp.rc('peer_terms')->>'level','ok','ok after the review');

-- ---------------------------------------------------------------- the switch, its version and history
CREATE TEMP TABLE start AS SELECT pg_temp.v() AS v;
GRANT SELECT ON start TO authenticated;
SET LOCAL ROLE authenticated;
SELECT is(public.admin_set_marketplace_mode('peer_to_peer',pg_temp.v(),'  Pilot in Patan ')-'updated_at',
 (SELECT jsonb_build_object('active_mode','peer_to_peer','version',v+1) FROM start),'the switch returns the new mode and version');
SELECT throws_ok($$SELECT public.admin_set_marketplace_mode('managed_rental',(SELECT v FROM start),'Late')$$,'P0001','STALE_VERSION','a second admin with the old page is refused');
SELECT is(public.admin_get_marketplace_config()->'history'->0->>'reason','Pilot in Patan','the history shows the reason');
SELECT is((public.admin_get_marketplace_config()->'history'->0) - 'at' - 'version' - 'reason',
 '{"by_name":"Asha Admin","from_mode":"managed_rental","to_mode":"peer_to_peer"}'::JSONB,'who, from and to');
SELECT is(public.admin_get_marketplace_config()->>'updated_by_name','Asha Admin','and who switched last');
RESET ROLE;
SELECT is((SELECT count(*)::INTEGER FROM public.audit_log WHERE action='set_marketplace_mode'),1,'one audit entry; refused tries leave none');
SELECT ok(pg_temp.rc('marketplace_mode')->>'detail' LIKE 'Peer-to-Peer is active%','Release checks names the mode');

-- ---------------------------------------------------------------- new requests
SELECT pg_temp.as_user(4);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.create_booking_request('b2900000-0000-0000-0000-000000000001',CURRENT_DATE+3,CURRENT_DATE+4)$$,'P0001','MODE_NOT_ACTIVE','no rental request in Peer-to-Peer');
SELECT throws_ok($$SELECT public.create_booking_request(gen_random_uuid(),CURRENT_DATE+3,CURRENT_DATE+4)$$,'P0001','MODE_NOT_ACTIVE','the mode comes before every other reason');
RESET ROLE;
SELECT throws_ok($$INSERT INTO public.bookings(item_id,lender_id,borrower_id,start_date,end_date,commission_rate,deposit_rate)
 VALUES('b2900000-0000-0000-0000-000000000001','a2900000-0000-0000-0000-000000000003','a2900000-0000-0000-0000-000000000004',
 CURRENT_DATE+3,CURRENT_DATE+4,0.1,0.2)$$,'P0001','MODE_NOT_ACTIVE','also not on a way around the function');
SELECT is(pg_temp.flip(),'managed_rental','back to Managed Rental');

SELECT pg_temp.as_user(4);
SET LOCAL ROLE authenticated;
CREATE TEMP TABLE b AS SELECT (public.create_booking_request('b2900000-0000-0000-0000-000000000001',CURRENT_DATE+3,CURRENT_DATE+4,
 'e2900000-0000-0000-0000-000000000001')->>'id')::UUID AS id;
SELECT is((SELECT ARRAY[marketplace_mode,marketplace_config_version::TEXT] FROM public.bookings WHERE id=(SELECT id FROM b)),
 ARRAY['managed_rental',pg_temp.v()::TEXT],'the booking stores mode and version, and its Renter can read them');
RESET ROLE;
CREATE TEMP TABLE born AS SELECT marketplace_config_version AS v FROM public.bookings WHERE id=(SELECT id FROM b);
SELECT is((SELECT count(*)::INTEGER FROM pg_locks WHERE locktype='advisory' AND objid=624003 AND mode='ShareLock' AND pid=pg_backend_pid()),1,
 'a request holds the shared lock to its end');
SELECT throws_ok($$UPDATE public.bookings SET marketplace_mode='peer_to_peer' WHERE id=(SELECT id FROM b)$$,'P0001','SNAPSHOT_IMMUTABLE','the mode of a booking never changes');
SELECT throws_ok($$UPDATE public.bookings SET marketplace_config_version=99 WHERE id=(SELECT id FROM b)$$,'P0001','SNAPSHOT_IMMUTABLE','nor its version');

-- ---------------------------------------------------------------- one booking, a switch after every step
SELECT is(pg_temp.flip(),'peer_to_peer','switch after the request');
SELECT pg_temp.as_user(4);
SELECT is((public.create_booking_request('b2900000-0000-0000-0000-000000000001',CURRENT_DATE+3,CURRENT_DATE+4,
 'e2900000-0000-0000-0000-000000000001')->>'id')::UUID,(SELECT id FROM b),'the same call again still returns the first booking');
SELECT pg_temp.as_user(1);
SELECT is((public.admin_get_marketplace_config()->>'open_managed_bookings')::INTEGER,
 (SELECT count(*)::INTEGER FROM public.bookings WHERE status NOT IN ('declined','expired','cancelled','completed')),'the page counts running bookings');
SELECT pg_temp.as_user(3);
SELECT is(public.renter_decide_booking((SELECT id FROM b),TRUE,TRUE,(SELECT terms_document_id FROM public.booking_terms
 WHERE booking_id=(SELECT id FROM b) AND audience='renter'),NULL,'test')->>'status','renter_accepted','the Owner accepts in Peer-to-Peer mode');
SELECT is(pg_temp.flip(),'managed_rental','switch after the acceptance');
SELECT pg_temp.as_user(1);
SELECT lives_ok($$SELECT public.admin_approve_order((SELECT id FROM b),TRUE)$$,'the admin approves');
SELECT is(pg_temp.flip(),'peer_to_peer','switch after the approval');
SELECT pg_temp.as_user(4);
INSERT INTO storage.objects(bucket_id,name) SELECT 'payment-proof','a2900000-0000-0000-0000-000000000004/' || id || '/proof.jpg' FROM b;
SELECT lives_ok($$SELECT public.submit_payment_proof((SELECT id FROM b),TRUE,(SELECT terms_document_id FROM public.booking_terms
 WHERE booking_id=(SELECT id FROM b) AND audience='borrower'),'a2900000-0000-0000-0000-000000000004/' || (SELECT id FROM b) || '/proof.jpg',
 'REF-MODE-1','esewa','test')$$,'the Renter pays');
SELECT is(pg_temp.flip(),'managed_rental','switch after the payment');
SELECT pg_temp.as_user(1);
SELECT lives_ok($$SELECT public.admin_verify_payment((SELECT id FROM b),TRUE,600)$$,'the admin verifies it');
SELECT is(pg_temp.flip(),'peer_to_peer','switch after the check');
SELECT pg_temp.as_user(4);
CREATE TEMP TABLE code AS SELECT public.get_handover_code((SELECT id FROM b))->>'code' AS code;
INSERT INTO storage.objects(bucket_id,name) SELECT 'handover','a2900000-0000-0000-0000-000000000003/' || b.id || '/' || f
 FROM b, unnest(ARRAY['item.jpg','face.jpg','id.jpg','return.jpg']) f;
SELECT pg_temp.as_user(3);
SELECT is(public.record_handover((SELECT id FROM b),(SELECT code FROM code),
 ARRAY['a2900000-0000-0000-0000-000000000003/' || (SELECT id FROM b) || '/item.jpg'],'{"checked":true}',
 'a2900000-0000-0000-0000-000000000003/' || (SELECT id FROM b) || '/face.jpg',
 'a2900000-0000-0000-0000-000000000003/' || (SELECT id FROM b) || '/id.jpg')->>'status','handed_over','the Owner hands over with the code');
SELECT is(pg_temp.flip(),'managed_rental','switch after the handover');
SELECT pg_temp.as_user(4);
SELECT lives_ok($$SELECT public.confirm_receipt((SELECT id FROM b),TRUE)$$,'the Renter confirms');
SELECT is(pg_temp.flip(),'peer_to_peer','switch after the receipt');
SELECT pg_temp.as_user(3);
SELECT is(public.record_return((SELECT id FROM b),ARRAY['a2900000-0000-0000-0000-000000000003/' || (SELECT id FROM b) || '/return.jpg'],TRUE)->>'status',
 'returned','the item comes back');
SELECT is(pg_temp.flip(),'managed_rental','switch after the return');
SELECT is(pg_temp.flip(),'peer_to_peer','and again');
SELECT pg_temp.as_user(1);
SELECT is(public.settle_booking((SELECT id FROM b))->>'status','completed','the admin settles in Peer-to-Peer mode');
SELECT is((SELECT jsonb_object_agg(kind,jsonb_build_array(user_id,amount::INTEGER)) FROM public.ledger_entries WHERE booking_id=(SELECT id FROM b)),
 '{"lender_earning":["a2900000-0000-0000-0000-000000000003",180],"deposit_refund":["a2900000-0000-0000-0000-000000000004",400]}'::JSONB,
 'the Owner earns the fee minus commission, the Renter gets the deposit back');
SELECT is((SELECT ARRAY[marketplace_mode,marketplace_config_version::TEXT] FROM public.bookings WHERE id=(SELECT id FROM b)),
 ARRAY['managed_rental',(SELECT v::TEXT FROM born)],'it still carries the mode and version it began with');
SELECT * FROM finish();
ROLLBACK;

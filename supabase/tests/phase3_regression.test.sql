-- Build 0.6 (Phase 3): handover with code and evidence, lockout and reset, receipt, return, damage,
-- settlement, case resolution (dispute, deduct, no deduction, escalate), late return, overdue job,
-- non-return, payout marking, read RPCs and privileges.
-- Prices and rates are test examples, never configuration. "Time travel" (moving a booking's dates into
-- the past) is done as the test owner with triggers paused; the app can never do this.
BEGIN;
-- Build 1.1: the phone gate is tested in build11_reliability.test.sql; older suites run without it.
DELETE FROM public.app_settings WHERE key = 'phone_required';
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET search_path = public, extensions;
SELECT no_plan();
-- Written before Build 1.4: its bookings have no delivery address (Build 1.4 suite checks ADDRESS_REQUIRED).
UPDATE public.app_settings SET value='false' WHERE key='delivery_address_required';

INSERT INTO auth.users(id,email,raw_user_meta_data) VALUES
 ('a6300000-0000-0000-0000-000000000001','p3-admin@test.invalid','{"display_name":"Admin"}'),
 ('a6300000-0000-0000-0000-000000000002','p3-lender@test.invalid','{"display_name":"Lena Lender"}'),
 ('a6300000-0000-0000-0000-000000000003','p3-borrower@test.invalid','{"display_name":"Bikash Borrower"}'),
 ('a6300000-0000-0000-0000-000000000004','p3-other@test.invalid','{"display_name":"Other Person"}');
UPDATE public.profiles SET role='admin' WHERE id='a6300000-0000-0000-0000-000000000001';
UPDATE public.profiles SET kyc_status='verified' WHERE id IN ('a6300000-0000-0000-0000-000000000002','a6300000-0000-0000-0000-000000000003','a6300000-0000-0000-0000-000000000004');
INSERT INTO public.app_settings(key,value) VALUES ('commission_rate','0.1'),('deposit_rate','0.2'),
 ('min_declared_value','2000'),('min_deposit_amount','0'),('request_expiry_hours','48'),('auto_approve_orders','false'),
 ('return_grace_hours','24'),('legal_action_period_days','14')
 ON CONFLICT (key) DO UPDATE SET value=EXCLUDED.value;
INSERT INTO public.terms_documents(title,version,content,status,audience,is_active,published_at)
 SELECT a || ' terms','1','Prototype terms, not legal advice.','published',a,TRUE,NOW()
 FROM unnest(ARRAY['general','borrower','renter']) a
 ON CONFLICT DO NOTHING;
INSERT INTO public.profile_private(user_id,phone,area) VALUES ('a6300000-0000-0000-0000-000000000002','9800000012','lalitpur'),('a6300000-0000-0000-0000-000000000003','9800000013','kathmandu');
INSERT INTO storage.objects(bucket_id,name) VALUES ('item-photos','a6300000-0000-0000-0000-000000000002/p1.jpg'),
 ('item-photos','a6300000-0000-0000-0000-000000000002/p2.jpg'),('item-photos','a6300000-0000-0000-0000-000000000002/p3.jpg');
INSERT INTO public.items(id,lender_id,title,daily_rate,declared_value,pickup_area,status,category,condition,photo_paths) VALUES
 ('b6300000-0000-0000-0000-000000000001','a6300000-0000-0000-0000-000000000002','Tent',100,2000,'Jawalakhel, Lalitpur','active','camping','good',ARRAY['a6300000-0000-0000-0000-000000000002/p1.jpg']),
 ('b6300000-0000-0000-0000-000000000002','a6300000-0000-0000-0000-000000000002','Drill',100,2000,'Patan, Lalitpur','active','tools','good',ARRAY['a6300000-0000-0000-0000-000000000002/p2.jpg']),
 ('b6300000-0000-0000-0000-000000000003','a6300000-0000-0000-0000-000000000002','Guitar',100,2000,'Pulchowk, Lalitpur','active','music','good',ARRAY['a6300000-0000-0000-0000-000000000002/p3.jpg']);

CREATE TEMP TABLE ids(name TEXT PRIMARY KEY, id UUID);
GRANT SELECT ON ids TO authenticated;

-- Fixture helpers (run as the test owner; the RPCs only look at the JWT subject).
CREATE FUNCTION pg_temp.as_user(p UUID) RETURNS VOID LANGUAGE sql AS $$
    SELECT set_config('request.jwt.claims', jsonb_build_object('sub', p, 'role', 'authenticated')::TEXT, TRUE); $$;
CREATE FUNCTION pg_temp.verified_booking(p_item UUID, p_start DATE, p_end DATE) RETURNS UUID LANGUAGE plpgsql AS $$
DECLARE v UUID; v_proof TEXT;
BEGIN
    PERFORM pg_temp.as_user('a6300000-0000-0000-0000-000000000003');
    v := (public.create_booking_request(p_item, p_start, p_end)->>'id')::UUID;
    PERFORM pg_temp.as_user('a6300000-0000-0000-0000-000000000002');
    PERFORM public.renter_decide_booking(v, TRUE, TRUE, (SELECT terms_document_id FROM public.booking_terms
        WHERE booking_id = v AND audience = 'renter'), NULL, 'test');
    PERFORM pg_temp.as_user('a6300000-0000-0000-0000-000000000001');
    PERFORM public.admin_approve_order(v, TRUE);
    PERFORM pg_temp.as_user('a6300000-0000-0000-0000-000000000003');
    v_proof := 'a6300000-0000-0000-0000-000000000003/' || v || '/proof.jpg';
    INSERT INTO storage.objects(bucket_id, name) VALUES ('payment-proof', v_proof);
    PERFORM public.submit_payment_proof(v, TRUE, (SELECT terms_document_id FROM public.booking_terms
        WHERE booking_id = v AND audience = 'borrower'), v_proof, 'REF-' || left(v::TEXT, 8), 'esewa', 'test');
    PERFORM pg_temp.as_user('a6300000-0000-0000-0000-000000000001');
    PERFORM public.admin_verify_payment(v, TRUE, (SELECT (rental_fee + deposit_amount)::INTEGER FROM public.bookings WHERE id = v));
    RETURN v;
END; $$;
CREATE FUNCTION pg_temp.code(p UUID) RETURNS TEXT LANGUAGE plpgsql AS $$
BEGIN
    PERFORM pg_temp.as_user('a6300000-0000-0000-0000-000000000003');
    RETURN public.get_handover_code(p)->>'code';
END; $$;
CREATE FUNCTION pg_temp.wrong(p UUID) RETURNS TEXT LANGUAGE sql AS $$
    SELECT lpad(((pg_temp.code(p)::INTEGER + 1) % 1000000)::TEXT, 6, '0'); $$;
CREATE FUNCTION pg_temp.ev(p UUID, p_names TEXT[]) RETURNS TEXT[] LANGUAGE plpgsql AS $$
DECLARE v_out TEXT[] := '{}'; n TEXT;
BEGIN
    FOREACH n IN ARRAY p_names LOOP
        INSERT INTO storage.objects(bucket_id, name) VALUES ('handover', 'a6300000-0000-0000-0000-000000000002/' || p || '/' || n)
            ON CONFLICT DO NOTHING;
        v_out := v_out || ('a6300000-0000-0000-0000-000000000002/' || p || '/' || n);
    END LOOP;
    RETURN v_out;
END; $$;
CREATE FUNCTION pg_temp.handover(p UUID, p_code TEXT) RETURNS JSONB LANGUAGE plpgsql AS $$
BEGIN
    PERFORM pg_temp.as_user('a6300000-0000-0000-0000-000000000002');
    RETURN public.record_handover(p, p_code, pg_temp.ev(p, ARRAY['item1.jpg','item2.jpg']),
        '{"item_matches_listing":true,"id_matches_name":true}'::JSONB,
        (pg_temp.ev(p, ARRAY['face.jpg']))[1], (pg_temp.ev(p, ARRAY['id.jpg']))[1]);
END; $$;
-- Moves a booking's dates by p_days (test only).
CREATE FUNCTION pg_temp.shift(p UUID, p_days INTEGER) RETURNS VOID LANGUAGE plpgsql AS $$
BEGIN
    SET LOCAL session_replication_role = replica;
    UPDATE public.bookings SET start_date = start_date + p_days, end_date = end_date + p_days WHERE id = p;
    SET LOCAL session_replication_role = origin;
END; $$;

INSERT INTO ids VALUES ('b1', pg_temp.verified_booking('b6300000-0000-0000-0000-000000000001', CURRENT_DATE+3, CURRENT_DATE+4));
SELECT is((SELECT status FROM public.bookings WHERE id=(SELECT id FROM ids WHERE name='b1')),'payment_verified','fixture: booking 1 payment verified');

-- ---------------------------------------------------------------- A. smooth handover, return, settlement
SELECT pg_temp.as_user('a6300000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT is(public.get_handover_check((SELECT id FROM ids WHERE name='b1'))->>'borrower_name','Bikash Borrower','Renter sees the verified full name at handover');
SELECT is((public.get_handover_check((SELECT id FROM ids WHERE name='b1'))->>'attempts_left')::INTEGER,5,'five attempts at the start');
SELECT is(public.get_handover_check((SELECT id FROM ids WHERE name='b1'))->>'borrower_verified','true','Borrower ID shown as verified');
SELECT ok(NOT (public.get_handover_check((SELECT id FROM ids WHERE name='b1')) ? 'code'),'the handover check never contains the code');
RESET ROLE;
SELECT pg_temp.as_user('a6300000-0000-0000-0000-000000000003');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.get_handover_check((SELECT id FROM ids WHERE name='b1'))$$,'P0001','NOT_ALLOWED','the Borrower cannot open the Renter handover check');
SELECT throws_ok($$SELECT public.record_handover((SELECT id FROM ids WHERE name='b1'),'000000',ARRAY['x'],'{"a":true}'::JSONB,'f','i')$$,'P0001','NOT_ALLOWED','only the Renter records the handover');
RESET ROLE;
SELECT pg_temp.as_user('a6300000-0000-0000-0000-000000000002');
SELECT pg_temp.ev((SELECT id FROM ids WHERE name='b1'), ARRAY['item1.jpg','item2.jpg','face.jpg','id.jpg']);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.record_handover((SELECT id FROM ids WHERE name='b1'),'000000',
  ARRAY['a6300000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='b1') || '/item1.jpg'],'{}'::JSONB,
  'a6300000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='b1') || '/face.jpg',
  'a6300000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='b1') || '/id.jpg')$$,'P0001','EVIDENCE_MISSING','an empty checklist is refused');
SELECT throws_ok($$SELECT public.record_handover((SELECT id FROM ids WHERE name='b1'),'000000',
  ARRAY['a6300000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='b1') || '/item1.jpg'],'{"ok":true}'::JSONB,
  'a6300000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='b1') || '/missing-face.jpg',
  'a6300000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='b1') || '/id.jpg')$$,'P0001','EVIDENCE_MISSING','a missing Borrower face photo is refused');
SELECT throws_ok($$SELECT public.record_handover((SELECT id FROM ids WHERE name='b1'),'000000',
  ARRAY['a6300000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='b1') || '/item1.jpg'],'{"ok":true}'::JSONB,
  'a6300000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='b1') || '/id.jpg',
  'a6300000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='b1') || '/id.jpg')$$,'P0001','EVIDENCE_MISSING','the face and the ID photo must be two different photos');
RESET ROLE;
SELECT is((SELECT attempts FROM public.booking_handover_codes WHERE booking_id=(SELECT id FROM ids WHERE name='b1')),0,'refused evidence did not use an attempt');
SELECT is((SELECT pg_temp.handover((SELECT id FROM ids WHERE name='b1'),pg_temp.wrong((SELECT id FROM ids WHERE name='b1')))->>'error'),'CODE_INVALID','a wrong code is reported');
SELECT is((SELECT attempts FROM public.booking_handover_codes WHERE booking_id=(SELECT id FROM ids WHERE name='b1')),1,'the wrong attempt is counted and kept');
SELECT is((SELECT status FROM public.bookings WHERE id=(SELECT id FROM ids WHERE name='b1')),'payment_verified','a wrong code does not hand over');
SELECT is((SELECT pg_temp.handover((SELECT id FROM ids WHERE name='b1'),'12ab56')->>'error'),'CODE_INVALID','a malformed code counts as wrong');
SELECT is((SELECT pg_temp.handover((SELECT id FROM ids WHERE name='b1'),pg_temp.code((SELECT id FROM ids WHERE name='b1')))->>'status'),'handed_over','the right code hands the item over');
SELECT is((SELECT count(*)::INTEGER FROM public.handover_records WHERE booking_id=(SELECT id FROM ids WHERE name='b1') AND stage='pickup' AND borrower_face_path IS NOT NULL AND borrower_id_photo_path IS NOT NULL),1,'pickup evidence with face and ID photo recorded');
SELECT ok((SELECT used_at IS NOT NULL FROM public.booking_handover_codes WHERE booking_id=(SELECT id FROM ids WHERE name='b1')),'the code is single-use');
SELECT pg_temp.as_user('a6300000-0000-0000-0000-000000000003');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.get_handover_code((SELECT id FROM ids WHERE name='b1'))$$,'P0001','INVALID_STATE','the code is gone after the handover');
SELECT lives_ok($$SELECT public.confirm_receipt((SELECT id FROM ids WHERE name='b1'),TRUE)$$,'the Borrower confirms receipt');
SELECT throws_ok($$SELECT public.record_return((SELECT id FROM ids WHERE name='b1'),ARRAY['x'],TRUE)$$,'P0001','NOT_ALLOWED','only the Renter records the return');
RESET ROLE;
SELECT pg_temp.as_user('a6300000-0000-0000-0000-000000000002');
SELECT throws_ok($$SELECT pg_temp.handover((SELECT id FROM ids WHERE name='b1'),pg_temp.code((SELECT id FROM ids WHERE name='b1')))$$,'P0001','INVALID_STATE','a second handover is refused');
SELECT pg_temp.as_user('a6300000-0000-0000-0000-000000000002');
SELECT pg_temp.ev((SELECT id FROM ids WHERE name='b1'), ARRAY['return1.jpg']);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.record_return((SELECT id FROM ids WHERE name='b1'),ARRAY['a6300000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='b1') || '/return1.jpg'],FALSE)$$,'P0001','NOTE_REQUIRED','an issue needs a note');
SELECT is(public.record_return((SELECT id FROM ids WHERE name='b1'),ARRAY['a6300000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='b1') || '/return1.jpg'],TRUE)->>'status','returned','the Renter records a smooth return');
SELECT throws_ok($$SELECT public.settle_booking((SELECT id FROM ids WHERE name='b1'))$$,'P0001','NOT_ADMIN','only an admin settles');
SELECT throws_ok($$SELECT public.admin_list_cases('settle')$$,'P0001','NOT_ADMIN','case queues are admin-only');
RESET ROLE;
SELECT pg_temp.as_user('a6300000-0000-0000-0000-000000000001');
SET LOCAL ROLE authenticated;
SELECT ok(public.admin_list_cases('settle') @> jsonb_build_array(jsonb_build_object('booking',jsonb_build_object('id',(SELECT id FROM ids WHERE name='b1')))),'a smooth return waits in the settle queue');
SELECT ok(NOT public.admin_list_cases('disputes') @> jsonb_build_array(jsonb_build_object('booking',jsonb_build_object('id',(SELECT id FROM ids WHERE name='b1')))),'and not in disputes');
SELECT throws_ok($$SELECT public.admin_list_cases('everything')$$,'P0001','INVALID_VALUE','unknown queue refused');
SELECT is(public.settle_booking((SELECT id FROM ids WHERE name='b1'))->>'already_settled','false','admin settles the booking');
SELECT is(public.settle_booking((SELECT id FROM ids WHERE name='b1'))->>'already_settled','true','settling again is harmless');
RESET ROLE;
SELECT is((SELECT string_agg(kind || ':' || amount::INTEGER || ':' || status, ',' ORDER BY kind) FROM public.ledger_entries WHERE booking_id=(SELECT id FROM ids WHERE name='b1')),'deposit_refund:400:due,lender_earning:180:due','earning and full refund are due');
SELECT pg_temp.as_user('a6300000-0000-0000-0000-000000000003');
SET LOCAL ROLE authenticated;
SELECT is(public.get_booking_settlement((SELECT id FROM ids WHERE name='b1'))->'entries'->0->>'kind','deposit_refund','the Borrower sees only the refund');
SELECT is(jsonb_array_length(public.get_booking_settlement((SELECT id FROM ids WHERE name='b1'))->'entries'),1,'one row for the Borrower');
RESET ROLE;
SELECT pg_temp.as_user('a6300000-0000-0000-0000-000000000004');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.get_booking_settlement((SELECT id FROM ids WHERE name='b1'))$$,'P0001','NOT_ALLOWED','a stranger sees no settlement');
RESET ROLE;
SELECT pg_temp.as_user('a6300000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT is(public.get_booking_settlement((SELECT id FROM ids WHERE name='b1'))->'entries'->0->>'kind','lender_earning','the Renter sees only the earning');
SELECT ok(public.list_my_earnings() @> jsonb_build_array(jsonb_build_object('booking_id',(SELECT id FROM ids WHERE name='b1'),'status','due')),'the earning is listed as due');
SELECT throws_ok($$SELECT public.admin_mark_ledger_paid((SELECT id FROM public.ledger_entries WHERE booking_id=(SELECT id FROM ids WHERE name='b1') AND kind='deposit_refund'),'X')$$,'P0001','NOT_ADMIN','only an admin marks a payout');
SELECT is((SELECT count(*)::INTEGER FROM public.booking_cases),0,'a Renter cannot read case records');
RESET ROLE;
SELECT pg_temp.as_user('a6300000-0000-0000-0000-000000000001');
SET LOCAL ROLE authenticated;
SELECT ok(jsonb_array_length(public.admin_list_ledger('due'))>=2,'admin sees the due rows');
SELECT is(public.admin_list_ledger('due')->0->>'user_name' IS NOT NULL,TRUE,'ledger rows carry the payee name');
SELECT throws_ok($$SELECT public.admin_mark_ledger_paid((SELECT id FROM public.ledger_entries WHERE booking_id=(SELECT id FROM ids WHERE name='b1') AND kind='deposit_refund'),'  ')$$,'P0001','REASON_REQUIRED','a payout needs a reference');
SELECT throws_ok($$SELECT public.admin_mark_ledger_paid((SELECT id FROM public.ledger_entries WHERE booking_id=(SELECT id FROM ids WHERE name='b1') AND kind='deposit_refund'),'ESW-1','someone/else.jpg')$$,'P0001','PROOF_MISSING','a payout proof must be the admin''s own upload');
SELECT is(public.admin_mark_ledger_paid((SELECT id FROM public.ledger_entries WHERE booking_id=(SELECT id FROM ids WHERE name='b1') AND kind='deposit_refund'),'ESW-REFUND-1')->>'status','paid','admin records the refund');
SELECT throws_ok($$SELECT public.admin_mark_ledger_paid((SELECT id FROM public.ledger_entries WHERE booking_id=(SELECT id FROM ids WHERE name='b1') AND kind='deposit_refund'),'ESW-REFUND-2')$$,'P0001','INVALID_STATE','a paid row cannot be paid twice');
RESET ROLE;
SELECT is((SELECT count(*)::INTEGER FROM public.notifications WHERE user_id='a6300000-0000-0000-0000-000000000003' AND event='refund_paid'),1,'the Borrower is told the refund was paid');
SELECT is((SELECT count(*)::INTEGER FROM public.audit_log WHERE action='mark_ledger_paid'),1,'payout marking is audited');

-- ---------------------------------------------------------------- B. lockout and reset, then damage
INSERT INTO ids VALUES ('b2', pg_temp.verified_booking('b6300000-0000-0000-0000-000000000002', CURRENT_DATE+3, CURRENT_DATE+4));
SELECT is((SELECT pg_temp.handover((SELECT id FROM ids WHERE name='b2'),pg_temp.wrong((SELECT id FROM ids WHERE name='b2')))->>'attempts_left')::INTEGER,4,'4 attempts left');
SELECT pg_temp.handover((SELECT id FROM ids WHERE name='b2'),pg_temp.wrong((SELECT id FROM ids WHERE name='b2'))) FROM generate_series(1,3);
SELECT is((SELECT pg_temp.handover((SELECT id FROM ids WHERE name='b2'),pg_temp.wrong((SELECT id FROM ids WHERE name='b2')))->>'error'),'CODE_LOCKED','the fifth wrong code locks');
SELECT ok((SELECT locked_at IS NOT NULL FROM public.booking_handover_codes WHERE booking_id=(SELECT id FROM ids WHERE name='b2')),'the lock is stored');
SELECT ok((SELECT count(*)>0 FROM public.notifications WHERE booking_id=(SELECT id FROM ids WHERE name='b2') AND event='handover_code_locked'),'admins are told about the lock');
SELECT pg_temp.as_user('a6300000-0000-0000-0000-000000000003');
SELECT throws_ok($$SELECT public.get_handover_code((SELECT id FROM ids WHERE name='b2'))$$,'P0001','CODE_LOCKED','the Borrower cannot read a locked code');
SELECT throws_ok($$SELECT pg_temp.handover((SELECT id FROM ids WHERE name='b2'),'000000')$$,'P0001','CODE_LOCKED','even a right code is refused while locked');
SELECT pg_temp.as_user('a6300000-0000-0000-0000-000000000001');
SET LOCAL ROLE authenticated;
SELECT ok(EXISTS(SELECT 1 FROM jsonb_array_elements(public.admin_list_cases('handover')) r WHERE r->'flags' ? 'code_locked'),'the handover queue flags the lock');
SELECT is((public.admin_get_case((SELECT id FROM ids WHERE name='b2'))->'code'->>'attempts')::INTEGER,5,'the case shows five attempts');
SELECT ok(NOT (public.admin_get_case((SELECT id FROM ids WHERE name='b2'))->'code' ? 'code_hash'),'the case never shows the code hash');
SELECT is((public.admin_reset_handover_code((SELECT id FROM ids WHERE name='b2'),'Borrower mistyped')->>'reset_count')::INTEGER,1,'admin resets the code');
RESET ROLE;
SELECT pg_temp.as_user('a6300000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT is((public.get_handover_check((SELECT id FROM ids WHERE name='b2'))->>'attempts_left')::INTEGER,5,'attempts are back to five');
RESET ROLE;
SELECT is((SELECT pg_temp.handover((SELECT id FROM ids WHERE name='b2'),pg_temp.code((SELECT id FROM ids WHERE name='b2')))->>'status'),'handed_over','the new code works');
SELECT pg_temp.as_user('a6300000-0000-0000-0000-000000000003');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.confirm_receipt((SELECT id FROM ids WHERE name='b2'),FALSE)$$,'P0001','NOTE_REQUIRED','a concern needs a note');
SELECT lives_ok($$SELECT public.confirm_receipt((SELECT id FROM ids WHERE name='b2'),FALSE,'Strap was torn at pickup')$$,'the Borrower flags a concern');
RESET ROLE;
SELECT pg_temp.as_user('a6300000-0000-0000-0000-000000000002');
SELECT pg_temp.ev((SELECT id FROM ids WHERE name='b2'), ARRAY['return1.jpg','damage-1.jpg']);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.report_damage((SELECT id FROM ids WHERE name='b2'),'Cracked',ARRAY['a6300000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='b2') || '/damage-1.jpg'],500)$$,'P0001','INVALID_STATE','damage only after the return');
SELECT is(public.record_return((SELECT id FROM ids WHERE name='b2'),ARRAY['a6300000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='b2') || '/return1.jpg'],FALSE,'Chuck is cracked')->>'status','returned','return with an issue');
SELECT lives_ok($$SELECT public.report_damage((SELECT id FROM ids WHERE name='b2'),'Chuck is cracked',ARRAY['a6300000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='b2') || '/damage-1.jpg'],999999)$$,'the Renter reports damage with a claim above the deposit');
SELECT throws_ok($$SELECT public.report_damage((SELECT id FROM ids WHERE name='b2'),'Again',ARRAY['a6300000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='b2') || '/damage-1.jpg'],1)$$,'P0001','INVALID_STATE','one open damage report at a time');
SELECT is(jsonb_array_length(public.get_booking_settlement((SELECT id FROM ids WHERE name='b2'))->'entries'),0,'no ledger before the decision');
RESET ROLE;
SELECT pg_temp.as_user('a6300000-0000-0000-0000-000000000001');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.settle_booking((SELECT id FROM ids WHERE name='b2'))$$,'P0001','OPEN_CASE_EXISTS','a damaged return cannot be settled smoothly');
SELECT ok((SELECT r->'flags' FROM jsonb_array_elements(public.admin_list_cases('disputes')) r WHERE r->'booking'->>'id'=(SELECT id FROM ids WHERE name='b2')::TEXT) @> '["damage_report","return_issue","receipt_concern"]'::JSONB,'the dispute queue shows damage, return issue and receipt concern');
SELECT is(jsonb_array_length(public.admin_get_case((SELECT id FROM ids WHERE name='b2'))->'pickup'->'item_photo_paths'),2,'the case shows the pickup photos');
SELECT is(public.admin_get_case((SELECT id FROM ids WHERE name='b2'))->'receipt'->>'note','Strap was torn at pickup','the case shows the Borrower concern');
SELECT is(jsonb_array_length(public.admin_get_case((SELECT id FROM ids WHERE name='b2'))->'damage'),1,'the case shows the damage report');
SELECT throws_ok($$SELECT public.admin_resolve_case((SELECT id FROM ids WHERE name='b2'),'open_dispute',NULL,'  ')$$,'P0001','NOTE_REQUIRED','every decision needs a note');
SELECT throws_ok($$SELECT public.admin_resolve_case((SELECT id FROM ids WHERE name='b2'),'refund_all',NULL,'x')$$,'P0001','INVALID_VALUE','unknown decision refused');
SELECT is(public.admin_resolve_case((SELECT id FROM ids WHERE name='b2'),'open_dispute',NULL,'Comparing pickup and return photos')->>'status','disputed','admin opens the dispute');
SELECT throws_ok($$SELECT public.admin_resolve_case((SELECT id FROM ids WHERE name='b2'),'escalate',NULL,'Too early')$$,'P0001','INVALID_STATE','escalation waits for the legal action period');
SELECT throws_ok($$SELECT public.admin_resolve_case((SELECT id FROM ids WHERE name='b2'),'deduct',401,'Too much')$$,'P0001','INVALID_VALUE','a deduction cannot exceed the deposit');
SELECT throws_ok($$SELECT public.admin_resolve_case((SELECT id FROM ids WHERE name='b2'),'deduct',NULL,'No amount')$$,'P0001','INVALID_VALUE','a deduction needs an amount');
SELECT is(public.admin_resolve_case((SELECT id FROM ids WHERE name='b2'),'deduct',400,'Whole deposit to the Renter; rest recorded as a claim')->>'status','completed','admin deducts the whole deposit');
SELECT is(public.settle_booking((SELECT id FROM ids WHERE name='b2'))->>'already_settled','true','settle_booking accepts the resolved case');
SELECT throws_ok($$SELECT public.admin_resolve_case((SELECT id FROM ids WHERE name='b2'),'no_deduction',NULL,'Again')$$,'P0001','INVALID_STATE','a closed case cannot be decided again');
RESET ROLE;
SELECT is((SELECT string_agg(kind || ':' || amount::INTEGER || ':' || status || ':' || coalesce(reference,'-'), ',' ORDER BY kind) FROM public.ledger_entries WHERE booking_id=(SELECT id FROM ids WHERE name='b2')),'deposit_refund:0:paid:NOTHING_DUE,lender_earning:580:due:-','the deposit goes to the Renter; nothing to refund');
SELECT is((SELECT recoverable_amount::INTEGER FROM public.booking_cases WHERE booking_id=(SELECT id FROM ids WHERE name='b2')),999599,'the excess claim is recorded for offline recovery');
SELECT is((SELECT status FROM public.damage_reports WHERE booking_id=(SELECT id FROM ids WHERE name='b2')),'resolved','the damage report is resolved');
SELECT pg_temp.as_user('a6300000-0000-0000-0000-000000000003');
SET LOCAL ROLE authenticated;
SELECT is(public.get_booking_settlement((SELECT id FROM ids WHERE name='b2'))->>'decision','deduct','the Borrower sees the decision');
SELECT is((public.get_booking_settlement((SELECT id FROM ids WHERE name='b2'))->>'deduction_amount')::NUMERIC,400::NUMERIC,'and the deducted amount');
SELECT ok(NOT (public.get_booking_settlement((SELECT id FROM ids WHERE name='b2')) ? 'resolution_note'),'but not the internal admin note');
RESET ROLE;

-- ---------------------------------------------------------------- C. late return
INSERT INTO ids VALUES ('b3', pg_temp.verified_booking('b6300000-0000-0000-0000-000000000003', CURRENT_DATE+3, CURRENT_DATE+4));
SELECT is((SELECT pg_temp.handover((SELECT id FROM ids WHERE name='b3'),pg_temp.code((SELECT id FROM ids WHERE name='b3')))->>'status'),'handed_over','booking 3 handed over');
SELECT pg_temp.shift((SELECT id FROM ids WHERE name='b3'), -13);
SELECT pg_temp.as_user('a6300000-0000-0000-0000-000000000002');
SELECT pg_temp.ev((SELECT id FROM ids WHERE name='b3'), ARRAY['return1.jpg']);
SELECT is(public.record_return((SELECT id FROM ids WHERE name='b3'),ARRAY['a6300000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='b3') || '/return1.jpg'],TRUE)->>'status','returned','a late return is recorded');
SELECT pg_temp.as_user('a6300000-0000-0000-0000-000000000001');
SET LOCAL ROLE authenticated;
-- Build 0.7: the late rule is approved (supervisor, 3 Dec 2026), so a late return without other issues is settled
-- with the late fee instead of LATE_RULE_NOT_APPROVED (migration 20261210010300). Same number of assertions.
SELECT ok((SELECT r->'flags' FROM jsonb_array_elements(public.admin_list_cases('settle')) r WHERE r->'booking'->>'id'=(SELECT id FROM ids WHERE name='b3')::TEXT) ? 'late_return','a late return waits in the settle queue, flagged');
SELECT is((SELECT (r->>'late_days')::INTEGER FROM jsonb_array_elements(public.admin_list_cases('settle')) r WHERE r->'booking'->>'id'=(SELECT id FROM ids WHERE name='b3')::TEXT),(SELECT (NOW() AT TIME ZONE 'Asia/Kathmandu')::DATE - end_date FROM public.bookings WHERE id=(SELECT id FROM ids WHERE name='b3')),'and how many days late (Kathmandu calendar)');
SELECT throws_ok($$SELECT public.admin_resolve_case((SELECT id FROM ids WHERE name='b3'),'no_deduction',5,'x')$$,'P0001','INVALID_VALUE','no deduction means no amount');
SELECT is(public.settle_booking((SELECT id FROM ids WHERE name='b3'))->>'late_fee','400','settlement takes the late fee, capped at the deposit');
SELECT is(public.settle_booking((SELECT id FROM ids WHERE name='b3'))->>'already_settled','true','settling the late return again is harmless');
RESET ROLE;
SELECT is((SELECT string_agg(kind || ':' || amount::INTEGER, ',' ORDER BY kind) FROM public.ledger_entries WHERE booking_id=(SELECT id FROM ids WHERE name='b3')),'deposit_refund:0,lender_earning:580','the late fee moves from the refund to the Renter earning');

-- ---------------------------------------------------------------- D. overdue and non-return
INSERT INTO ids VALUES ('b4', pg_temp.verified_booking('b6300000-0000-0000-0000-000000000001', CURRENT_DATE+10, CURRENT_DATE+11));
SELECT is((SELECT pg_temp.handover((SELECT id FROM ids WHERE name='b4'),pg_temp.code((SELECT id FROM ids WHERE name='b4')))->>'status'),'handed_over','booking 4 handed over');
SELECT pg_temp.as_user('a6300000-0000-0000-0000-000000000001');
SELECT throws_ok($$SELECT public.admin_resolve_case((SELECT id FROM ids WHERE name='b4'),'open_dispute',NULL,'Not late yet')$$,'P0001','INVALID_STATE','no dispute for a booking that is not overdue');
SELECT pg_temp.shift((SELECT id FROM ids WHERE name='b4'), -41);
SELECT is(rental_private.flag_overdue_bookings(),1,'the overdue job flags one booking');
SELECT is((SELECT status || '/' || is_overdue FROM public.bookings WHERE id=(SELECT id FROM ids WHERE name='b4')),'disputed/true','overdue booking is disputed and flagged');
SELECT is(rental_private.flag_overdue_bookings(),0,'running the job again changes nothing');
SELECT pg_temp.as_user('a6300000-0000-0000-0000-000000000003');
SELECT throws_ok($$SELECT public.create_booking_request('b6300000-0000-0000-0000-000000000001',CURRENT_DATE+40,CURRENT_DATE+41)$$,'P0001','DATES_TAKEN','an item in dispute cannot be booked');
SELECT pg_temp.as_user('a6300000-0000-0000-0000-000000000001');
SET LOCAL ROLE authenticated;
SELECT ok((SELECT r->'flags' FROM jsonb_array_elements(public.admin_list_cases('disputes')) r WHERE r->'booking'->>'id'=(SELECT id FROM ids WHERE name='b4')::TEXT) ? 'overdue','the dispute queue flags the overdue booking');
SELECT throws_ok($$SELECT public.admin_resolve_case((SELECT id FROM ids WHERE name='b4'),'deduct',400,'Not returned')$$,'P0001','INVALID_STATE','a non-return is closed only after escalation');
SELECT is(public.admin_resolve_case((SELECT id FROM ids WHERE name='b4'),'escalate',NULL,'Legal period over, handed to the legal team')->>'escalated','true','admin escalates after the legal action period');
SELECT throws_ok($$SELECT public.admin_resolve_case((SELECT id FROM ids WHERE name='b4'),'escalate',NULL,'Again')$$,'P0001','INVALID_STATE','escalation happens once');
SELECT ok((SELECT r->'flags' FROM jsonb_array_elements(public.admin_list_cases('disputes')) r WHERE r->'booking'->>'id'=(SELECT id FROM ids WHERE name='b4')::TEXT) ? 'escalated','the queue shows the escalation');
SELECT is(public.admin_resolve_case((SELECT id FROM ids WHERE name='b4'),'deduct',400,'Deposit kept for the Renter; value claim recorded')->>'status','completed','admin closes the non-return case');
RESET ROLE;
SELECT is((SELECT recoverable_amount::INTEGER FROM public.booking_cases WHERE booking_id=(SELECT id FROM ids WHERE name='b4')),1600,'the rest of the declared value is recorded as a claim');

-- ---------------------------------------------------------------- E. admin opens an overdue case; late return on a disputed booking
INSERT INTO ids VALUES ('b5', pg_temp.verified_booking('b6300000-0000-0000-0000-000000000002', CURRENT_DATE+20, CURRENT_DATE+21));
SELECT is((SELECT pg_temp.handover((SELECT id FROM ids WHERE name='b5'),pg_temp.code((SELECT id FROM ids WHERE name='b5')))->>'status'),'handed_over','booking 5 handed over');
SELECT pg_temp.shift((SELECT id FROM ids WHERE name='b5'), -25);
SELECT pg_temp.as_user('a6300000-0000-0000-0000-000000000001');
SET LOCAL ROLE authenticated;
SELECT ok(public.admin_list_cases('disputes') @> jsonb_build_array(jsonb_build_object('booking',jsonb_build_object('id',(SELECT id FROM ids WHERE name='b5')))),'a handed-over booking past grace shows in disputes before the job runs');
SELECT is(public.admin_resolve_case((SELECT id FROM ids WHERE name='b5'),'open_dispute',NULL,'Renter says it is late')->>'status','disputed','admin opens a case for an overdue item');
RESET ROLE;
SELECT ok((SELECT is_overdue FROM public.bookings WHERE id=(SELECT id FROM ids WHERE name='b5')),'opening it sets the overdue flag');
SELECT pg_temp.as_user('a6300000-0000-0000-0000-000000000002');
SELECT pg_temp.ev((SELECT id FROM ids WHERE name='b5'), ARRAY['return1.jpg']);
SET LOCAL ROLE authenticated;
SELECT is(public.record_return((SELECT id FROM ids WHERE name='b5'),ARRAY['a6300000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='b5') || '/return1.jpg'],TRUE)->>'status','disputed','a late return on a disputed booking keeps it with the admin');
SELECT throws_ok($$SELECT public.record_return((SELECT id FROM ids WHERE name='b5'),ARRAY['a6300000-0000-0000-0000-000000000002/' || (SELECT id FROM ids WHERE name='b5') || '/return1.jpg'],TRUE)$$,'P0001','INVALID_STATE','a return is recorded once');
SELECT ok(public.list_my_earnings() @> jsonb_build_array(jsonb_build_object('booking_id',(SELECT id FROM ids WHERE name='b5'),'status','on_hold')),'the earning stays on hold while disputed');
RESET ROLE;
SELECT pg_temp.as_user('a6300000-0000-0000-0000-000000000001');
SET LOCAL ROLE authenticated;
SELECT is(public.admin_resolve_case((SELECT id FROM ids WHERE name='b5'),'deduct',150,'One and a half days late')->>'status','completed','admin deducts part of the deposit');
RESET ROLE;
SELECT is((SELECT string_agg(kind || ':' || amount::INTEGER, ',' ORDER BY kind) FROM public.ledger_entries WHERE booking_id=(SELECT id FROM ids WHERE name='b5')),'deposit_refund:250,lender_earning:330','the deduction moves from the refund to the earning');

-- ---------------------------------------------------------------- F. users and privileges
SELECT pg_temp.as_user('a6300000-0000-0000-0000-000000000001');
SET LOCAL ROLE authenticated;
SELECT ok(jsonb_array_length(public.admin_list_users(NULL))>=4,'admin lists users');
SELECT is(public.admin_list_users('Lena')->0->>'phone','9800000012','search by name finds the phone');
SELECT is(jsonb_array_length(public.admin_list_users('nobody-has-this-name')),0,'no match, empty list');
RESET ROLE;
SELECT pg_temp.as_user('a6300000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.admin_list_users(NULL)$$,'P0001','NOT_ADMIN','users list is admin-only');
SELECT throws_ok($$SELECT public.admin_get_case((SELECT id FROM ids WHERE name='b1'))$$,'P0001','NOT_ADMIN','case detail is admin-only');
SELECT throws_ok($$SELECT public.admin_resolve_case((SELECT id FROM ids WHERE name='b1'),'no_deduction',NULL,'x')$$,'P0001','NOT_ADMIN','only an admin resolves');
RESET ROLE;
SELECT ok(NOT has_function_privilege('anon','public.record_handover(uuid,text,text[],jsonb,text,text)','EXECUTE'),'anon cannot record a handover');
SELECT ok(NOT has_function_privilege('anon','public.admin_resolve_case(uuid,text,integer,text)','EXECUTE'),'anon cannot resolve');
SELECT ok(NOT has_function_privilege('anon','public.list_my_earnings()','EXECUTE'),'anon cannot list earnings');
SELECT ok(NOT has_function_privilege('authenticated','rental_private.flag_overdue_bookings()','EXECUTE'),'clients cannot run the overdue job');
SELECT ok(NOT has_function_privilege('authenticated','rental_private.case_row(public.bookings)','EXECUTE'),'clients cannot call the case helper');
SELECT ok(NOT has_table_privilege('authenticated','public.booking_cases','INSERT'),'clients cannot write cases');
SELECT is((SELECT count(*)::INTEGER FROM public.audit_log WHERE action IN ('open_dispute','escalate_case','resolve_case')),6,'every case decision is audited (the late return is settled, not decided)');

SELECT * FROM finish();
ROLLBACK;

-- Build 0.7 (Phase 4): scheduled jobs (expiry, reminders, overdue, escalation due), the notification centre,
-- reviews, reports, favourites, admin overview, analytics and audit log reads, account deletion and the
-- retention of handover ID photos, the approved late rule, plus privilege checks for every new function and table.
-- Prices and rates are test examples, never configuration. "Time travel" (moving dates or timestamps into
-- the past) is done as the test owner with triggers paused; the app can never do this.
-- assertions: 153
BEGIN;
-- Build 1.1: the phone gate is tested in build11_reliability.test.sql; older suites run without it.
DELETE FROM public.app_settings WHERE key = 'phone_required';
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET search_path = public, extensions;
SELECT no_plan();
-- Written before Build 1.4: its bookings have no delivery address (Build 1.4 suite checks ADDRESS_REQUIRED).
UPDATE public.app_settings SET value='false' WHERE key='delivery_address_required';

INSERT INTO auth.users(id,email,raw_user_meta_data) VALUES
 ('a7400000-0000-0000-0000-000000000001','p4-admin@test.invalid','{"display_name":"Admin"}'),
 ('a7400000-0000-0000-0000-000000000002','p4-lender@test.invalid','{"display_name":"Lena Lender"}'),
 ('a7400000-0000-0000-0000-000000000003','p4-borrower@test.invalid','{"display_name":"Bikash Borrower"}'),
 ('a7400000-0000-0000-0000-000000000004','p4-other@test.invalid','{"display_name":"Other Person"}'),
 ('a7400000-0000-0000-0000-000000000005','p4-leaver@test.invalid','{"display_name":"Leah Leaver"}');
UPDATE public.profiles SET role='admin' WHERE id='a7400000-0000-0000-0000-000000000001';
UPDATE public.profiles SET kyc_status='verified' WHERE id IN ('a7400000-0000-0000-0000-000000000002',
 'a7400000-0000-0000-0000-000000000003','a7400000-0000-0000-0000-000000000004','a7400000-0000-0000-0000-000000000005');
INSERT INTO public.app_settings(key,value) VALUES ('commission_rate','0.1'),('deposit_rate','0.2'),
 ('min_declared_value','2000'),('min_deposit_amount','0'),('request_expiry_hours','48'),('auto_approve_orders','false'),
 ('return_grace_hours','24'),('legal_action_period_days','14')
 ON CONFLICT (key) DO UPDATE SET value=EXCLUDED.value;
INSERT INTO public.terms_documents(title,version,content,status,audience,is_active,published_at)
 SELECT a || ' terms','1','Prototype terms, not legal advice.','published',a,TRUE,NOW()
 FROM unnest(ARRAY['general','borrower','renter']) a
 ON CONFLICT DO NOTHING;
INSERT INTO public.profile_private(user_id,phone,area,payout_details) VALUES
 ('a7400000-0000-0000-0000-000000000002','9800000022','lalitpur','{}'),
 ('a7400000-0000-0000-0000-000000000003','9800000023','kathmandu','{}'),
 ('a7400000-0000-0000-0000-000000000005','9800000025','bhaktapur','{"esewa":"9800000025"}');
INSERT INTO storage.objects(bucket_id,name) VALUES
 ('item-photos','a7400000-0000-0000-0000-000000000002/p1.jpg'),('item-photos','a7400000-0000-0000-0000-000000000002/p2.jpg'),
 ('item-photos','a7400000-0000-0000-0000-000000000002/p3.jpg'),('item-photos','a7400000-0000-0000-0000-000000000002/p4.jpg'),
 ('item-photos','a7400000-0000-0000-0000-000000000002/p5.jpg'),('item-photos','a7400000-0000-0000-0000-000000000005/p6.jpg');
INSERT INTO public.items(id,lender_id,title,daily_rate,declared_value,pickup_area,status,category,condition,photo_paths) VALUES
 ('b7400000-0000-0000-0000-000000000001','a7400000-0000-0000-0000-000000000002','Tent',100,2000,'Jawalakhel, Lalitpur','active','camping','good',ARRAY['a7400000-0000-0000-0000-000000000002/p1.jpg']),
 ('b7400000-0000-0000-0000-000000000002','a7400000-0000-0000-0000-000000000002','Drill',100,2000,'Patan, Lalitpur','active','tools','good',ARRAY['a7400000-0000-0000-0000-000000000002/p2.jpg']),
 ('b7400000-0000-0000-0000-000000000003','a7400000-0000-0000-0000-000000000002','Guitar',100,2000,'Thamel, Kathmandu','active','music','good',ARRAY['a7400000-0000-0000-0000-000000000002/p3.jpg']),
 ('b7400000-0000-0000-0000-000000000004','a7400000-0000-0000-0000-000000000002','Camera',100,2000,'Baneshwor, Kathmandu','active','electronics','good',ARRAY['a7400000-0000-0000-0000-000000000002/p4.jpg']),
 ('b7400000-0000-0000-0000-000000000005','a7400000-0000-0000-0000-000000000002','Ladder',100,2000,'Suryabinayak, Bhaktapur','active','tools','good',ARRAY['a7400000-0000-0000-0000-000000000002/p5.jpg']),
 ('b7400000-0000-0000-0000-000000000006','a7400000-0000-0000-0000-000000000005','Bicycle',100,2000,'Durbar Square, Bhaktapur','active','sports','good',ARRAY['a7400000-0000-0000-0000-000000000005/p6.jpg']);
INSERT INTO public.item_pickup_details(item_id, exact_address)
 SELECT 'b7400000-0000-0000-0000-000000000006','House 6, Bhaktapur' WHERE EXISTS (SELECT 1 FROM information_schema.columns
  WHERE table_schema='public' AND table_name='item_pickup_details' AND column_name='exact_address');
INSERT INTO public.kyc_submissions(user_id,id_path,face_path,status) VALUES
 ('a7400000-0000-0000-0000-000000000005','a7400000-0000-0000-0000-000000000005/id.jpg','a7400000-0000-0000-0000-000000000005/face.jpg','verified');

CREATE TEMP TABLE ids(name TEXT PRIMARY KEY, id UUID);
GRANT SELECT ON ids TO authenticated, service_role;

CREATE FUNCTION pg_temp.as_user(p UUID) RETURNS VOID LANGUAGE sql AS $$
    SELECT set_config('request.jwt.claims', jsonb_build_object('sub', p, 'role', 'authenticated')::TEXT, TRUE); $$;
CREATE FUNCTION pg_temp.id(p TEXT) RETURNS UUID LANGUAGE sql AS $$ SELECT id FROM ids WHERE name = p; $$;
GRANT EXECUTE ON FUNCTION pg_temp.id(TEXT) TO authenticated, service_role;
CREATE FUNCTION pg_temp.request(p_borrower UUID, p_item UUID, p_start DATE, p_end DATE) RETURNS UUID LANGUAGE plpgsql AS $$
BEGIN
    PERFORM pg_temp.as_user(p_borrower);
    RETURN (public.create_booking_request(p_item, p_start, p_end)->>'id')::UUID;
END; $$;
CREATE FUNCTION pg_temp.approved(p_item UUID, p_start DATE, p_end DATE) RETURNS UUID LANGUAGE plpgsql AS $$
DECLARE v UUID;
BEGIN
    v := pg_temp.request('a7400000-0000-0000-0000-000000000003', p_item, p_start, p_end);
    PERFORM pg_temp.as_user('a7400000-0000-0000-0000-000000000002');
    PERFORM public.renter_decide_booking(v, TRUE, TRUE, (SELECT terms_document_id FROM public.booking_terms
        WHERE booking_id = v AND audience = 'renter'), NULL, 'test');
    PERFORM pg_temp.as_user('a7400000-0000-0000-0000-000000000001');
    PERFORM public.admin_approve_order(v, TRUE);
    RETURN v;
END; $$;
CREATE FUNCTION pg_temp.verified(p_item UUID, p_start DATE, p_end DATE) RETURNS UUID LANGUAGE plpgsql AS $$
DECLARE v UUID; v_proof TEXT;
BEGIN
    v := pg_temp.approved(p_item, p_start, p_end);
    PERFORM pg_temp.as_user('a7400000-0000-0000-0000-000000000003');
    v_proof := 'a7400000-0000-0000-0000-000000000003/' || v || '/proof.jpg';
    INSERT INTO storage.objects(bucket_id, name) VALUES ('payment-proof', v_proof);
    PERFORM public.submit_payment_proof(v, TRUE, (SELECT terms_document_id FROM public.booking_terms
        WHERE booking_id = v AND audience = 'borrower'), v_proof, 'REF-' || left(v::TEXT, 8), 'esewa', 'test');
    PERFORM pg_temp.as_user('a7400000-0000-0000-0000-000000000001');
    PERFORM public.admin_verify_payment(v, TRUE, (SELECT (rental_fee + deposit_amount)::INTEGER FROM public.bookings WHERE id = v));
    RETURN v;
END; $$;
CREATE FUNCTION pg_temp.ev(p UUID, p_names TEXT[]) RETURNS TEXT[] LANGUAGE plpgsql AS $$
DECLARE v_out TEXT[] := '{}'; n TEXT;
BEGIN
    FOREACH n IN ARRAY p_names LOOP
        INSERT INTO storage.objects(bucket_id, name) VALUES ('handover', 'a7400000-0000-0000-0000-000000000002/' || p || '/' || n)
            ON CONFLICT DO NOTHING;
        v_out := v_out || ('a7400000-0000-0000-0000-000000000002/' || p || '/' || n);
    END LOOP;
    RETURN v_out;
END; $$;
CREATE FUNCTION pg_temp.handed_over(p_item UUID, p_start DATE, p_end DATE) RETURNS UUID LANGUAGE plpgsql AS $$
DECLARE v UUID; v_code TEXT;
BEGIN
    v := pg_temp.verified(p_item, p_start, p_end);
    PERFORM pg_temp.as_user('a7400000-0000-0000-0000-000000000003');
    v_code := public.get_handover_code(v)->>'code';
    PERFORM pg_temp.as_user('a7400000-0000-0000-0000-000000000002');
    PERFORM public.record_handover(v, v_code, pg_temp.ev(v, ARRAY['item1.jpg']),
        '{"item_matches_listing":true,"id_matches_name":true}'::JSONB,
        (pg_temp.ev(v, ARRAY['face.jpg']))[1], (pg_temp.ev(v, ARRAY['id.jpg']))[1]);
    RETURN v;
END; $$;
CREATE FUNCTION pg_temp.completed(p_item UUID, p_start DATE, p_end DATE) RETURNS UUID LANGUAGE plpgsql AS $$
DECLARE v UUID;
BEGIN
    v := pg_temp.handed_over(p_item, p_start, p_end);
    PERFORM pg_temp.as_user('a7400000-0000-0000-0000-000000000003');
    PERFORM public.confirm_receipt(v, TRUE);
    PERFORM pg_temp.as_user('a7400000-0000-0000-0000-000000000002');
    PERFORM public.record_return(v, pg_temp.ev(v, ARRAY['return1.jpg']), TRUE);
    PERFORM pg_temp.as_user('a7400000-0000-0000-0000-000000000001');
    PERFORM public.settle_booking(v);
    RETURN v;
END; $$;
-- Moves a booking's dates by p_days (test only).
CREATE FUNCTION pg_temp.shift(p UUID, p_days INTEGER) RETURNS VOID LANGUAGE plpgsql AS $$
BEGIN
    SET LOCAL session_replication_role = replica;
    UPDATE public.bookings SET start_date = start_date + p_days, end_date = end_date + p_days WHERE id = p;
    SET LOCAL session_replication_role = origin;
END; $$;
CREATE FUNCTION pg_temp.notes(p_user UUID, p_booking UUID, p_event TEXT) RETURNS INTEGER LANGUAGE sql AS $$
    SELECT count(*)::INTEGER FROM public.notifications WHERE user_id = p_user
        AND booking_id IS NOT DISTINCT FROM p_booking AND event = p_event; $$;

-- ---------------------------------------------------------------- A. privileges
SELECT ok(NOT has_function_privilege('anon','public.list_my_notifications(integer,timestamp with time zone)','EXECUTE'),'anon cannot list notifications');
SELECT ok(NOT has_function_privilege('anon','public.admin_overview()','EXECUTE'),'anon cannot read the overview');
SELECT ok(NOT has_function_privilege('anon','public.submit_review(uuid,integer,text)','EXECUTE'),'anon cannot review');
SELECT ok(NOT has_function_privilege('anon','public.toggle_favourite(uuid)','EXECUTE'),'anon cannot save favourites');
SELECT ok(NOT has_function_privilege('anon','public.request_account_deletion()','EXECUTE'),'anon cannot delete accounts');
SELECT ok(NOT has_function_privilege('authenticated','public.service_identity_photos_due(integer)','EXECUTE'),'clients cannot list photos due for deletion');
SELECT ok(NOT has_function_privilege('authenticated','public.service_mark_identity_purged(uuid[])','EXECUTE'),'clients cannot mark photos deleted');
SELECT ok(has_function_privilege('service_role','public.service_identity_photos_due(integer)','EXECUTE'),'the service role lists photos due');
SELECT ok(NOT has_schema_privilege('authenticated','rental_private','USAGE'),'the job log schema is not exposed');
SELECT ok(NOT has_table_privilege('authenticated','public.favourites','INSERT'),'favourites are written only through the RPC');
SELECT ok(NOT has_table_privilege('authenticated','public.reviews','INSERT'),'reviews are written only through the RPC');
SELECT ok(NOT has_column_privilege('authenticated','public.reports','status','UPDATE'),'clients cannot change a report status');
SELECT ok(NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='profiles_id_fkey'),'deleting an auth user can no longer delete a profile');

-- ---------------------------------------------------------------- B. retention setting
SELECT pg_temp.as_user('a7400000-0000-0000-0000-000000000001');
SELECT lives_ok($$SELECT public.admin_update_setting('id_photo_retention_days','30')$$,'admin sets the retention period');
SELECT throws_ok($$SELECT public.admin_update_setting('id_photo_retention_days','0')$$,'P0001','INVALID_VALUE','retention must be positive');
SELECT throws_ok($$SELECT public.admin_update_setting('id_photo_retention_days','1.5')$$,'P0001','INVALID_VALUE','retention is whole days');

-- ---------------------------------------------------------------- C. jobs
INSERT INTO ids VALUES ('req', pg_temp.request('a7400000-0000-0000-0000-000000000003','b7400000-0000-0000-0000-000000000001',
  rental_private.kathmandu_today()+30, rental_private.kathmandu_today()+31));
SET LOCAL session_replication_role = replica;
UPDATE public.bookings SET expires_at = NOW() - INTERVAL '1 minute' WHERE id = pg_temp.id('req');
SET LOCAL session_replication_role = origin;
SELECT pg_temp.as_user('a7400000-0000-0000-0000-000000000003');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.admin_run_jobs()$$,'P0001','NOT_ADMIN','only an admin runs the jobs');
RESET ROLE;
SELECT pg_temp.as_user('a7400000-0000-0000-0000-000000000001');
SET LOCAL ROLE authenticated;
SELECT ok((public.admin_run_jobs()->>'expire_requests')::INTEGER >= 1,'the run reports the expired request');
RESET ROLE;
SELECT is((SELECT status FROM public.bookings WHERE id = pg_temp.id('req')),'expired','an old request is expired by the job');
-- Build 1.3 and 1.4 add jobs to the same run, so at least the four Phase 4 jobs.
SELECT ok((SELECT count(DISTINCT job)::INTEGER FROM rental_private.job_runs) >= 4,'every job run is logged');
SELECT ok(EXISTS (SELECT 1 FROM public.audit_log WHERE action='run_jobs'),'a manual run is audited');
SELECT throws_ok($$SELECT rental_private.run_job('drop_everything')$$,'P0001','INVALID_VALUE','an unknown job is refused');

-- reminders: the item goes back tomorrow
INSERT INTO ids VALUES ('ret', pg_temp.handed_over('b7400000-0000-0000-0000-000000000002',
  rental_private.kathmandu_today()+1, rental_private.kathmandu_today()+1));
SELECT is((SELECT status FROM public.bookings WHERE id = pg_temp.id('ret')),'handed_over','fixture: handed over, due back tomorrow');
SELECT ok(rental_private.run_job('send_reminders') >= 2,'reminders are sent');
SELECT is(pg_temp.notes('a7400000-0000-0000-0000-000000000003', pg_temp.id('ret'), 'reminder_return_tomorrow'),1,'the Borrower is reminded to return tomorrow');
SELECT is(pg_temp.notes('a7400000-0000-0000-0000-000000000002', pg_temp.id('ret'), 'reminder_return_tomorrow'),1,'the Renter is reminded too');
SELECT is(rental_private.run_job('send_reminders'),0,'running again sends nothing new');
SELECT is(pg_temp.notes('a7400000-0000-0000-0000-000000000003', pg_temp.id('ret'), 'reminder_return_tomorrow'),1,'no duplicate reminder');

-- reminders: approved for more than 12 hours and still not paid
INSERT INTO ids VALUES ('pay', pg_temp.approved('b7400000-0000-0000-0000-000000000003',
  rental_private.kathmandu_today()+40, rental_private.kathmandu_today()+41));
SET LOCAL session_replication_role = replica;
UPDATE public.bookings SET updated_at = NOW() - INTERVAL '13 hours' WHERE id = pg_temp.id('pay');
SET LOCAL session_replication_role = origin;
SELECT ok(rental_private.run_job('send_reminders') >= 1,'the payment reminder is sent');
SELECT is(pg_temp.notes('a7400000-0000-0000-0000-000000000003', pg_temp.id('pay'), 'reminder_pay_now'),1,'the Borrower is told to pay');
SELECT is(pg_temp.notes('a7400000-0000-0000-0000-000000000002', pg_temp.id('pay'), 'reminder_pay_now'),0,'the Renter is not');

-- overdue and escalation due
SELECT pg_temp.shift(pg_temp.id('ret'), -4);
SELECT is(rental_private.run_job('flag_overdue'),1,'the overdue job moves one booking');
SELECT is((SELECT status || ':' || is_overdue FROM public.bookings WHERE id = pg_temp.id('ret')),'disputed:true','the booking is disputed and overdue');
SELECT is(pg_temp.notes('a7400000-0000-0000-0000-000000000001', pg_temp.id('ret'), 'booking_overdue'),1,'the admin is told');
SELECT is(rental_private.run_job('escalation_due'),0,'escalation is not due inside the legal action period');
SELECT pg_temp.shift(pg_temp.id('ret'), -14);
SELECT is(rental_private.run_job('escalation_due'),1,'escalation becomes due after the legal action period');
SELECT is(rental_private.run_job('escalation_due'),0,'the admin is told once');
SELECT pg_temp.as_user('a7400000-0000-0000-0000-000000000001');
SELECT is((public.admin_overview()->'counts'->>'escalation_due')::INTEGER,1,'the overview counts the escalation due');
SELECT lives_ok($$SELECT public.admin_resolve_case(pg_temp.id('ret'),'escalate',NULL,'Not returned; legal team informed')$$,'the admin escalates');
SELECT is((public.admin_overview()->'counts'->>'escalation_due')::INTEGER,0,'an escalated case is no longer due');
SELECT is(rental_private.run_job('escalation_due'),0,'no new notice after escalation');

-- ---------------------------------------------------------------- D. notification centre
SELECT pg_temp.as_user('a7400000-0000-0000-0000-000000000003');
SET LOCAL ROLE authenticated;
SELECT ok(jsonb_array_length(public.list_my_notifications()) > 0,'the Borrower has notifications');
SELECT ok(public.list_my_notifications() @> jsonb_build_array(jsonb_build_object('booking_id', pg_temp.id('pay'),
  'event','reminder_pay_now','role','borrower','item_title','Guitar')),'each notification names its item and the role');
SELECT ok(public.count_unread_notifications() > 0,'unread notifications are counted');
SELECT is(public.mark_notifications_read(ARRAY(SELECT id FROM public.notifications WHERE event='reminder_pay_now')),1,'one notification marked read');
SELECT ok(public.mark_notifications_read() > 0,'mark all read');
SELECT is(public.count_unread_notifications(),0,'nothing unread');
SELECT is(public.mark_notifications_read(),0,'marking again changes nothing');
SELECT is(jsonb_array_length(public.list_my_notifications(2)),2,'the limit is honoured');
RESET ROLE;
SELECT pg_temp.as_user('a7400000-0000-0000-0000-000000000004');
SET LOCAL ROLE authenticated;
SELECT is(jsonb_array_length(public.list_my_notifications()),0,'another user sees none of them');
SELECT is(public.mark_notifications_read(),0,'and cannot mark them');
RESET ROLE;
SELECT set_config('request.jwt.claims', '{}', TRUE);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.list_my_notifications()$$,'P0001','NOT_AUTHENTICATED','signed out: refused');
RESET ROLE;

-- ---------------------------------------------------------------- E. reviews
INSERT INTO ids VALUES ('done', pg_temp.completed('b7400000-0000-0000-0000-000000000004',
  rental_private.kathmandu_today()+2, rental_private.kathmandu_today()+3));
SELECT is((SELECT status FROM public.bookings WHERE id = pg_temp.id('done')),'completed','fixture: a completed booking');
SELECT pg_temp.as_user('a7400000-0000-0000-0000-000000000003');
SET LOCAL ROLE authenticated;
SELECT is(public.get_booking_reviews(pg_temp.id('done'))->>'can_review','true','the Borrower may review');
SELECT throws_ok($$SELECT public.submit_review(pg_temp.id('done'),6,NULL)$$,'P0001','INVALID_VALUE','six stars refused');
SELECT throws_ok($$SELECT public.submit_review(pg_temp.id('done'),0,NULL)$$,'P0001','INVALID_VALUE','zero stars refused');
SELECT throws_ok($$SELECT public.submit_review(pg_temp.id('done'),5,repeat('x',501))$$,'P0001','INVALID_VALUE','a comment over 500 characters refused');
SELECT throws_ok($$SELECT public.submit_review(pg_temp.id('pay'),5,NULL)$$,'P0001','INVALID_STATE','only a completed booking can be reviewed');
SELECT is(public.submit_review(pg_temp.id('done'),5,'  Great tent, easy pickup  ')->>'reviewer_role','borrower','the Borrower reviews the Renter');
SELECT throws_ok($$SELECT public.submit_review(pg_temp.id('done'),4,NULL)$$,'P0001','ALREADY_REVIEWED','one review per person and booking');
SELECT throws_ok($$INSERT INTO public.reviews(booking_id,reviewer_id,target_user_id,comment) VALUES (pg_temp.id('done'),auth.uid(),auth.uid(),'x')$$,'42501',NULL,'no direct review writes');
RESET ROLE;
SELECT pg_temp.as_user('a7400000-0000-0000-0000-000000000004');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.submit_review(pg_temp.id('done'),1,'spam')$$,'P0001','NOT_ALLOWED','a stranger cannot review');
SELECT throws_ok($$SELECT public.get_booking_reviews(pg_temp.id('done'))$$,'P0001','NOT_ALLOWED','a stranger cannot read the booking reviews');
RESET ROLE;
SELECT pg_temp.as_user('a7400000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT is(public.submit_review(pg_temp.id('done'),4,NULL)->>'reviewer_role','renter','the Renter reviews the Borrower');
SELECT is(public.get_booking_reviews(pg_temp.id('done'))->'theirs'->>'comment','Great tent, easy pickup','the Renter reads the trimmed Borrower comment');
SELECT is(public.get_booking_reviews(pg_temp.id('done'))->>'can_review','false','no second review offered');
RESET ROLE;
SELECT pg_temp.as_user('a7400000-0000-0000-0000-000000000004');
SET LOCAL ROLE authenticated;
SELECT is(public.get_item_reviews('b7400000-0000-0000-0000-000000000004')->>'count','1','item reviews are counted');
SELECT is(public.get_item_reviews('b7400000-0000-0000-0000-000000000004')->'reviews'->0->>'reviewer_first_name','Bikash','item reviews show the first name only');
SELECT is(public.get_user_rating('a7400000-0000-0000-0000-000000000002')->>'average','5.0','the Renter rating is the average');
SELECT is(public.get_user_rating('a7400000-0000-0000-0000-000000000003')->>'average','4.0','the Borrower rating too');
RESET ROLE;
SELECT is(pg_temp.notes('a7400000-0000-0000-0000-000000000002', pg_temp.id('done'), 'review_received'),1,'the Renter is told about the review');

-- ---------------------------------------------------------------- F. reports
SELECT pg_temp.as_user('a7400000-0000-0000-0000-000000000004');
SET LOCAL ROLE authenticated;
SELECT is(public.submit_report('b7400000-0000-0000-0000-000000000005',NULL,'Photos look copied from the internet')->>'status','open','a user reports a listing');
SELECT throws_ok($$SELECT public.submit_report('b7400000-0000-0000-0000-000000000005',NULL,'Again the same listing')$$,'P0001','ALREADY_REPORTED','one open report per target');
SELECT throws_ok($$SELECT public.submit_report(NULL,NULL,'Nothing named here')$$,'P0001','INVALID_VALUE','a target is required');
SELECT throws_ok($$SELECT public.submit_report('b7400000-0000-0000-0000-000000000001','a7400000-0000-0000-0000-000000000002','Two targets at once')$$,'P0001','INVALID_VALUE','only one target');
SELECT throws_ok($$SELECT public.submit_report(NULL,'a7400000-0000-0000-0000-000000000002','   ')$$,'P0001','REASON_REQUIRED','a reason is required');
SELECT throws_ok($$SELECT public.submit_report(NULL,'a7400000-0000-0000-0000-000000000002','bad')$$,'P0001','INVALID_VALUE','a reason needs five characters');
SELECT throws_ok($$SELECT public.submit_report(NULL,'a7400000-0000-0000-0000-000000000001','Admin was rude to me')$$,'P0001','CANNOT_TARGET_ADMIN','admins cannot be reported here');
SELECT throws_ok($$SELECT public.submit_report(NULL,auth.uid(),'Reporting myself')$$,'P0001','NOT_ALLOWED','no self reports');
SELECT throws_ok($$SELECT public.admin_list_reports()$$,'P0001','NOT_ADMIN','the report list is admin-only');
SELECT is((SELECT count(*)::INTEGER FROM public.reports),1,'the reporter reads their own report');
RESET ROLE;
SELECT pg_temp.as_user('a7400000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.submit_report('b7400000-0000-0000-0000-000000000005',NULL,'My own listing')$$,'P0001','NOT_ALLOWED','no report of your own listing');
SELECT is((SELECT count(*)::INTEGER FROM public.reports),0,'the reported owner cannot read the report');
RESET ROLE;
SELECT is(pg_temp.notes('a7400000-0000-0000-0000-000000000001', NULL, 'report_submitted'),1,'the admin is told about the report');
SELECT pg_temp.as_user('a7400000-0000-0000-0000-000000000001');
INSERT INTO ids VALUES ('rep', (SELECT (public.admin_list_reports()->0->>'id')::UUID));
SET LOCAL ROLE authenticated;
SELECT is(public.admin_list_reports()->0->>'item_title','Ladder','the admin sees the reported listing');
SELECT is(public.admin_list_reports()->0->>'target_user_name','Lena Lender','and its owner');
SELECT throws_ok($$SELECT public.admin_resolve_report(pg_temp.id('rep'),'actioned','  ',TRUE)$$,'P0001','NOTE_REQUIRED','a decision needs a note');
SELECT throws_ok($$SELECT public.admin_resolve_report(pg_temp.id('rep'),'dismissed','Looks fine',TRUE)$$,'P0001','INVALID_VALUE','pausing needs an actioned outcome');
SELECT is(public.admin_resolve_report(pg_temp.id('rep'),'actioned','Photos copied; owner asked to replace them',TRUE)->>'item_paused','true','the admin actions the report and pauses the listing');
SELECT throws_ok($$SELECT public.admin_resolve_report(pg_temp.id('rep'),'dismissed','again')$$,'P0001','INVALID_STATE','a closed report cannot be decided again');
SELECT is(jsonb_array_length(public.admin_list_reports('open')),0,'no open reports left');
SELECT is(jsonb_array_length(public.admin_list_reports('all')),1,'the closed report stays in the history');
RESET ROLE;
SELECT is((SELECT status FROM public.items WHERE id='b7400000-0000-0000-0000-000000000005'),'paused','the listing is paused');
SELECT is(pg_temp.notes('a7400000-0000-0000-0000-000000000004', NULL, 'report_reviewed'),1,'the reporter is told the report was reviewed');
SELECT ok(EXISTS (SELECT 1 FROM public.audit_log WHERE action='resolve_report'),'the decision is audited');

-- ---------------------------------------------------------------- G. favourites
SELECT pg_temp.as_user('a7400000-0000-0000-0000-000000000004');
SET LOCAL ROLE authenticated;
SELECT is(public.toggle_favourite('b7400000-0000-0000-0000-000000000001')->>'favourite','true','save a listing');
SELECT is((SELECT count(*)::INTEGER FROM public.favourites),1,'the user reads their saved listing');
SELECT throws_ok($$SELECT public.toggle_favourite('b7400000-0000-0000-0000-000000000005')$$,'P0001','ITEM_UNAVAILABLE','a paused listing cannot be saved');
RESET ROLE;
SELECT pg_temp.as_user('a7400000-0000-0000-0000-000000000003');
SET LOCAL ROLE authenticated;
SELECT is((SELECT count(*)::INTEGER FROM public.favourites),0,'others cannot see it');
RESET ROLE;
SELECT pg_temp.as_user('a7400000-0000-0000-0000-000000000004');
SET LOCAL ROLE authenticated;
SELECT is(public.toggle_favourite('b7400000-0000-0000-0000-000000000001')->>'favourite','false','toggle again removes it');
RESET ROLE;

-- ---------------------------------------------------------------- H. overview, analytics, audit log
SELECT pg_temp.as_user('a7400000-0000-0000-0000-000000000003');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.admin_overview()$$,'P0001','NOT_ADMIN','the overview is admin-only');
SELECT throws_ok($$SELECT public.admin_analytics(30)$$,'P0001','NOT_ADMIN','analytics are admin-only');
SELECT throws_ok($$SELECT public.admin_list_audit_log()$$,'P0001','NOT_ADMIN','the audit log is admin-only');
RESET ROLE;
SELECT pg_temp.as_user('a7400000-0000-0000-0000-000000000001');
SET LOCAL ROLE authenticated;
SELECT is((public.admin_overview()->'counts'->>'payouts_due')::INTEGER,2,'the overview counts the payouts due');
SELECT is((public.admin_overview()->'counts'->>'open_disputes')::INTEGER,1,'and the open dispute');
SELECT ok(public.admin_overview()->>'scheduler' IN ('manual','pg_cron'),'the overview says how jobs are scheduled');
SELECT ok(jsonb_array_length(public.admin_overview()->'jobs') >= 4,'and when each job last ran');
SELECT is((public.admin_analytics(30)->>'days')::INTEGER,30,'analytics over 30 days');
SELECT is(jsonb_array_length(public.admin_analytics(30)->'daily'),30,'one row per day');
SELECT is((public.admin_analytics(1)->>'days')::INTEGER,7,'at least 7 days');
SELECT ok((public.admin_analytics(30)->'totals'->>'requests')::INTEGER >= 4,'requests are counted');
SELECT is((public.admin_analytics(30)->'totals'->>'commission')::INTEGER,20,'commission of the settled booking');
SELECT ok(public.admin_analytics(30)->'by_area' @> '[{"area":"kathmandu"}]','bookings by area');
SELECT ok(public.admin_list_audit_log()->'actions' @> '["resolve_report","run_jobs"]','the audit actions are listed');
SELECT is((SELECT count(*)::INTEGER FROM jsonb_array_elements(public.admin_list_audit_log('run_jobs')->'entries') e
  WHERE e->>'action' <> 'run_jobs'),0,'the action filter works');
SELECT is(jsonb_array_length(public.admin_list_audit_log(NULL,1)->'entries'),1,'the limit works');
SELECT is(public.admin_list_audit_log('resolve_report')->'entries'->0->>'actor_name','Admin','each entry names the actor');
RESET ROLE;

-- ---------------------------------------------------------------- I. account deletion
INSERT INTO ids VALUES ('leaver_req', pg_temp.request('a7400000-0000-0000-0000-000000000003','b7400000-0000-0000-0000-000000000006',
  rental_private.kathmandu_today()+50, rental_private.kathmandu_today()+51));
SELECT pg_temp.as_user('a7400000-0000-0000-0000-000000000001');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.request_account_deletion()$$,'P0001','CANNOT_TARGET_ADMIN','an admin cannot delete their own account');
RESET ROLE;
SELECT pg_temp.as_user('a7400000-0000-0000-0000-000000000003');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.request_account_deletion()$$,'P0001','OPEN_CASE_EXISTS','an open case blocks deletion');
RESET ROLE;
SET LOCAL session_replication_role = replica;
UPDATE public.bookings SET status = 'completed' WHERE id = pg_temp.id('ret');
SET LOCAL session_replication_role = origin;
SELECT pg_temp.as_user('a7400000-0000-0000-0000-000000000003');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.request_account_deletion()$$,'P0001','ACTIVE_BOOKINGS_EXIST','a booking in progress blocks deletion');
RESET ROLE;
SELECT pg_temp.as_user('a7400000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.request_account_deletion()$$,'P0001','ACTIVE_BOOKINGS_EXIST','the Renter of a booking in progress cannot leave either');
RESET ROLE;
SET LOCAL session_replication_role = replica;
UPDATE public.bookings SET status = 'cancelled' WHERE id = pg_temp.id('pay');
SET LOCAL session_replication_role = origin;
SELECT pg_temp.as_user('a7400000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.request_account_deletion()$$,'P0001','PAYOUT_PENDING','a payout still due blocks deletion');
RESET ROLE;
SELECT pg_temp.as_user('a7400000-0000-0000-0000-000000000005');
SET LOCAL ROLE authenticated;
SELECT is(jsonb_array_length(public.request_account_deletion()->'kyc_paths'),2,'deletion returns the caller''s own two ID files for removal');
SELECT throws_ok($$SELECT public.request_account_deletion()$$,'P0001','INVALID_STATE','deleting twice is refused');
SELECT throws_ok($$SELECT public.submit_report(NULL,'a7400000-0000-0000-0000-000000000004','Trying after deletion')$$,'P0001','ACCOUNT_RESTRICTED','a deleted account can do nothing');
RESET ROLE;
SELECT is((SELECT display_name || ':' || status || ':' || kyc_status FROM public.profiles WHERE id='a7400000-0000-0000-0000-000000000005'),'Deleted user:deleted:none','the profile is anonymised');
SELECT is((SELECT coalesce(phone,'-') || ':' || coalesce(area,'-') || ':' || payout_details::TEXT FROM public.profile_private
  WHERE user_id='a7400000-0000-0000-0000-000000000005'),'-:-:{}','phone, area and payout details are erased');
SELECT is((SELECT count(*)::INTEGER FROM public.kyc_submissions WHERE user_id='a7400000-0000-0000-0000-000000000005'),0,'ID submissions are removed');
SELECT ok((SELECT deleted_at IS NOT NULL FROM public.items WHERE id='b7400000-0000-0000-0000-000000000006'),'listings are soft-deleted');
SELECT is((SELECT status || ':' || decline_reason FROM public.bookings WHERE id = pg_temp.id('leaver_req')),'declined:account_deleted','pending requests are declined');
SELECT ok(EXISTS (SELECT 1 FROM public.audit_log WHERE action='delete_account' AND target_id='a7400000-0000-0000-0000-000000000005'),'the deletion is audited');
DELETE FROM auth.users WHERE id='a7400000-0000-0000-0000-000000000005';
SELECT ok(EXISTS (SELECT 1 FROM public.profiles WHERE id='a7400000-0000-0000-0000-000000000005'),'the anonymised profile survives the auth user');

-- ---------------------------------------------------------------- J. retention of handover ID photos
SELECT set_config('request.jwt.claims', '{"role":"service_role"}', TRUE);
SET LOCAL ROLE service_role;
SELECT is(jsonb_array_length(public.service_identity_photos_due()),0,'nothing is due right after settlement');
RESET ROLE;
UPDATE public.ledger_entries SET created_at = NOW() - INTERVAL '31 days' WHERE booking_id = pg_temp.id('done');
SET LOCAL ROLE service_role;
SELECT is(jsonb_array_length(public.service_identity_photos_due()),1,'a booking completed 31 days ago is due');
SELECT is(jsonb_array_length(public.service_identity_photos_due()->0->'paths'),2,'its face and ID photo');
SELECT is(public.service_mark_identity_purged(ARRAY(SELECT (e->>'handover_id')::UUID FROM jsonb_array_elements(public.service_identity_photos_due()) e)),1,'the files are marked deleted');
SELECT is(jsonb_array_length(public.service_identity_photos_due()),0,'and are no longer due');
RESET ROLE;
SELECT pg_temp.as_user('a7400000-0000-0000-0000-000000000001');
SELECT throws_ok($$SELECT public.service_identity_photos_due()$$,'P0001','NOT_ALLOWED','an admin JWT is not the service role');
SELECT ok(EXISTS (SELECT 1 FROM rental_private.job_runs WHERE job='purge_identity_photos' AND changed=1),'the purge is logged');


-- ---------------------------------------------------------------- K. late rule (approved 3 Dec 2026)
-- The shared lateFee fixtures (shared/fixtures/money_cases.json), on rental_private.late_fee with an in-memory booking row.
-- Fixture times are Kathmandu times. Same results as Money.lateDays and Money.lateFee in rental_core.
SELECT is((rental_private.late_fee(jsonb_populate_record(NULL::public.bookings, jsonb_build_object('end_date','2026-11-08','returned_at','2026-11-09T20:00:00+05:45','agreed_daily_rate',3500,'deposit_amount',32000,'late_fee_multiplier',1.5,'return_grace_hours',24)))->>'late_days')::INTEGER,0,'late days: returned inside the grace period');
SELECT is((rental_private.late_fee(jsonb_populate_record(NULL::public.bookings, jsonb_build_object('end_date','2026-11-08','returned_at','2026-11-09T20:00:00+05:45','agreed_daily_rate',3500,'deposit_amount',32000,'late_fee_multiplier',1.5,'return_grace_hours',24)))->>'fee')::NUMERIC::INTEGER,0,'late fee: returned inside the grace period');
SELECT is((rental_private.late_fee(jsonb_populate_record(NULL::public.bookings, jsonb_build_object('end_date','2026-11-08','returned_at','2026-11-10T00:00:00+05:45','agreed_daily_rate',3500,'deposit_amount',32000,'late_fee_multiplier',1.5,'return_grace_hours',24)))->>'late_days')::INTEGER,0,'late days: returned exactly at the deadline is not late');
SELECT is((rental_private.late_fee(jsonb_populate_record(NULL::public.bookings, jsonb_build_object('end_date','2026-11-08','returned_at','2026-11-10T00:00:00+05:45','agreed_daily_rate',3500,'deposit_amount',32000,'late_fee_multiplier',1.5,'return_grace_hours',24)))->>'fee')::NUMERIC::INTEGER,0,'late fee: returned exactly at the deadline is not late');
SELECT is((rental_private.late_fee(jsonb_populate_record(NULL::public.bookings, jsonb_build_object('end_date','2026-11-08','returned_at','2026-11-10T10:00:00+05:45','agreed_daily_rate',3500,'deposit_amount',32000,'late_fee_multiplier',1.5,'return_grace_hours',24)))->>'late_days')::INTEGER,1,'late days: 10 hours after the grace period is 1 late day');
SELECT is((rental_private.late_fee(jsonb_populate_record(NULL::public.bookings, jsonb_build_object('end_date','2026-11-08','returned_at','2026-11-10T10:00:00+05:45','agreed_daily_rate',3500,'deposit_amount',32000,'late_fee_multiplier',1.5,'return_grace_hours',24)))->>'fee')::NUMERIC::INTEGER,5250,'late fee: 10 hours after the grace period is 1 late day');
SELECT is((rental_private.late_fee(jsonb_populate_record(NULL::public.bookings, jsonb_build_object('end_date','2026-11-08','returned_at','2026-11-11T00:01:00+05:45','agreed_daily_rate',3500,'deposit_amount',32000,'late_fee_multiplier',1.5,'return_grace_hours',24)))->>'late_days')::INTEGER,2,'late days: 24 hours 1 minute after the grace period is 2 late days');
SELECT is((rental_private.late_fee(jsonb_populate_record(NULL::public.bookings, jsonb_build_object('end_date','2026-11-08','returned_at','2026-11-11T00:01:00+05:45','agreed_daily_rate',3500,'deposit_amount',32000,'late_fee_multiplier',1.5,'return_grace_hours',24)))->>'fee')::NUMERIC::INTEGER,10500,'late fee: 24 hours 1 minute after the grace period is 2 late days');
SELECT is((rental_private.late_fee(jsonb_populate_record(NULL::public.bookings, jsonb_build_object('end_date','2026-11-08','returned_at','2026-11-11T00:01:00+05:45','agreed_daily_rate',3500,'deposit_amount',4000,'late_fee_multiplier',1.5,'return_grace_hours',24)))->>'late_days')::INTEGER,2,'late days: late fee is capped at the deposit');
SELECT is((rental_private.late_fee(jsonb_populate_record(NULL::public.bookings, jsonb_build_object('end_date','2026-11-08','returned_at','2026-11-11T00:01:00+05:45','agreed_daily_rate',3500,'deposit_amount',4000,'late_fee_multiplier',1.5,'return_grace_hours',24)))->>'fee')::NUMERIC::INTEGER,4000,'late fee: late fee is capped at the deposit');
SELECT is((rental_private.late_fee(jsonb_populate_record(NULL::public.bookings, jsonb_build_object('end_date','2026-11-08','returned_at','2026-11-09T01:00:00+05:45','agreed_daily_rate',1000,'deposit_amount',10000,'late_fee_multiplier',2.0,'return_grace_hours',0)))->>'late_days')::INTEGER,1,'late days: zero grace hours, 1 hour late');
SELECT is((rental_private.late_fee(jsonb_populate_record(NULL::public.bookings, jsonb_build_object('end_date','2026-11-08','returned_at','2026-11-09T01:00:00+05:45','agreed_daily_rate',1000,'deposit_amount',10000,'late_fee_multiplier',2.0,'return_grace_hours',0)))->>'fee')::NUMERIC::INTEGER,2000,'late fee: zero grace hours, 1 hour late');
SELECT is((SELECT late_fee_multiplier::TEXT || '/' || return_grace_hours FROM public.bookings WHERE id = pg_temp.id('done')),'1.50/24','a new booking snapshots the late rule settings');
SET LOCAL session_replication_role = origin;
SELECT throws_ok($$UPDATE public.bookings SET late_fee_multiplier = 3 WHERE id = pg_temp.id('done')$$,'P0001','SNAPSHOT_IMMUTABLE','the late rule snapshot cannot change');

SELECT * FROM finish();
ROLLBACK;

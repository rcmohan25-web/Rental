-- Device tokens, notification preferences, the delivery outbox and its service functions.
-- Test-only values, never configuration.
-- assertions: 57
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET search_path = public, extensions;
SELECT no_plan();

INSERT INTO auth.users(id,email,raw_user_meta_data) VALUES
 ('c1200000-0000-0000-0000-000000000001','b12-one@test.invalid','{"display_name":"One"}'),
 ('c1200000-0000-0000-0000-000000000002','b12-two@test.invalid','{"display_name":"Two"}'),
 ('c1200000-0000-0000-0000-000000000003','b12-admin@test.invalid','{"display_name":"Admin"}');
UPDATE public.profiles SET role='admin' WHERE id='c1200000-0000-0000-0000-000000000003';
CREATE FUNCTION pg_temp.as_user(p TEXT) RETURNS VOID LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::TEXT, TRUE);
$$;

-- ---------------------------------------------------------------- device tokens
SET LOCAL ROLE anon;
SELECT throws_ok($$SELECT public.register_device_token('token-aaaaaaaaaaaaaaaaaaaaaaaa')$$,'42501',NULL,
 'signed out cannot register a device');
RESET ROLE;
SELECT pg_temp.as_user('c1200000-0000-0000-0000-000000000001');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.register_device_token('short')$$,'P0001','INVALID_VALUE','a too short token is refused');
SELECT throws_ok($$SELECT public.register_device_token('token-aaaaaaaaaaaaaaaaaaaaaaaa','fridge')$$,'P0001','INVALID_VALUE',
 'an unknown platform is refused');
SELECT is(public.register_device_token('token-aaaaaaaaaaaaaaaaaaaaaaaa','android','1.1.0+2')->>'registered','true',
 'a device is registered');
SELECT lives_ok($$SELECT public.register_device_token('token-aaaaaaaaaaaaaaaaaaaaaaaa','android','1.1.0+2')$$,
 'registering the same token again is fine');
SELECT throws_ok($$SELECT * FROM public.device_tokens$$,'42501',NULL,'apps cannot read tokens directly');
SELECT throws_ok($$INSERT INTO public.device_tokens(token,user_id,platform) VALUES ('x-aaaaaaaaaaaaaaaaaaaaaaaaaa',auth.uid(),'android')$$,
 '42501',NULL,'apps cannot write tokens directly');
RESET ROLE;
SELECT is((SELECT count(*)::INTEGER FROM public.device_tokens WHERE user_id='c1200000-0000-0000-0000-000000000001'),1,
 'one row per device');
SELECT pg_temp.as_user('c1200000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT is(public.remove_device_token('token-aaaaaaaaaaaaaaaaaaaaaaaa')->>'removed','false',
 'removing another user''s token does nothing');
SELECT lives_ok($$SELECT public.register_device_token('token-aaaaaaaaaaaaaaaaaaaaaaaa')$$,'a new sign-in on the same phone');
RESET ROLE;
SELECT is((SELECT user_id FROM public.device_tokens WHERE token='token-aaaaaaaaaaaaaaaaaaaaaaaa'),
 'c1200000-0000-0000-0000-000000000002'::UUID,'the token moves to the user signed in on the phone');
SELECT pg_temp.as_user('c1200000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT is(public.remove_device_token('token-aaaaaaaaaaaaaaaaaaaaaaaa')->>'removed','true','sign-out removes the token');
RESET ROLE;
SELECT pg_temp.as_user('c1200000-0000-0000-0000-000000000001');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.register_device_token('token-bbbbbbbbbbbbbbbbbbbbbbbb')$$,'user one registers a phone');

-- ---------------------------------------------------------------- preferences
SELECT is(public.get_my_notification_preferences()->>'push_enabled','true','push is on by default');
SELECT is(public.get_my_notification_preferences()->>'email_enabled','true','e-mail is on by default');
SELECT is(jsonb_array_length(public.get_my_notification_preferences()->'muted_events'),0,'nothing muted by default');
SELECT ok(public.get_my_notification_preferences()->'email_events' ? 'booking_payment_verified',
 'the e-mail events are listed');
SELECT throws_ok($$SELECT public.set_my_notification_preferences(NULL,NULL,ARRAY['not_an_event'])$$,'P0001','INVALID_VALUE',
 'an unknown event cannot be muted');
SELECT is(public.set_my_notification_preferences(NULL,NULL,ARRAY['reminder_pay_now','reminder_pay_now'])->'muted_events',
 '["reminder_pay_now"]'::JSONB,'muted events are saved once each');
SELECT is(public.set_my_notification_preferences(NULL,FALSE,NULL)->>'push_enabled','true',
 'a null value keeps the saved setting');
SELECT is(public.get_my_notification_preferences()->'muted_events','["reminder_pay_now"]'::JSONB,
 'muted events kept when only e-mail changes');
RESET ROLE;
SET LOCAL ROLE anon;
SELECT throws_ok($$SELECT public.get_my_notification_preferences()$$,'42501',NULL,'signed out cannot read preferences');
RESET ROLE;

-- ---------------------------------------------------------------- the outbox
INSERT INTO public.notifications(user_id,event) VALUES ('c1200000-0000-0000-0000-000000000001','review_received');
SELECT is((SELECT array_agg(d.channel ORDER BY d.channel) FROM public.notification_deliveries d JOIN public.notifications n
 ON n.id=d.notification_id WHERE n.user_id='c1200000-0000-0000-0000-000000000001' AND n.event='review_received'),
 ARRAY['push'],'a user with a phone gets a push, no e-mail for this event');
INSERT INTO public.notifications(user_id,event) VALUES ('c1200000-0000-0000-0000-000000000001','reminder_pay_now');
SELECT is((SELECT count(*)::INTEGER FROM public.notification_deliveries d JOIN public.notifications n ON n.id=d.notification_id
 WHERE n.event='reminder_pay_now' AND n.user_id='c1200000-0000-0000-0000-000000000001'),0,'a muted event is not sent');
INSERT INTO public.notifications(user_id,event) VALUES ('c1200000-0000-0000-0000-000000000001','booking_payment_verified');
SELECT is((SELECT array_agg(d.channel ORDER BY d.channel) FROM public.notification_deliveries d JOIN public.notifications n
 ON n.id=d.notification_id WHERE n.event='booking_payment_verified' AND n.user_id='c1200000-0000-0000-0000-000000000001'),
 ARRAY['push'],'e-mail switched off: push only');
INSERT INTO public.notifications(user_id,event) VALUES ('c1200000-0000-0000-0000-000000000002','booking_payment_verified');
SELECT is((SELECT array_agg(d.channel ORDER BY d.channel) FROM public.notification_deliveries d JOIN public.notifications n
 ON n.id=d.notification_id WHERE n.user_id='c1200000-0000-0000-0000-000000000002'),
 ARRAY['email'],'no phone registered: e-mail only for an e-mail event');

-- ---------------------------------------------------------------- service functions
SELECT pg_temp.as_user('c1200000-0000-0000-0000-000000000001');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.service_claim_deliveries(10)$$,'42501',NULL,'apps cannot claim deliveries');
RESET ROLE;
SELECT ok(has_function_privilege('service_role','public.service_claim_deliveries(integer)','EXECUTE'),
 'the service role may claim deliveries');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',TRUE);
SET LOCAL ROLE service_role;
CREATE TEMP TABLE claimed AS SELECT public.service_claim_deliveries(10) AS j;
RESET ROLE;
SELECT is((SELECT jsonb_array_length(j) FROM claimed),3,'three open deliveries claimed');
SELECT is((SELECT count(*)::INTEGER FROM public.notification_deliveries WHERE status='sending' AND attempts=1),3,
 'claimed rows are marked sending');
SELECT is((SELECT e->'tokens' FROM claimed, jsonb_array_elements(j) e WHERE e->>'channel'='push' LIMIT 1),
 '["token-bbbbbbbbbbbbbbbbbbbbbbbb"]'::JSONB,'a push carries the device tokens');
SELECT is((SELECT e->>'email' FROM claimed, jsonb_array_elements(j) e WHERE e->>'channel'='email'),
 'b12-two@test.invalid','an e-mail carries the address');
SELECT is((SELECT count(*)::INTEGER FROM claimed, jsonb_array_elements(j) e WHERE e->>'channel'='push' AND e ? 'email'
 AND e->>'email' IS NOT NULL),0,'a push never carries the e-mail address');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',TRUE);
SET LOCAL ROLE service_role;
SELECT is(jsonb_array_length(public.service_claim_deliveries(10)),0,'claimed rows are not handed out twice');
SELECT is(public.service_finish_deliveries((SELECT jsonb_agg(jsonb_build_object('id',(e->>'id')::BIGINT,
  'ok', e->>'channel'='push', 'error', CASE WHEN e->>'channel'='email' THEN 'smtp timeout' END,
  'invalid_tokens', CASE WHEN e->>'event'='review_received' THEN '["token-bbbbbbbbbbbbbbbbbbbbbbbb"]'::JSONB END))
  FROM claimed, jsonb_array_elements(j) e)),3,'results recorded');
SELECT throws_ok($$SELECT public.service_finish_deliveries('{}'::JSONB)$$,'P0001','INVALID_VALUE','results must be a list');
RESET ROLE;
SELECT is((SELECT array_agg(status ORDER BY status) FROM public.notification_deliveries),ARRAY['failed','sent','sent'],
 'two sent, one failed');
SELECT is((SELECT last_error FROM public.notification_deliveries WHERE status='failed'),'smtp timeout','the error is kept');
SELECT is((SELECT count(*)::INTEGER FROM public.device_tokens WHERE token='token-bbbbbbbbbbbbbbbbbbbbbbbb'),0,
 'a token the sender reported invalid is deleted');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',TRUE);
SET LOCAL ROLE service_role;
SELECT is(jsonb_array_length(public.service_claim_deliveries(10)),0,'a failed delivery waits two minutes before a retry');
RESET ROLE;
UPDATE public.notification_deliveries SET claimed_at = NOW() - INTERVAL '3 minutes' WHERE status='failed';
SELECT set_config('request.jwt.claims','{"role":"service_role"}',TRUE);
SET LOCAL ROLE service_role;
SELECT is(jsonb_array_length(public.service_claim_deliveries(10)),1,'then it is tried again');
RESET ROLE;

-- ---------------------------------------------------------------- dispatcher and admin status
UPDATE public.notification_deliveries SET status='pending' WHERE status='sending';
SELECT ok(rental_private.kick_notification_delivery() IN ('requested','no_pg_net','not_configured'),
 'with work waiting the dispatcher asks for a send, or says why it cannot');
UPDATE public.notification_deliveries SET status='sent';
SELECT is(rental_private.kick_notification_delivery(),'idle','nothing waiting: idle');
SELECT pg_temp.as_user('c1200000-0000-0000-0000-000000000001');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.admin_delivery_status()$$,'P0001','NOT_ALLOWED','only admins see the delivery status');
RESET ROLE;
SELECT pg_temp.as_user('c1200000-0000-0000-0000-000000000003');
SET LOCAL ROLE authenticated;
SELECT ok(public.admin_delivery_status() ?& ARRAY['pg_net','vault_configured','stuck','devices','last_24h','last_errors'],
 'the admin status has every part');
RESET ROLE;

-- ---------------------------------------------------------------- stuck and old messages
CREATE FUNCTION pg_temp.stuck_alert() RETURNS TEXT LANGUAGE sql AS $$
  SELECT a->>'level' FROM jsonb_array_elements(rental_private.ops_alerts()) a WHERE a->>'key'='delivery_stuck'; $$;
SELECT is(rental_private.stuck_deliveries(),0,'nothing is stuck when all is sent');
SELECT is(pg_temp.stuck_alert(),NULL,'and there is no alert');
CREATE TEMP TABLE d1 AS SELECT min(id) AS id FROM public.notification_deliveries;
UPDATE public.notification_deliveries SET status='pending',attempts=0,created_at=NOW()-INTERVAL '30 minutes' WHERE id=(SELECT id FROM d1);
SELECT is(rental_private.stuck_deliveries(),0,'half an hour is not stuck yet');
UPDATE public.notification_deliveries SET created_at=NOW()-INTERVAL '2 hours' WHERE id=(SELECT id FROM d1);
SELECT is(pg_temp.stuck_alert(),'fail','two hours without sending fails the daily check');
SELECT rental_private.run_notification_delivery();
SELECT is((SELECT status FROM public.notification_deliveries WHERE id=(SELECT id FROM d1)),'pending','it can still be sent');
UPDATE public.notification_deliveries SET created_at=NOW()-INTERVAL '25 hours' WHERE id=(SELECT id FROM d1);
SELECT rental_private.run_notification_delivery();
SELECT is((SELECT status||': '||last_error FROM public.notification_deliveries WHERE id=(SELECT id FROM d1)),
 'skipped: too old to send','after a day it is not sent any more');
SELECT is(pg_temp.stuck_alert(),'fail','and the next daily check still says so');
UPDATE public.notification_deliveries SET created_at=NOW()-INTERVAL '3 days' WHERE id=(SELECT id FROM d1);
SELECT is(rental_private.stuck_deliveries(),0,'an old, closed case is not reported again');
SELECT ok(NOT has_function_privilege('authenticated','rental_private.stuck_deliveries()','EXECUTE'),'the count is private');

-- ---------------------------------------------------------------- account deletion
SELECT pg_temp.as_user('c1200000-0000-0000-0000-000000000002');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.register_device_token('token-cccccccccccccccccccccccc')$$,'user two registers again');
SELECT lives_ok($$SELECT public.set_my_notification_preferences(FALSE,NULL,NULL)$$,'user two saves preferences');
RESET ROLE;
UPDATE public.profiles SET status='deleted' WHERE id='c1200000-0000-0000-0000-000000000002';
SELECT is((SELECT count(*)::INTEGER FROM public.device_tokens WHERE user_id='c1200000-0000-0000-0000-000000000002')
 + (SELECT count(*)::INTEGER FROM public.notification_preferences WHERE user_id='c1200000-0000-0000-0000-000000000002'),0,
 'a deleted account keeps no device and no preferences');

SELECT * FROM finish();
ROLLBACK;

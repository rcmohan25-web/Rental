-- Complaints: who may send, read and close them, the number and the deadline, that closed is final, and the alert.
-- assertions: 47
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET search_path = public, extensions;
SELECT no_plan();

INSERT INTO auth.users(id,email,raw_user_meta_data) VALUES
 ('a2700000-0000-0000-0000-000000000001','comp-admin@test.invalid','{"display_name":"Asha Admin"}'),
 ('a2700000-0000-0000-0000-000000000002','comp-bina@test.invalid','{"display_name":"Bina Borrower"}'),
 ('a2700000-0000-0000-0000-000000000003','comp-chet@test.invalid','{"display_name":"Chetan Other"}');
UPDATE public.profiles SET role='admin' WHERE id='a2700000-0000-0000-0000-000000000001';
DELETE FROM public.app_settings WHERE key='admin_two_step_required';
UPDATE public.app_settings SET value='15' WHERE key='complaint_response_days';
CREATE TEMP TABLE got(name TEXT PRIMARY KEY, j JSONB);
GRANT ALL ON got TO authenticated;

CREATE FUNCTION pg_temp.as_user(p_n INTEGER) RETURNS VOID LANGUAGE sql AS $$
    SELECT set_config('request.jwt.claims', jsonb_build_object(
        'sub', 'a2700000-0000-0000-0000-00000000000' || p_n, 'role', 'authenticated')::TEXT, TRUE); $$;
CREATE FUNCTION pg_temp.events(p_n INTEGER) RETURNS TEXT LANGUAGE sql AS $$
    SELECT coalesce(string_agg(event, ',' ORDER BY event), '') FROM public.notifications
    WHERE user_id = ('a2700000-0000-0000-0000-00000000000' || p_n)::UUID AND event LIKE 'complaint%'; $$;
CREATE FUNCTION pg_temp.alert() RETURNS JSONB LANGUAGE sql AS $$
    SELECT a FROM jsonb_array_elements(rental_private.ops_alerts()) a WHERE a->>'key' = 'complaints_open'; $$;

-- ---------------------------------------------------------------- closed doors
SELECT ok(NOT has_function_privilege('anon','public.submit_complaint(text,text,uuid)','EXECUTE'),'signed out: cannot send');
SELECT ok(NOT has_function_privilege('anon','public.list_my_complaints()','EXECUTE'),'signed out: cannot list');
SELECT ok(NOT has_table_privilege('authenticated','public.complaints','SELECT'),'nobody reads the table directly');
SELECT ok(NOT has_table_privilege('authenticated','public.complaints','INSERT'),'nor writes it');
SELECT ok(NOT has_table_privilege('anon','public.complaints','SELECT'),'signed out neither');

-- ---------------------------------------------------------------- sending
SELECT pg_temp.as_user(2);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.submit_complaint('payment','too short')$$,'P0001','INVALID_VALUE','nine characters are too few');
SELECT throws_ok($$SELECT public.submit_complaint('payment',repeat('x',2001))$$,'P0001','INVALID_VALUE','2,001 are too many');
SELECT throws_ok($$SELECT public.submit_complaint('weather','It rains all day long')$$,'P0001','INVALID_VALUE','unknown category');
SELECT throws_ok($$SELECT public.submit_complaint(NULL,'It rains all day long')$$,'P0001','INVALID_VALUE','no category');
SELECT throws_ok($$SELECT public.submit_complaint('item','About a booking of others',gen_random_uuid())$$,
    'P0001','NOT_ALLOWED','only an own booking can be named');
INSERT INTO got SELECT 'first', public.submit_complaint('payment','  My refund never arrived.  ');
RESET ROLE;
SELECT ok((SELECT j->>'number' ~ '^C-20[0-9]{2}-[0-9]{5,}$' FROM got WHERE name='first'),'it has a number at once');
SELECT is((SELECT j->>'status' FROM got WHERE name='first'),'received','its status is received');
SELECT is((SELECT (j->>'due_at')::TIMESTAMPTZ - (j->>'created_at')::TIMESTAMPTZ FROM got WHERE name='first'),
    INTERVAL '15 days','the deadline is the setting');
SELECT is((SELECT j->>'description' FROM got WHERE name='first'),'My refund never arrived.','the text is trimmed');
SELECT is(pg_temp.events(2),'complaint_received','the user gets a confirmation');
SELECT is(pg_temp.events(1),'complaint_submitted','the admin is told');
SELECT is((SELECT count(*)::INTEGER FROM public.notification_deliveries d JOIN public.notifications n ON n.id=d.notification_id
    WHERE n.event='complaint_received' AND d.channel='email' AND n.user_id='a2700000-0000-0000-0000-000000000002'),1,
    'and an e-mail confirmation is queued');
SELECT is(public.submit_complaint('payment','My refund never arrived.')->>'number',(SELECT j->>'number' FROM got WHERE name='first'),
    'sending it again returns the same complaint');
SELECT is((SELECT count(*)::INTEGER FROM public.complaints WHERE user_id='a2700000-0000-0000-0000-000000000002'),1,'and makes no second one');

-- A later change of the setting leaves given deadlines alone.
UPDATE public.app_settings SET value='7' WHERE key='complaint_response_days';
INSERT INTO got SELECT 'second', public.submit_complaint('item','The drill was broken.');
SELECT is((SELECT (j->>'due_at')::TIMESTAMPTZ - (j->>'created_at')::TIMESTAMPTZ FROM got WHERE name='second'),
    INTERVAL '7 days','a new complaint gets the new deadline');
SELECT is((SELECT due_at-created_at FROM public.complaints WHERE number=(SELECT j->>'number' FROM got WHERE name='first')),
    INTERVAL '15 days','an old one keeps its own');

SELECT public.submit_complaint('other','Another complaint number ' || n) FROM generate_series(3,5) n;
SELECT throws_ok($$SELECT public.submit_complaint('other','One more complaint here')$$,'P0001','RATE_LIMITED','five open ones at most');

-- ---------------------------------------------------------------- reading
SELECT is(jsonb_array_length(public.list_my_complaints()),5,'the user sees the own complaints');
SELECT ok(NOT (public.list_my_complaints()->0 ? 'closed_by_name'),'without the name of an admin');
SELECT pg_temp.as_user(3);
SELECT is(public.list_my_complaints(),'[]'::JSONB,'somebody else sees none of them');
SELECT throws_ok($$SELECT public.admin_list_complaints()$$,'P0001','NOT_ADMIN','the full list is for admins');
SELECT throws_ok($$SELECT public.admin_update_complaint((SELECT id FROM public.complaints LIMIT 1),'resolved','My own answer')$$,
    'P0001','NOT_ADMIN','a user cannot answer');
UPDATE public.profiles SET status='suspended' WHERE id='a2700000-0000-0000-0000-000000000003';
SELECT lives_ok($$SELECT public.submit_complaint('account','I was suspended without a reason.')$$,'a suspended user can complain');
UPDATE public.profiles SET status='deleted' WHERE id='a2700000-0000-0000-0000-000000000003';
SELECT throws_ok($$SELECT public.submit_complaint('account','I am not here any more.')$$,'P0001','ACCOUNT_RESTRICTED','a deleted one cannot');

-- ---------------------------------------------------------------- answering
SELECT pg_temp.as_user(1);
SELECT ok(jsonb_array_length(public.admin_list_complaints()) >= 6,'the admin sees every open complaint');
SELECT ok((SELECT bool_and(d >= coalesce(p, d)) FROM (SELECT (e->>'due_at')::TIMESTAMPTZ AS d,
    lag((e->>'due_at')::TIMESTAMPTZ) OVER (ORDER BY o) AS p FROM jsonb_array_elements(public.admin_list_complaints()) WITH ORDINALITY x(e,o)) y),
    'the nearest deadline comes first');
CREATE FUNCTION pg_temp.act(p_status TEXT, p_answer TEXT) RETURNS TEXT LANGUAGE sql AS $$
    SELECT format('SELECT public.admin_update_complaint(%L,%L,%L)', (SELECT j->>'id' FROM got WHERE name='first'), p_status, p_answer); $$;
SELECT throws_ok(pg_temp.act('resolved',NULL),'P0001','NOTE_REQUIRED','closing needs an answer');
SELECT throws_ok(pg_temp.act('received',NULL),'P0001','INVALID_VALUE','it cannot go back');
SELECT throws_ok(pg_temp.act('in_review','Not yet an answer'),'P0001','INVALID_VALUE','no answer while it is in review');
SELECT throws_ok($$SELECT public.admin_update_complaint(gen_random_uuid(),'in_review')$$,'P0001','NOT_FOUND','unknown complaint');
SELECT lives_ok(pg_temp.act('in_review',NULL),'an admin takes it in review');
SELECT throws_ok(pg_temp.act('in_review',NULL),'P0001','INVALID_STATE','only once');
SELECT lives_ok(pg_temp.act('resolved','We paid it today.'),'and answers it');
SELECT throws_ok(pg_temp.act('rejected','Changed our mind'),'P0001','INVALID_STATE','a closed complaint is final');
SELECT is((SELECT count(*)::INTEGER FROM public.audit_log WHERE action='update_complaint'
    AND target_id=(SELECT j->>'number' FROM got WHERE name='first')),2,'both steps are audited');
SELECT is(jsonb_array_length(jsonb_path_query_array(public.admin_list_complaints(FALSE),'$[*] ? (@.answer == "We paid it today.")')),1,
    'it moves to the closed list');
SELECT pg_temp.as_user(2);
SELECT is((SELECT e->>'answer' FROM jsonb_array_elements(public.list_my_complaints()) e WHERE e->>'status'='resolved'),
    'We paid it today.','the user reads the answer');
SELECT is(pg_temp.events(2),'complaint_answered,complaint_in_review,complaint_received,complaint_received,complaint_received,complaint_received,complaint_received',
    'and was told about each step');

-- ---------------------------------------------------------------- setting and alert
SELECT throws_ok($$UPDATE public.app_settings SET value='0' WHERE key='complaint_response_days'$$,'P0001','INVALID_VALUE','at least one day');
SELECT throws_ok($$UPDATE public.app_settings SET value='1.5' WHERE key='complaint_response_days'$$,'P0001','INVALID_VALUE','whole days');
SELECT is(pg_temp.alert()->>'level','warn','open complaints show in the daily check');
UPDATE public.complaints SET due_at=NOW()-INTERVAL '1 minute' WHERE number=(SELECT j->>'number' FROM got WHERE name='second');
SELECT is(pg_temp.alert()->>'level','fail','a missed deadline fails it');

SELECT * FROM finish();
ROLLBACK;

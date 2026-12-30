-- Long lists page by page, access rules after they were rewritten for speed, and the indexes. Requests that run at the same
-- time are tested by tools/sql_standalone/check_mode_switch.py; the times by tools/sql_standalone/speed_check.py.
-- assertions: 67
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET search_path = public, extensions;
SELECT no_plan();

-- 1 admin, 2 Owner, 3 Renter, 4 stranger, 5 suspended.
INSERT INTO auth.users(id,email,raw_user_meta_data)
 SELECT ('a5100000-0000-0000-0000-00000000000' || n)::UUID, 'list-' || n || '@test.invalid',
   jsonb_build_object('display_name', (ARRAY['Asha Admin','Olga Owner','Ravi Renter','Sunil Stranger','Sam Suspended'])[n])
 FROM generate_series(1,5) n;
UPDATE public.profiles SET role='admin' WHERE id='a5100000-0000-0000-0000-000000000001';
UPDATE public.profiles SET kyc_status='verified' WHERE id::TEXT LIKE 'a5100000%' AND right(id::TEXT,1) IN ('2','3','4','5');
UPDATE public.profiles SET status='suspended' WHERE id='a5100000-0000-0000-0000-000000000005';
DELETE FROM public.app_settings WHERE key='admin_two_step_required';
INSERT INTO public.app_settings(key,value) VALUES ('return_grace_hours','24') ON CONFLICT (key) DO UPDATE SET value=EXCLUDED.value;

CREATE FUNCTION pg_temp.u(p_n INTEGER) RETURNS UUID LANGUAGE sql AS $$ SELECT ('a5100000-0000-0000-0000-00000000000' || p_n)::UUID; $$;
CREATE FUNCTION pg_temp.as_user(p_n INTEGER) RETURNS VOID LANGUAGE sql AS $$
    SELECT set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(p_n), 'role', 'authenticated')::TEXT, TRUE); $$;

-- History is written directly, so the triggers that guard each step of a booking are off while it is filled.
ALTER TABLE public.items DISABLE TRIGGER USER;
ALTER TABLE public.bookings DISABLE TRIGGER USER;
ALTER TABLE public.booking_payments DISABLE TRIGGER USER;
ALTER TABLE public.ledger_entries DISABLE TRIGGER USER;
ALTER TABLE public.handover_records DISABLE TRIGGER USER;
ALTER TABLE public.reviews DISABLE TRIGGER USER;
ALTER TABLE public.reports DISABLE TRIGGER USER;
ALTER TABLE public.complaints DISABLE TRIGGER USER;
ALTER TABLE public.payment_intents DISABLE TRIGGER USER;
ALTER TABLE public.booking_messages DISABLE TRIGGER USER;
ALTER TABLE public.message_reports DISABLE TRIGGER USER;
INSERT INTO public.items(id,lender_id,title,daily_rate,declared_value,pickup_area,status,category,condition,photo_paths)
 SELECT ('b5100000-0000-0000-0000-00000000000' || n)::UUID, pg_temp.u(2), 'Tent ' || n,100,2000,'Patan, Lalitpur',
   (ARRAY['active','paused','active'])[n],'camping','good',ARRAY['x/a.jpg'] FROM generate_series(1,3) n;
UPDATE public.items SET deleted_at=NOW() WHERE id='b5100000-0000-0000-0000-000000000003';
-- 48 bookings of four per moment, so that a page often ends between two rows of the same time.
INSERT INTO public.bookings(id,item_id,lender_id,borrower_id,start_date,end_date,commission_rate,deposit_rate,status,created_at,updated_at,
  agreed_daily_rate,declared_value_snapshot,rental_fee,deposit_amount,commission_amount,lender_earning,snapshot_recorded_at,returned_at)
 SELECT ('c5100000-0000-0000-0000-0000000000' || lpad(n::TEXT,2,'0'))::UUID,'b5100000-0000-0000-0000-000000000001',pg_temp.u(2),pg_temp.u(3),
   CURRENT_DATE-n*7-10,CURRENT_DATE-n*7-10,0.1,0.2,
   (ARRAY['requested','declined','expired','cancelled','renter_accepted','awaiting_payment','payment_submitted','payment_verified',
     'handed_over','returned','completed','disputed'])[1+n%12],
   NOW()-(n/4)*INTERVAL '1 day',NOW()-(n/4)*INTERVAL '1 day',100,2000,100,400,10,90,NOW(),
   CASE WHEN n%12 IN (9,10) THEN (CURRENT_DATE-n*7-10)::TIMESTAMP END
 FROM generate_series(1,48) n;
INSERT INTO public.booking_payments(booking_id,submitted_by,proof_path,reference,status,channel)
 SELECT id,borrower_id,'x/' || id,'REF','submitted','bank' FROM public.bookings WHERE id::TEXT LIKE 'c5100000%' AND status='payment_submitted';
INSERT INTO public.ledger_entries(booking_id,user_id,kind,amount,status,created_at,paid_at,reference)
 SELECT b.id,CASE k WHEN 'lender_earning' THEN b.lender_id ELSE b.borrower_id END,k,CASE k WHEN 'lender_earning' THEN 90 ELSE 400 END,
   CASE WHEN n%2=0 THEN 'due' ELSE 'paid' END,b.created_at,CASE WHEN n%2=1 THEN NOW()-n*INTERVAL '1 hour' END,CASE WHEN n%2=1 THEN 'PAID' END
 FROM (SELECT *,row_number() OVER (ORDER BY id) AS n FROM public.bookings WHERE id::TEXT LIKE 'c5100000%' AND status IN ('completed','cancelled')) b,
   unnest(ARRAY['lender_earning','deposit_refund']) k;
-- One of the four returned bookings has an issue.
INSERT INTO public.handover_records(booking_id,stage,recorded_by,item_photo_paths,no_issues)
 SELECT id,'return',lender_id,ARRAY['x/r.jpg'],id<>'c5100000-0000-0000-0000-000000000009' FROM public.bookings
 WHERE id::TEXT LIKE 'c5100000%' AND status='returned';
INSERT INTO public.reviews(booking_id,reviewer_id,target_user_id,comment,rating,reviewer_role,created_at)
 SELECT id,borrower_id,lender_id,'Good',4,'borrower',NOW() FROM public.bookings WHERE id::TEXT LIKE 'c5100000%' AND status IN ('completed','returned');
INSERT INTO public.reports(reporter_id,item_id,reason,created_at) SELECT pg_temp.u(3),'b5100000-0000-0000-0000-000000000001','Report ' || n,
   NOW()-(n/3)*INTERVAL '1 hour' FROM generate_series(1,8) n;
INSERT INTO public.complaints(number,user_id,category,description,due_at)
 SELECT 'T51-' || n,pg_temp.u(3),'other','A complaint that is long enough',NOW()+(n/3)*INTERVAL '1 day' FROM generate_series(1,8) n;
INSERT INTO public.payment_intents(booking_id,borrower_id,transaction_uuid,amount,status,created_at,expires_at)
 SELECT ('c5100000-0000-0000-0000-00000000000' || n)::UUID,pg_temp.u(3),'speed-test-' || n,500,'expired',NOW()-(n/3)*INTERVAL '1 hour',NOW() FROM generate_series(1,8) n;
INSERT INTO public.booking_messages(booking_id,sender_id,body,client_id)
 SELECT 'c5100000-0000-0000-0000-000000000007',pg_temp.u(3),'Message ' || n,gen_random_uuid() FROM generate_series(1,8) n;
INSERT INTO public.message_reports(message_id,reporter_id,reason,created_at)
 SELECT id,pg_temp.u(2),'Rude',NOW() FROM public.booking_messages WHERE booking_id='c5100000-0000-0000-0000-000000000007';
INSERT INTO public.notifications(user_id,event,created_at) SELECT pg_temp.u(4),'welcome',NOW()-(n/3)*INTERVAL '1 hour' FROM generate_series(1,8) n;

-- Reads a whole list in pages of three, as the apps do, and gives the ids in the order they came.
CREATE FUNCTION pg_temp.walk(p_call TEXT) RETURNS TEXT[] LANGUAGE plpgsql AS $$
DECLARE v_page JSONB; v_after TEXT; v_ids TEXT[] := '{}'; v_rounds INTEGER := 0;
BEGIN
    LOOP
        EXECUTE 'SELECT public.' || p_call INTO v_page USING 3, v_after;
        EXIT WHEN jsonb_array_length(v_page) = 0 OR v_rounds > 100;
        v_ids := v_ids || ARRAY(SELECT pg_temp.row_id(e) FROM jsonb_array_elements(v_page) WITH ORDINALITY x(e,o) ORDER BY o);
        v_after := v_page->-1->>'cursor';
        v_rounds := v_rounds + 1;
    END LOOP;
    RETURN v_ids;
END; $$;
CREATE FUNCTION pg_temp.row_id(e JSONB) RETURNS TEXT LANGUAGE sql AS $$
    SELECT coalesce(e->'booking'->>'id',e->>'id',e->>'intent_id',e->>'ledger_id',e->>'booking_id'); $$;
CREATE FUNCTION pg_temp.whole(p_call TEXT) RETURNS TEXT[] LANGUAGE plpgsql AS $$
DECLARE v_all JSONB;
BEGIN
    EXECUTE 'SELECT public.' || p_call INTO v_all USING 500, NULL::TEXT;
    RETURN ARRAY(SELECT pg_temp.row_id(e) FROM jsonb_array_elements(v_all) WITH ORDINALITY x(e,o) ORDER BY o);
END; $$;

GRANT EXECUTE ON FUNCTION pg_temp.u(INTEGER), pg_temp.as_user(INTEGER), pg_temp.walk(TEXT), pg_temp.row_id(JSONB), pg_temp.whole(TEXT) TO authenticated;

-- ---------------------------------------------------------------- page by page
SET LOCAL ROLE authenticated;
SELECT pg_temp.as_user(1);
SELECT is(pg_temp.walk(c),pg_temp.whole(c),'page by page gives the whole list in the same order: ' || c)
 FROM unnest(ARRAY['admin_list_bookings(NULL,$1,$2)','admin_list_bookings(NULL,$1,$2,TRUE)',
  $$admin_list_bookings(ARRAY['requested','declined'],$1,$2)$$,'admin_list_ledger(NULL,$1,$2)',$$admin_list_ledger('due',$1,$2)$$,
  $$admin_list_ledger('paid',$1,$2,TRUE)$$,$$admin_list_cases('handover',$1,$2)$$,$$admin_list_cases('settle',$1,$2)$$,
  $$admin_list_cases('disputes',$1,$2)$$,$$admin_list_cases('closed',$1,$2)$$,'admin_list_users(NULL,$1,$2)',
  $$admin_list_users('list',$1,$2)$$,$$admin_list_reports('open',$1,$2)$$,$$admin_list_reports('all',$1,$2,FALSE)$$,
  $$admin_list_message_reports('open',$1,$2)$$,$$admin_list_message_reports(NULL,$1,$2,FALSE)$$,'admin_list_reviews(FALSE,$1,$2)',
  'admin_list_gateway_payments(NULL,$1,$2)',$$admin_list_gateway_payments('expired',$1,$2)$$,'admin_list_complaints(TRUE,$1,$2)']) c;
SELECT is((SELECT array_agg(c) FROM unnest(ARRAY[$$admin_list_cases('handover',$1,$2)$$,$$admin_list_cases('closed',$1,$2)$$,$$admin_list_ledger('paid',$1,$2)$$,
  'admin_list_reviews(FALSE,$1,$2)','admin_list_reports(NULL,$1,$2)','admin_list_message_reports(NULL,$1,$2)','admin_list_gateway_payments(NULL,$1,$2)',
  'admin_list_complaints(TRUE,$1,$2)','admin_list_users(NULL,$1,$2)']) c WHERE cardinality(pg_temp.walk(c))<4),NULL,'each of these needed more than one page');
SELECT is((SELECT count(DISTINCT x)::INTEGER FROM unnest(pg_temp.walk('admin_list_bookings(NULL,$1,$2)')) x WHERE x LIKE 'c5100000%'),48,
 'every booking is reached exactly once');
SELECT is(cardinality(pg_temp.walk('admin_list_bookings(NULL,$1,$2)')),(SELECT count(*)::INTEGER FROM public.bookings WHERE snapshot_recorded_at IS NOT NULL),
 'no more and no fewer than the table holds');
SELECT is(cardinality(pg_temp.whole($$admin_list_bookings(ARRAY['declined','declined'],$1,$2)$$)),
 cardinality(pg_temp.whole($$admin_list_bookings(ARRAY['declined'],$1,$2)$$)),'a status named twice does not double its rows');
SELECT ok((SELECT bool_and(a>=b) FROM (SELECT (e->'booking'->>'created_at')::TIMESTAMPTZ a, lag((e->'booking'->>'created_at')::TIMESTAMPTZ) OVER (ORDER BY o) b
 FROM jsonb_array_elements(public.admin_list_bookings()) WITH ORDINALITY x(e,o)) y),'orders: what waits longest comes first');
SELECT ok((SELECT bool_and(a<=b) FROM (SELECT (e->'booking'->>'created_at')::TIMESTAMPTZ a, lag((e->'booking'->>'created_at')::TIMESTAMPTZ) OVER (ORDER BY o) b
 FROM jsonb_array_elements(public.admin_list_bookings(NULL,200,NULL,TRUE)) WITH ORDINALITY x(e,o)) y),'or the newest first when asked');
SELECT ok((SELECT bool_and(a<=b) FROM (SELECT (e->>'paid_at')::TIMESTAMPTZ a, lag((e->>'paid_at')::TIMESTAMPTZ) OVER (ORDER BY o) b
 FROM jsonb_array_elements(public.admin_list_ledger('paid',200,NULL,TRUE)) WITH ORDINALITY x(e,o)) y),'paid rows: the last payment first');
SELECT is((SELECT array_agg(x ORDER BY x) FROM unnest(pg_temp.whole($$admin_list_cases('settle',$1,$2)$$)) x WHERE x LIKE 'c5100000%'),
 ARRAY['c5100000-0000-0000-0000-000000000021','c5100000-0000-0000-0000-000000000033','c5100000-0000-0000-0000-000000000045'],'returns without an issue are ready to settle');
SELECT ok('c5100000-0000-0000-0000-000000000009'=ANY(pg_temp.whole($$admin_list_cases('disputes',$1,$2)$$)),'the return with an issue needs a decision');
SELECT is(jsonb_array_length(public.admin_list_bookings(NULL,0)),1,'at least one row');
SELECT ok(jsonb_array_length(public.admin_list_bookings(NULL,NULL))>=48,'no limit sent means the usual size');

-- A row that moves on between two pages does not break the next page.
CREATE TEMP TABLE place AS SELECT public.admin_list_ledger('due',2)->-1 AS r;
CREATE TEMP TABLE rest AS SELECT pg_temp.whole($$admin_list_ledger('due',$1,$2)$$) AS ids;
SELECT lives_ok($$SELECT public.admin_mark_ledger_paid((SELECT (r->>'id')::UUID FROM place),'PAID-IN-BETWEEN')$$,'the last row of a page is paid');
SELECT is((SELECT array_agg(pg_temp.row_id(e) ORDER BY o) FROM jsonb_array_elements(public.admin_list_ledger('due',500,(SELECT r->>'cursor' FROM place))) WITH ORDINALITY x(e,o)),
 (SELECT ids[3:] FROM rest),'the next page goes on where the last one ended');

SELECT is(public.admin_ledger_totals('due'),(SELECT jsonb_build_object('rows',count(*),'earnings',coalesce(sum(amount) FILTER (WHERE kind='lender_earning'),0),
  'refunds',coalesce(sum(amount) FILTER (WHERE kind='deposit_refund'),0)) FROM public.ledger_entries WHERE status='due'),'the sums cover every row');
SELECT throws_ok($$SELECT public.admin_ledger_totals(NULL)$$,'P0001','INVALID_VALUE','the sums need a status');

SELECT throws_ok(format('SELECT public.admin_list_bookings(NULL,10,%L)',c),'P0001','INVALID_VALUE','a made-up place is refused: ' || c)
 FROM unnest(ARRAY['','abc','2026-13-45T00:00:00.000000Z|00000000-0000-0000-0000-000000000000','2026-01-01T00:00:00.000000Z|------------------------------------',
  $$2026-01-01T00:00:00.000000Z|00000000-0000-0000-0000-000000000000' OR TRUE$$]) c;

-- ---------------------------------------------------------------- the lists of an Owner
SELECT pg_temp.as_user(2);
SELECT is(pg_temp.walk(c),pg_temp.whole(c),'the Owner, page by page: ' || c)
 FROM unnest(ARRAY['list_renter_inbox($1,$2)',$$list_renter_inbox($1,$2,ARRAY['handed_over','returned'])$$,'list_my_earnings($1,$2)']) c;
SELECT is(cardinality(pg_temp.walk('list_renter_inbox($1,$2)')),48,'every request is reached');
SELECT is(public.list_renter_inbox(p_booking_id => 'c5100000-0000-0000-0000-000000000040')->0->'booking'->>'id','c5100000-0000-0000-0000-000000000040',
 'one old booking is found without reading the list');
SELECT is((SELECT jsonb_object_agg(s,n) FROM (SELECT CASE e->>'status' WHEN 'on_hold' THEN 'on_hold' ELSE e->>'status' END s,sum((e->>'amount')::NUMERIC) n
 FROM jsonb_array_elements(public.list_my_earnings(500)) e GROUP BY 1) x),public.get_my_earning_totals(),'the three sums cover the whole list');
SELECT throws_ok($$SELECT public.admin_list_bookings(NULL,10,NULL,TRUE)$$,'P0001','NOT_ADMIN','the admin lists stay closed');
SELECT throws_ok($$SELECT public.admin_ledger_totals('due')$$,'P0001','NOT_ADMIN','and so do the sums');
SELECT pg_temp.as_user(4);
SELECT is(jsonb_array_length(public.list_renter_inbox(p_booking_id => 'c5100000-0000-0000-0000-000000000040')),0,'a stranger does not find it');
SELECT is(public.get_my_earning_totals(),'{"on_hold":0,"due":0,"paid":0}'::JSONB,'nothing earned is three zeros');
SELECT is(pg_temp.walk('list_my_notifications($1,NULL,$2)'),pg_temp.whole('list_my_notifications($1,NULL,$2)'),'notifications, page by page');
SELECT ok(cardinality(pg_temp.walk('list_my_notifications($1,NULL,$2)'))>=8,'also those of the same moment');
SELECT pg_temp.as_user(5);
SELECT throws_ok('SELECT public.get_my_earning_totals()','P0001','ACCOUNT_RESTRICTED','a suspended person gets no sums');
RESET ROLE;
SELECT ok(NOT has_function_privilege('anon','public.get_my_earning_totals()','EXECUTE'),'nor does a signed-out visitor');

-- ---------------------------------------------------------------- access rules: once per query, same result
SELECT is((SELECT array_agg(tablename || '.' || policyname ORDER BY 1) FROM pg_policies WHERE schemaname='public'
  AND regexp_replace(coalesce(qual,'') || coalesce(with_check,''),'SELECT (auth\.uid|is_admin|is_active_user|can_rent)\(\)','','g')
   ~ '(auth\.uid|is_admin|is_active_user|can_rent)\(\)'),NULL,'no rule looks the person up again for every row');
SELECT is((SELECT array_agg(DISTINCT p.tablename::TEXT) FROM pg_policies p JOIN pg_policies q ON q.schemaname=p.schemaname AND q.tablename=p.tablename
  AND q.cmd=p.cmd AND q.policyname<>p.policyname AND q.roles && p.roles WHERE p.schemaname='public' AND p.permissive='PERMISSIVE'),NULL,
 'one rule per table, action and role');

-- What each person may read, worked out from the tables themselves.
CREATE FUNCTION pg_temp.sees(p_n INTEGER) RETURNS JSONB LANGUAGE sql AS $$
    SELECT pg_temp.as_user(p_n);
    SELECT jsonb_build_object('bookings',(SELECT count(*) FROM public.bookings WHERE id::TEXT LIKE 'c5100000%'),
      'ledger',(SELECT count(*) FROM public.ledger_entries WHERE booking_id::TEXT LIKE 'c5100000%'),
      'payments',(SELECT count(*) FROM public.booking_payments WHERE booking_id::TEXT LIKE 'c5100000%'),
      'messages',(SELECT count(*) FROM public.booking_messages WHERE booking_id::TEXT LIKE 'c5100000%'),
      'reviews',(SELECT count(*) FROM public.reviews WHERE booking_id::TEXT LIKE 'c5100000%'),
      'reports',(SELECT count(*) FROM public.reports WHERE item_id::TEXT LIKE 'b5100000%'),
      'people',(SELECT count(*) FROM public.profiles WHERE id::TEXT LIKE 'a5100000%'),
      'items',(SELECT array_agg(right(id::TEXT,1) ORDER BY id) FROM public.items WHERE id::TEXT LIKE 'b5100000%')); $$;
CREATE FUNCTION pg_temp.expected(b INTEGER,l INTEGER,p INTEGER,m INTEGER,v INTEGER,r INTEGER,w INTEGER,i TEXT[]) RETURNS JSONB LANGUAGE sql AS $$
    SELECT jsonb_build_object('bookings',b,'ledger',l,'payments',p,'messages',m,'reviews',v,'reports',r,'people',w,'items',i); $$;
GRANT EXECUTE ON FUNCTION pg_temp.sees(INTEGER), pg_temp.expected(INTEGER,INTEGER,INTEGER,INTEGER,INTEGER,INTEGER,INTEGER,TEXT[]) TO authenticated;
SET LOCAL ROLE authenticated;
SELECT is(pg_temp.sees(1),pg_temp.expected(48,16,4,8,8,8,5,'{1,2,3}'),'an admin reads everything');
SELECT is(pg_temp.sees(2),pg_temp.expected(48,8,0,8,8,0,1,'{1,2}'),'the Owner: own bookings, earnings and listings, not the deleted one');
SELECT is(pg_temp.sees(3),pg_temp.expected(48,8,4,8,8,8,1,'{1}'),'the Renter: own bookings, refunds, payments and reports');
SELECT is(pg_temp.sees(4),pg_temp.expected(0,0,0,0,0,0,1,'{1}'),'a stranger: only public listings');
SELECT is(pg_temp.sees(5),pg_temp.expected(0,0,0,0,0,0,1,'{1}'),'a suspended person the same');
UPDATE public.profiles SET display_name='Changed' WHERE id=pg_temp.u(5);
UPDATE public.profiles SET display_name='Changed' WHERE id=pg_temp.u(2);
SELECT throws_ok(format($$INSERT INTO public.reports(reporter_id,item_id,reason) VALUES (%L,'b5100000-0000-0000-0000-000000000001','x')$$,pg_temp.u(5)),
 '42501',NULL,'a suspended person writes nothing');
RESET ROLE;
SELECT is((SELECT count(*)::INTEGER FROM public.profiles WHERE display_name='Changed'),0,'nor changes a profile, and nobody changes the profile of somebody else');
SELECT set_config('request.jwt.claims','',TRUE);
SET LOCAL ROLE anon;
SELECT is((SELECT array_agg(right(id::TEXT,1)) FROM public.items WHERE id::TEXT LIKE 'b5100000%'),'{1}','a signed-out visitor sees public listings, as before');
RESET ROLE;

-- ---------------------------------------------------------------- the indexes that keep the times low
SELECT is((SELECT array_agg(i ORDER BY i) FROM unnest(ARRAY['items_newest','items_price','items_category_newest','items_title_words','bookings_borrower_newest',
 'bookings_lender_newest','bookings_status_newest','bookings_running','bookings_completed','ledger_user_newest','ledger_status_date','profiles_newest',
 'kyc_waiting','bookings_item']) i WHERE to_regclass('public.' || i) IS NULL),NULL,'every index of the plan is there');

-- ---------------------------------------------------------------- the prohibited items check over all listings
UPDATE public.items SET title='Old CAR, red' WHERE id='b5100000-0000-0000-0000-000000000001';
UPDATE public.items SET title='Toy car', status='active', deleted_at=NULL WHERE id='b5100000-0000-0000-0000-000000000002';
UPDATE public.items SET title='Air-gun', deleted_at=NULL WHERE id='b5100000-0000-0000-0000-000000000003';
UPDATE public.prohibited_items SET active=TRUE WHERE words && ARRAY['car','air gun'];
SELECT is((SELECT array_agg(right(id::TEXT,1) ORDER BY id) FROM rental_private.prohibited_listings() WHERE id::TEXT LIKE 'b5100000%'),'{1,3}',
 'finds a word and a phrase, and keeps the exception');
SELECT is((SELECT count(*) FROM rental_private.prohibited_listings()),
 (SELECT count(*) FROM public.items WHERE status='active' AND rental_private.prohibited_match(title) IS NOT NULL),'exactly what the check of one listing finds');

SELECT * FROM finish();
ROLLBACK;

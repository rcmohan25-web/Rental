-- Speed for 100,000 accounts, contract v2.15 (docs/adr/ADR-005). The rules do not change:
-- 1. indexes for Explore, search and the long lists;
-- 2. booking requests for different listings no longer wait for each other;
-- 3. access rules look up the signed-in person once per query instead of once per row;
-- 4. long lists continue page by page, so no row is out of reach.

-- ---------------------------------------------------------------- 1. indexes
-- Finds a part of a word (ILIKE '%tent%') without reading every row.
CREATE EXTENSION IF NOT EXISTS pg_trgm WITH SCHEMA extensions;

CREATE INDEX items_newest ON public.items(created_at, id) WHERE status = 'active' AND deleted_at IS NULL;
CREATE INDEX items_price ON public.items(daily_rate, id) WHERE status = 'active' AND deleted_at IS NULL;
CREATE INDEX items_category_newest ON public.items(category, created_at, id) WHERE status = 'active' AND deleted_at IS NULL;
CREATE INDEX items_title_words ON public.items USING gin (title extensions.gin_trgm_ops) WHERE status = 'active' AND deleted_at IS NULL;
DROP INDEX public.items_explore_idx;

CREATE INDEX bookings_borrower_newest ON public.bookings(borrower_id, created_at, id);
CREATE INDEX bookings_lender_newest ON public.bookings(lender_id, created_at, id);
DROP INDEX public.bookings_borrower_idx, public.bookings_lender_idx;
CREATE INDEX bookings_status_newest ON public.bookings(status, created_at, id);
CREATE INDEX bookings_running ON public.bookings(end_date, id) WHERE status IN ('payment_verified', 'handed_over', 'returned', 'disputed');
CREATE INDEX bookings_completed ON public.bookings(updated_at, id) WHERE status = 'completed';

CREATE INDEX booking_payments_booking ON public.booking_payments(booking_id, submitted_at);
CREATE INDEX booking_payments_submitted_by ON public.booking_payments(submitted_by, submitted_at);
CREATE INDEX ledger_user_newest ON public.ledger_entries(user_id, created_at, id);
CREATE INDEX ledger_status_date ON public.ledger_entries(status, (coalesce(paid_at, created_at)), id);
CREATE INDEX payment_intents_status_newest ON public.payment_intents(status, created_at, id);

CREATE INDEX profiles_newest ON public.profiles(created_at, id);
CREATE INDEX profiles_name_words ON public.profiles USING gin (display_name extensions.gin_trgm_ops);
CREATE INDEX profile_private_phone_part ON public.profile_private USING gin (phone extensions.gin_trgm_ops);
CREATE INDEX kyc_waiting ON public.kyc_submissions(submitted_at, id) WHERE status = 'pending';

CREATE INDEX reviews_newest ON public.reviews(created_at, id);
CREATE INDEX reviews_reviewer ON public.reviews(reviewer_id);
CREATE INDEX reports_status_newest ON public.reports(status, created_at, id);
CREATE INDEX reports_open_item ON public.reports(item_id) WHERE status = 'open';
CREATE INDEX reports_open_person ON public.reports(reported_user_id) WHERE status = 'open';
CREATE INDEX reports_reporter ON public.reports(reporter_id);
DROP INDEX public.reports_open;
CREATE INDEX message_reports_status_newest ON public.message_reports(status, created_at, id);
CREATE INDEX complaints_closed ON public.complaints(closed_at, id) WHERE status IN ('resolved', 'rejected');
CREATE INDEX audit_log_action ON public.audit_log(action, id);

-- ---------------------------------------------------------------- 2. booking requests side by side
-- The same function; only its three locks are shared now. The listing itself stays locked exclusively, and
-- `prevent_double_booking` still refuses overlapping dates.
CREATE OR REPLACE FUNCTION rental_private.create_booking_request(p_item_id uuid, p_start_date date, p_end_date date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE i public.items; b public.bookings; v_rates JSONB; v_money JSONB; v_terms UUID[];
    v_expiry NUMERIC; v_min NUMERIC; v_mindep NUMERIC; v_hold NUMERIC; v_renter_terms UUID; v_version TEXT;
    v_standing TEXT; pp public.profile_private;
BEGIN
    IF NOT public.is_active_user() THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    IF NOT public.can_rent() THEN RAISE EXCEPTION 'KYC_REQUIRED'; END IF;
    IF p_start_date IS NULL OR p_end_date IS NULL OR NOT isfinite(p_start_date) OR NOT isfinite(p_end_date)
        OR p_end_date<p_start_date OR p_start_date<(NOW() AT TIME ZONE 'Asia/Kathmandu')::DATE
        THEN RAISE EXCEPTION 'INVALID_DATES'; END IF;
    SELECT * INTO i FROM public.items WHERE id=p_item_id FOR UPDATE;
    IF NOT FOUND OR i.status<>'active' OR i.deleted_at IS NOT NULL THEN RAISE EXCEPTION 'ITEM_UNAVAILABLE'; END IF;
    IF i.lender_id=auth.uid() THEN RAISE EXCEPTION 'OWN_ITEM'; END IF;
    -- Shared: both accounts keep their status until the end, and an Owner's other listings can be requested meanwhile.
    PERFORM 1 FROM public.profiles WHERE id IN (i.lender_id,auth.uid()) ORDER BY id FOR SHARE;
    IF EXISTS(SELECT 1 FROM public.profiles WHERE id IN(i.lender_id,auth.uid())
        AND (status<>'active' OR kyc_status NOT IN('pending','verified'))) THEN RAISE EXCEPTION 'KYC_REQUIRED'; END IF;
    IF EXISTS(SELECT 1 FROM public.bookings WHERE item_id=i.id AND status IN
        ('renter_accepted','awaiting_payment','payment_submitted','payment_verified','handed_over','returned','disputed')
        AND daterange(start_date,end_date,'[]') && daterange(p_start_date,p_end_date,'[]')) THEN RAISE EXCEPTION 'DATES_TAKEN'; END IF;
    IF EXISTS(SELECT 1 FROM public.bookings WHERE item_id=i.id AND borrower_id=auth.uid()
        AND status='requested' AND (expires_at IS NULL OR expires_at>NOW())
        AND start_date=p_start_date AND end_date=p_end_date) THEN RAISE EXCEPTION 'DUPLICATE_REQUEST'; END IF;
    -- Shared: requests do not wait for each other, only for a change of settings (624001) or terms (624002).
    PERFORM pg_catalog.pg_advisory_xact_lock_shared(624001);
    PERFORM pg_catalog.pg_advisory_xact_lock_shared(624002);
    SELECT jsonb_object_agg(key,value) INTO v_rates FROM public.app_settings;
    IF coalesce(jsonb_typeof(v_rates->'commission_rate'),'null')<>'number'
        OR coalesce(jsonb_typeof(v_rates->'deposit_rate'),'null')<>'number'
        OR coalesce(jsonb_typeof(v_rates->'min_deposit_amount'),'null')<>'number'
        OR coalesce(jsonb_typeof(v_rates->'request_expiry_hours'),'null')<>'number'
        OR coalesce(jsonb_typeof(v_rates->'min_declared_value'),'null')<>'number'
        OR coalesce(jsonb_typeof(v_rates->'auto_approve_orders'),'null')<>'boolean'
        THEN RAISE EXCEPTION 'SETTING_UNAVAILABLE'; END IF;
    v_expiry := (v_rates->>'request_expiry_hours')::NUMERIC;
    v_min := (v_rates->>'min_declared_value')::NUMERIC;
    v_mindep := (v_rates->>'min_deposit_amount')::NUMERIC;
    IF v_expiry<=0 OR v_min<0 OR v_min<>trunc(v_min)
        OR v_mindep<0 OR v_mindep<>trunc(v_mindep) OR v_mindep>v_min THEN RAISE EXCEPTION 'SETTING_UNAVAILABLE'; END IF;
    IF i.declared_value IS NULL OR i.declared_value<v_min THEN RAISE EXCEPTION 'INVALID_MONEY'; END IF;
    -- Build 1.4: the Renter's delivery fee is part of the snapshot.
    v_money := rental_private.calculate_money(p_end_date-p_start_date+1,i.daily_rate,i.declared_value,
        (v_rates->>'commission_rate')::NUMERIC,(v_rates->>'deposit_rate')::NUMERIC,v_mindep,i.delivery_fee);
    SELECT array_agg(id ORDER BY audience) INTO v_terms FROM public.terms_documents
        WHERE is_active AND status='published' AND published_at IS NOT NULL AND audience IN('general','borrower','renter');
    IF coalesce(cardinality(v_terms),0)<>3 THEN RAISE EXCEPTION 'TERMS_UNAVAILABLE'; END IF;
    INSERT INTO public.bookings(item_id,lender_id,borrower_id,start_date,end_date,commission_rate,deposit_rate,
        min_deposit_amount,agreed_daily_rate,declared_value_snapshot,rental_fee,deposit_amount,commission_amount,
        lender_earning,snapshot_recorded_at,terms_version_ids,expires_at,delivery_fee)
    VALUES(i.id,i.lender_id,auth.uid(),p_start_date,p_end_date,(v_rates->>'commission_rate')::NUMERIC,
        (v_rates->>'deposit_rate')::NUMERIC,v_mindep,i.daily_rate,i.declared_value,(v_money->>'rental_fee')::NUMERIC,
        (v_money->>'deposit_amount')::NUMERIC,(v_money->>'commission_amount')::NUMERIC,
        (v_money->>'lender_earning')::NUMERIC,NOW(),v_terms,NOW()+v_expiry*INTERVAL '1 hour',i.delivery_fee) RETURNING * INTO b;
    INSERT INTO public.booking_terms(booking_id,audience,terms_document_id)
        SELECT b.id,audience,id FROM public.terms_documents WHERE id=ANY(v_terms);
    PERFORM rental_private.require_booking_integrity(b.id);
    -- Build 1.4: the Borrower's saved address becomes the delivery address of this booking.
    SELECT * INTO pp FROM public.profile_private WHERE user_id=auth.uid();
    IF pp.address_text IS NOT NULL AND pp.address_lat IS NOT NULL THEN
        INSERT INTO public.booking_delivery(booking_id,address_text,latitude,longitude,note,updated_by)
            VALUES (b.id,pp.address_text,pp.address_lat,pp.address_lng,pp.address_note,auth.uid());
    END IF;
    -- Build 1.4: instant booking. The Renter's standing tick of this snapshot's renter terms is recorded as the
    -- acceptance of this booking; no admin approval (both IDs verified); online payment within the hold.
    SELECT bt.terms_document_id, t.version INTO v_renter_terms, v_version FROM public.booking_terms bt
        JOIN public.terms_documents t ON t.id=bt.terms_document_id WHERE bt.booking_id=b.id AND bt.audience='renter';
    SELECT s.app_version INTO v_standing FROM public.renter_standing_terms s
        WHERE s.user_id=i.lender_id AND s.terms_document_id=v_renter_terms;
    v_hold := CASE WHEN jsonb_typeof(v_rates->'payment_hold_minutes')='number'
        THEN (v_rates->>'payment_hold_minutes')::NUMERIC END;
    IF i.auto_accept AND v_standing IS NOT NULL AND v_hold IS NOT NULL
        AND coalesce(jsonb_typeof(v_rates->'gateway_payments'),'null')='boolean'
        AND (v_rates->>'gateway_payments')::BOOLEAN
        AND NOT EXISTS (SELECT 1 FROM public.profiles WHERE id IN (i.lender_id,auth.uid())
            AND (status<>'active' OR kyc_status<>'verified'))
        AND (NOT rental_private.phone_required() OR rental_private.has_phone(i.lender_id)) THEN
        INSERT INTO public.terms_acceptances(booking_id,user_id,role,terms_document_id,accepted_version,app_version)
            VALUES (b.id,i.lender_id,'renter',v_renter_terms,v_version,'auto-accept ' || v_standing);
        UPDATE public.bookings SET status='awaiting_payment', instant=TRUE,
            payment_hold_until=NOW()+v_hold*INTERVAL '1 minute' WHERE id=b.id;
        UPDATE public.bookings SET status='declined', decline_reason='dates_taken'
            WHERE item_id=b.item_id AND id<>b.id AND status='requested'
            AND daterange(start_date,end_date,'[]') && daterange(b.start_date,b.end_date,'[]');
    END IF;
    RETURN (SELECT to_jsonb(x) FROM public.bookings x WHERE x.id=b.id);
END;
$function$;

-- ---------------------------------------------------------------- 3. access rules
-- (SELECT auth.uid()) and (SELECT public.is_admin()) run once per query. Several rules for the same read are merged into
-- one with OR, which is what PostgreSQL did with them anyway. Who may read or write what stays the same.
ALTER POLICY settings_admin_read ON public.app_settings USING ((SELECT public.is_admin()));
ALTER POLICY audit_admin_read ON public.audit_log USING ((SELECT public.is_admin()));
ALTER POLICY booking_cases_admin_read ON public.booking_cases USING ((SELECT public.is_admin()));
ALTER POLICY damage_admin_read ON public.damage_reports USING ((SELECT public.is_admin()));
ALTER POLICY handover_admin_read ON public.handover_records USING ((SELECT public.is_admin()));
ALTER POLICY kyc_admin_read ON public.kyc_submissions USING ((SELECT public.is_admin()));

ALTER POLICY payments_read ON public.booking_payments
    USING (submitted_by = (SELECT auth.uid()) OR (SELECT public.is_admin()));
ALTER POLICY general_terms_acceptances_read ON public.general_terms_acceptances
    USING (user_id = (SELECT auth.uid()) OR (SELECT public.is_admin()));
ALTER POLICY ledger_read ON public.ledger_entries
    USING (user_id = (SELECT auth.uid()) OR (SELECT public.is_admin()));
ALTER POLICY reports_read ON public.reports
    USING (reporter_id = (SELECT auth.uid()) OR (SELECT public.is_admin()));
ALTER POLICY reviews_private_read ON public.reviews
    USING (reviewer_id = (SELECT auth.uid()) OR target_user_id = (SELECT auth.uid()) OR (SELECT public.is_admin()));
ALTER POLICY favourites_own_read ON public.favourites USING (user_id = (SELECT auth.uid()));
ALTER POLICY notifications_read ON public.notifications USING (user_id = (SELECT auth.uid()));
ALTER POLICY notifications_mark_read ON public.notifications
    USING (user_id = (SELECT auth.uid()) AND (SELECT public.is_active_user())) WITH CHECK (user_id = (SELECT auth.uid()));
ALTER POLICY reports_insert ON public.reports
    WITH CHECK (reporter_id = (SELECT auth.uid()) AND (SELECT public.is_active_user()));

ALTER POLICY private_profile_read ON public.profile_private
    USING (user_id = (SELECT auth.uid()) OR (SELECT public.is_admin()));
ALTER POLICY private_profile_insert ON public.profile_private
    WITH CHECK (user_id = (SELECT auth.uid()) AND (SELECT public.is_active_user()));
ALTER POLICY private_profile_update ON public.profile_private
    USING (user_id = (SELECT auth.uid()) AND (SELECT public.is_active_user())) WITH CHECK (user_id = (SELECT auth.uid()));

DROP POLICY profiles_select_admin ON public.profiles;
ALTER POLICY profiles_select_own ON public.profiles USING (id = (SELECT auth.uid()) OR (SELECT public.is_admin()));
ALTER POLICY profiles_select_own ON public.profiles RENAME TO profiles_read;
ALTER POLICY profiles_update_own ON public.profiles
    USING (id = (SELECT auth.uid()) AND (SELECT public.is_active_user())) WITH CHECK (id = (SELECT auth.uid()));

DROP POLICY bookings_select_admin ON public.bookings;
ALTER POLICY bookings_select_participants ON public.bookings
    USING (borrower_id = (SELECT auth.uid()) OR lender_id = (SELECT auth.uid()) OR (SELECT public.is_admin()));
ALTER POLICY bookings_select_participants ON public.bookings RENAME TO bookings_read;

DROP POLICY booking_messages_conversation_parties ON public.booking_messages;
ALTER POLICY booking_messages_parties ON public.booking_messages USING (
    (SELECT public.is_admin())
    OR EXISTS (SELECT 1 FROM public.bookings b WHERE b.id = booking_messages.booking_id
        AND (SELECT auth.uid()) IN (b.borrower_id, b.lender_id))
    OR EXISTS (SELECT 1 FROM public.conversations c WHERE c.id = booking_messages.conversation_id
        AND (SELECT auth.uid()) IN (c.owner_id, c.renter_id)));

-- Signed-out visitors may not call is_admin(), so they keep a rule of their own.
DROP POLICY items_admin_read ON public.items;
ALTER POLICY items_select_visible ON public.items TO anon USING (public.item_is_public(id));
CREATE POLICY items_read ON public.items FOR SELECT TO authenticated USING (
    (SELECT public.is_admin()) OR (lender_id = (SELECT auth.uid()) AND deleted_at IS NULL) OR public.item_is_public(id));
ALTER POLICY items_insert_own ON public.items WITH CHECK (lender_id = (SELECT auth.uid())
    AND (SELECT public.is_active_user()) AND (status <> 'active' OR (SELECT public.can_rent())));
ALTER POLICY items_update_own ON public.items
    USING (lender_id = (SELECT auth.uid()) AND deleted_at IS NULL AND (SELECT public.is_active_user()))
    WITH CHECK (lender_id = (SELECT auth.uid()) AND (status <> 'active' OR (SELECT public.can_rent())));

ALTER POLICY pickup_owner_read ON public.item_pickup_details USING ((SELECT public.is_admin()) OR EXISTS (
    SELECT 1 FROM public.items i WHERE i.id = item_pickup_details.item_id AND i.lender_id = (SELECT auth.uid())));
ALTER POLICY pickup_owner_insert ON public.item_pickup_details WITH CHECK ((SELECT public.is_active_user()) AND EXISTS (
    SELECT 1 FROM public.items i WHERE i.id = item_pickup_details.item_id AND i.lender_id = (SELECT auth.uid())));
ALTER POLICY pickup_owner_update ON public.item_pickup_details USING ((SELECT public.is_active_user()) AND EXISTS (
    SELECT 1 FROM public.items i WHERE i.id = item_pickup_details.item_id AND i.lender_id = (SELECT auth.uid())));

DROP POLICY terms_admin_read ON public.terms_documents;
DROP POLICY terms_history_read ON public.terms_documents;
ALTER POLICY terms_select_published ON public.terms_documents TO anon;
CREATE POLICY terms_read ON public.terms_documents FOR SELECT TO authenticated USING (
    status = 'published' OR (SELECT public.is_admin())
    OR EXISTS (SELECT 1 FROM public.booking_terms bt WHERE bt.terms_document_id = terms_documents.id));

-- ---------------------------------------------------------------- 4. lists, page by page
-- Every row of a list carries `cursor`: its place in the order. The next page starts after the last cursor shown, also when
-- that row has changed or is gone in the meantime. Clients pass it back as it is.
CREATE FUNCTION rental_private.page_cursor(p_at TIMESTAMPTZ, p_id UUID)
RETURNS TEXT LANGUAGE sql STABLE SET search_path = '' AS $$
    SELECT to_char(p_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"') || '|' || p_id;
$$;

-- Where a page starts; without a cursor before the first row (p_newest: the list runs backwards in time).
CREATE FUNCTION rental_private.page_start(p_after TEXT, p_newest BOOLEAN)
RETURNS TABLE (at TIMESTAMPTZ, id UUID) LANGUAGE plpgsql STABLE SET search_path = '' AS $$
BEGIN
    IF p_after IS NULL THEN
        at := CASE WHEN p_newest THEN 'infinity' ELSE '-infinity' END::TIMESTAMPTZ;
        id := CASE WHEN p_newest THEN 'ffffffff-ffff-ffff-ffff-ffffffffffff' ELSE '00000000-0000-0000-0000-000000000000' END::UUID;
    ELSIF p_after ~ '^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{6}Z\|[0-9a-f-]{36}$' THEN
        at := split_part(p_after, '|', 1)::TIMESTAMPTZ;
        id := split_part(p_after, '|', 2)::UUID;
    ELSE
        RAISE EXCEPTION 'INVALID_VALUE';
    END IF;
    RETURN NEXT;
EXCEPTION WHEN datetime_field_overflow OR invalid_datetime_format OR invalid_text_representation THEN
    RAISE EXCEPTION 'INVALID_VALUE';
END;
$$;

CREATE FUNCTION rental_private.page_size(p_limit INTEGER, p_default INTEGER)
RETURNS INTEGER LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
    SELECT least(greatest(coalesce(p_limit, p_default), 1), 500);
$$;

-- Orders: the longest waiting first, or the newest first for closed ones.
DROP FUNCTION public.admin_list_bookings(TEXT[]);
CREATE FUNCTION public.admin_list_bookings(p_statuses TEXT[] DEFAULT NULL, p_limit INTEGER DEFAULT 200,
    p_after TEXT DEFAULT NULL, p_newest BOOLEAN DEFAULT FALSE)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_limit INTEGER := rental_private.page_size(p_limit, 200); v_at TIMESTAMPTZ; v_id UUID; v_ids UUID[];
    -- One status at a time: its index already has the right order.
    v_statuses TEXT[] := coalesce(p_statuses, ARRAY['requested', 'declined', 'expired', 'cancelled', 'renter_accepted',
        'awaiting_payment', 'payment_submitted', 'payment_verified', 'handed_over', 'returned', 'completed', 'disputed']);
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    SELECT s.at, s.id INTO v_at, v_id FROM rental_private.page_start(p_after, p_newest) s;
    IF p_newest THEN
        v_ids := ARRAY(SELECT x.id FROM (SELECT DISTINCT unnest(v_statuses) AS status) s, LATERAL (
            SELECT b.id, b.created_at FROM public.bookings b WHERE b.status = s.status AND b.snapshot_recorded_at IS NOT NULL
                AND (b.created_at, b.id) < (v_at, v_id) ORDER BY b.created_at DESC, b.id DESC LIMIT v_limit) x
            ORDER BY x.created_at DESC, x.id DESC LIMIT v_limit);
    ELSE
        v_ids := ARRAY(SELECT x.id FROM (SELECT DISTINCT unnest(v_statuses) AS status) s, LATERAL (
            SELECT b.id, b.created_at FROM public.bookings b WHERE b.status = s.status AND b.snapshot_recorded_at IS NOT NULL
                AND (b.created_at, b.id) > (v_at, v_id) ORDER BY b.created_at, b.id LIMIT v_limit) x
            ORDER BY x.created_at, x.id LIMIT v_limit);
    END IF;
    RETURN coalesce((SELECT jsonb_agg(jsonb_build_object('booking', to_jsonb(b), 'item_title', i.title,
            'lender_name', pl.display_name, 'borrower_name', pb.display_name,
            'lender_kyc', pl.kyc_status, 'borrower_kyc', pb.kyc_status,
            'payment', (SELECT to_jsonb(p) FROM public.booking_payments p WHERE p.booking_id = b.id
                ORDER BY p.submitted_at DESC LIMIT 1),
            'cursor', rental_private.page_cursor(b.created_at, b.id)) ORDER BY k.place)
        FROM unnest(v_ids) WITH ORDINALITY k (id, place) JOIN public.bookings b ON b.id = k.id
        JOIN public.items i ON i.id = b.item_id JOIN public.profiles pl ON pl.id = b.lender_id
        JOIN public.profiles pb ON pb.id = b.borrower_id), '[]'::JSONB);
END;
$$;

-- Payouts and refunds, by the day they were paid, or created while they are not paid.
DROP FUNCTION public.admin_list_ledger(TEXT);
CREATE FUNCTION public.admin_list_ledger(p_status TEXT DEFAULT NULL, p_limit INTEGER DEFAULT 500, p_after TEXT DEFAULT NULL,
    p_newest BOOLEAN DEFAULT FALSE)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_limit INTEGER := rental_private.page_size(p_limit, 500); v_at TIMESTAMPTZ; v_id UUID; v_ids UUID[];
    v_statuses TEXT[] := CASE WHEN p_status IS NULL THEN ARRAY['on_hold', 'due', 'paid'] ELSE ARRAY[p_status] END;
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    IF p_status IS NOT NULL AND p_status NOT IN ('on_hold', 'due', 'paid') THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    SELECT s.at, s.id INTO v_at, v_id FROM rental_private.page_start(p_after, p_newest) s;
    IF p_newest THEN
        v_ids := ARRAY(SELECT x.id FROM unnest(v_statuses) s (status), LATERAL (
            SELECT e.id, coalesce(e.paid_at, e.created_at) AS at FROM public.ledger_entries e WHERE e.status = s.status
                AND (coalesce(e.paid_at, e.created_at), e.id) < (v_at, v_id)
            ORDER BY coalesce(e.paid_at, e.created_at) DESC, e.id DESC LIMIT v_limit) x
            ORDER BY x.at DESC, x.id DESC LIMIT v_limit);
    ELSE
        v_ids := ARRAY(SELECT x.id FROM unnest(v_statuses) s (status), LATERAL (
            SELECT e.id, coalesce(e.paid_at, e.created_at) AS at FROM public.ledger_entries e WHERE e.status = s.status
                AND (coalesce(e.paid_at, e.created_at), e.id) > (v_at, v_id)
            ORDER BY coalesce(e.paid_at, e.created_at), e.id LIMIT v_limit) x
            ORDER BY x.at, x.id LIMIT v_limit);
    END IF;
    RETURN coalesce((SELECT jsonb_agg(jsonb_build_object('id', e.id, 'booking_id', e.booking_id, 'user_id', e.user_id,
            'kind', e.kind, 'amount', e.amount, 'status', e.status, 'reference', e.reference, 'paid_at', e.paid_at,
            'created_at', e.created_at, 'item_title', i.title, 'user_name', p.display_name,
            'phone', pp.phone, 'payout_details', pp.payout_details,
            'cursor', rental_private.page_cursor(coalesce(e.paid_at, e.created_at), e.id)) ORDER BY k.place)
        FROM unnest(v_ids) WITH ORDINALITY k (id, place) JOIN public.ledger_entries e ON e.id = k.id
        JOIN public.bookings b ON b.id = e.booking_id JOIN public.items i ON i.id = b.item_id
        JOIN public.profiles p ON p.id = e.user_id
        LEFT JOIN public.profile_private pp ON pp.user_id = e.user_id), '[]'::JSONB);
END;
$$;

-- The sums above that list, over every row and not only the pages loaded so far.
CREATE FUNCTION public.admin_ledger_totals(p_status TEXT)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    IF p_status IS NULL OR p_status NOT IN ('on_hold', 'due', 'paid') THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    RETURN (SELECT jsonb_build_object('rows', count(*),
            'earnings', coalesce(sum(amount) FILTER (WHERE kind = 'lender_earning'), 0),
            'refunds', coalesce(sum(amount) FILTER (WHERE kind = 'deposit_refund'), 0))
        FROM public.ledger_entries WHERE status = p_status);
END;
$$;

-- What needs a decision about a booking. A function of its own, so a queue can ask without building the whole row.
CREATE FUNCTION rental_private.case_flags(b public.bookings)
RETURNS TEXT[] LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
    SELECT array_remove(ARRAY[
        CASE WHEN EXISTS (SELECT 1 FROM public.receipt_confirmations r WHERE r.booking_id = b.id AND NOT r.condition_ok)
            THEN 'receipt_concern' END,
        CASE WHEN EXISTS (SELECT 1 FROM public.handover_records h WHERE h.booking_id = b.id AND h.stage = 'return'
            AND h.no_issues IS FALSE) THEN 'return_issue' END,
        CASE WHEN EXISTS (SELECT 1 FROM public.damage_reports d WHERE d.booking_id = b.id AND d.status IN ('open', 'escalated'))
            THEN 'damage_report' END,
        CASE WHEN b.returned_at IS NOT NULL AND (b.returned_at AT TIME ZONE 'Asia/Kathmandu')::DATE > b.end_date
            THEN 'late_return' END,
        CASE WHEN b.is_overdue OR (b.status = 'handed_over' AND coalesce(rental_private.is_past_grace(b.end_date), FALSE))
            THEN 'overdue' END,
        CASE WHEN EXISTS (SELECT 1 FROM public.booking_cases k WHERE k.booking_id = b.id AND k.escalated_at IS NOT NULL)
            THEN 'escalated' END,
        CASE WHEN EXISTS (SELECT 1 FROM public.booking_handover_codes c WHERE c.booking_id = b.id
            AND c.locked_at IS NOT NULL AND c.used_at IS NULL) THEN 'code_locked' END
    ], NULL);
$$;

CREATE OR REPLACE FUNCTION rental_private.case_row(b public.bookings)
RETURNS JSONB LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
    SELECT jsonb_build_object('booking', to_jsonb(b), 'item_title', i.title,
        'lender_name', pl.display_name, 'borrower_name', pb.display_name,
        'lender_kyc', pl.kyc_status, 'borrower_kyc', pb.kyc_status,
        'payment', (SELECT to_jsonb(p) FROM public.booking_payments p WHERE p.booking_id = b.id
            ORDER BY p.submitted_at DESC LIMIT 1),
        'flags', to_jsonb(rental_private.case_flags(b)),
        'late_days', greatest(0, coalesce((b.returned_at AT TIME ZONE 'Asia/Kathmandu')::DATE,
            (NOW() AT TIME ZONE 'Asia/Kathmandu')::DATE) - b.end_date),
        'decision', k.decision, 'deduction_amount', k.deduction_amount, 'recoverable_amount', k.recoverable_amount)
    FROM public.items i, public.profiles pl, public.profiles pb
    LEFT JOIN public.booking_cases k ON k.booking_id = b.id
    WHERE i.id = b.item_id AND pl.id = b.lender_id AND pb.id = b.borrower_id;
$$;

-- Case queues: the earliest end date first; closed cases the newest first.
DROP FUNCTION public.admin_list_cases(TEXT);
CREATE FUNCTION public.admin_list_cases(p_queue TEXT, p_limit INTEGER DEFAULT 200, p_after TEXT DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_limit INTEGER := rental_private.page_size(p_limit, 200); v_at TIMESTAMPTZ; v_id UUID; v_ids UUID[]; v_day DATE;
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    IF p_queue IS NULL OR p_queue NOT IN ('handover', 'settle', 'disputes', 'closed') THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    SELECT s.at, s.id INTO v_at, v_id FROM rental_private.page_start(p_after, p_queue = 'closed') s;
    IF p_queue = 'closed' THEN
        v_ids := ARRAY(SELECT b.id FROM public.bookings b WHERE b.status = 'completed' AND b.snapshot_recorded_at IS NOT NULL
            AND (b.updated_at, b.id) < (v_at, v_id) ORDER BY b.updated_at DESC, b.id DESC LIMIT v_limit);
    ELSE
        v_day := (v_at AT TIME ZONE 'UTC')::DATE;
        v_ids := ARRAY(SELECT b.id FROM public.bookings b
            WHERE b.status IN ('payment_verified', 'handed_over', 'returned', 'disputed') AND b.snapshot_recorded_at IS NOT NULL
                AND (b.end_date, b.id) > (v_day, v_id)
                AND CASE p_queue
                    WHEN 'handover' THEN b.status IN ('payment_verified', 'handed_over')
                    -- A late return alone is settled with the late fee.
                    WHEN 'settle' THEN b.status = 'returned' AND rental_private.case_flags(b) <@ ARRAY['late_return']
                    ELSE b.status = 'disputed'
                        OR (b.status = 'returned' AND NOT rental_private.case_flags(b) <@ ARRAY['late_return'])
                        OR (b.status = 'handed_over' AND coalesce(rental_private.is_past_grace(b.end_date), FALSE)) END
            ORDER BY b.end_date, b.id LIMIT v_limit);
    END IF;
    RETURN coalesce((SELECT jsonb_agg(rental_private.case_row(b) || jsonb_build_object('cursor', rental_private.page_cursor(
            CASE WHEN p_queue = 'closed' THEN b.updated_at ELSE b.end_date::TIMESTAMP AT TIME ZONE 'UTC' END, b.id)) ORDER BY k.place)
        FROM unnest(v_ids) WITH ORDINALITY k (id, place) JOIN public.bookings b ON b.id = k.id), '[]'::JSONB);
END;
$$;

DROP FUNCTION public.admin_list_users(TEXT);
CREATE FUNCTION public.admin_list_users(p_search TEXT DEFAULT NULL, p_limit INTEGER DEFAULT 200, p_after TEXT DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_q TEXT := nullif(btrim(p_search), ''); v_limit INTEGER := rental_private.page_size(p_limit, 200);
    v_at TIMESTAMPTZ; v_id UUID; v_ids UUID[];
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    SELECT s.at, s.id INTO v_at, v_id FROM rental_private.page_start(p_after, TRUE) s;
    IF v_q IS NULL THEN
        v_ids := ARRAY(SELECT p.id FROM public.profiles p WHERE (p.created_at, p.id) < (v_at, v_id)
            ORDER BY p.created_at DESC, p.id DESC LIMIT v_limit);
    ELSE
        v_ids := ARRAY(SELECT p.id FROM public.profiles p WHERE (p.created_at, p.id) < (v_at, v_id) AND p.id IN (
                SELECT n.id FROM public.profiles n WHERE n.display_name ILIKE '%' || v_q || '%'
                UNION SELECT t.user_id FROM public.profile_private t WHERE t.phone ILIKE '%' || v_q || '%')
            ORDER BY p.created_at DESC, p.id DESC LIMIT v_limit);
    END IF;
    RETURN coalesce((SELECT jsonb_agg(jsonb_build_object('id', p.id, 'display_name', p.display_name, 'role', p.role,
            'status', p.status, 'kyc_status', p.kyc_status, 'created_at', p.created_at, 'phone', pp.phone, 'area', pp.area,
            'open_bookings', (SELECT count(*) FROM public.bookings b WHERE (b.lender_id = p.id OR b.borrower_id = p.id)
                AND b.status NOT IN ('declined', 'expired', 'cancelled', 'completed')),
            'cursor', rental_private.page_cursor(p.created_at, p.id)) ORDER BY k.place)
        FROM unnest(v_ids) WITH ORDINALITY k (id, place) JOIN public.profiles p ON p.id = k.id
        LEFT JOIN public.profile_private pp ON pp.user_id = p.id), '[]'::JSONB);
END;
$$;

DROP FUNCTION public.admin_list_reports(TEXT);
CREATE FUNCTION public.admin_list_reports(p_status TEXT DEFAULT 'open', p_limit INTEGER DEFAULT 500, p_after TEXT DEFAULT NULL,
    p_newest BOOLEAN DEFAULT TRUE)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_limit INTEGER := rental_private.page_size(p_limit, 500); v_at TIMESTAMPTZ; v_id UUID; v_ids UUID[];
    v_statuses TEXT[] := CASE coalesce(p_status, 'open') WHEN 'all' THEN ARRAY['open', 'dismissed', 'actioned']
        ELSE ARRAY[coalesce(p_status, 'open')] END;
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    IF NOT v_statuses <@ ARRAY['open', 'dismissed', 'actioned'] THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    SELECT s.at, s.id INTO v_at, v_id FROM rental_private.page_start(p_after, p_newest) s;
    IF p_newest THEN
        v_ids := ARRAY(SELECT r.id FROM public.reports r WHERE r.status = ANY (v_statuses)
            AND (r.created_at, r.id) < (v_at, v_id) ORDER BY r.created_at DESC, r.id DESC LIMIT v_limit);
    ELSE
        v_ids := ARRAY(SELECT r.id FROM public.reports r WHERE r.status = ANY (v_statuses)
            AND (r.created_at, r.id) > (v_at, v_id) ORDER BY r.created_at, r.id LIMIT v_limit);
    END IF;
    RETURN coalesce((SELECT jsonb_agg(jsonb_build_object('id', r.id, 'created_at', r.created_at, 'reason', r.reason,
            'status', r.status, 'resolution_note', r.resolution_note, 'resolved_at', r.resolved_at,
            'reporter_id', r.reporter_id, 'reporter_name', rp.display_name,
            'item_id', r.item_id, 'item_title', i.title, 'item_status', i.status, 'item_deleted', i.deleted_at IS NOT NULL,
            'target_user_id', coalesce(r.reported_user_id, i.lender_id),
            'target_user_name', tp.display_name, 'target_user_status', tp.status, 'resolver_name', rv.display_name,
            'other_open_reports', (SELECT count(*) FROM public.reports o WHERE o.status = 'open' AND o.id <> r.id
                AND (o.item_id = r.item_id OR o.reported_user_id = r.reported_user_id)),
            'cursor', rental_private.page_cursor(r.created_at, r.id)) ORDER BY k.place)
        FROM unnest(v_ids) WITH ORDINALITY k (id, place) JOIN public.reports r ON r.id = k.id
        JOIN public.profiles rp ON rp.id = r.reporter_id
        LEFT JOIN public.items i ON i.id = r.item_id
        LEFT JOIN public.profiles tp ON tp.id = coalesce(r.reported_user_id, i.lender_id)
        LEFT JOIN public.profiles rv ON rv.id = r.resolved_by), '[]'::JSONB);
END;
$$;

DROP FUNCTION public.admin_list_message_reports(TEXT);
CREATE FUNCTION public.admin_list_message_reports(p_status TEXT DEFAULT 'open', p_limit INTEGER DEFAULT 200,
    p_after TEXT DEFAULT NULL, p_newest BOOLEAN DEFAULT TRUE)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_limit INTEGER := rental_private.page_size(p_limit, 200); v_at TIMESTAMPTZ; v_id UUID; v_ids UUID[];
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    IF p_status IS NOT NULL AND p_status NOT IN ('open', 'dismissed', 'actioned') THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    SELECT s.at, s.id INTO v_at, v_id FROM rental_private.page_start(p_after, p_newest) s;
    IF p_newest THEN
        v_ids := ARRAY(SELECT r.id FROM public.message_reports r WHERE (p_status IS NULL OR r.status = p_status)
            AND (r.created_at, r.id) < (v_at, v_id) ORDER BY r.created_at DESC, r.id DESC LIMIT v_limit);
    ELSE
        v_ids := ARRAY(SELECT r.id FROM public.message_reports r WHERE (p_status IS NULL OR r.status = p_status)
            AND (r.created_at, r.id) > (v_at, v_id) ORDER BY r.created_at, r.id LIMIT v_limit);
    END IF;
    RETURN coalesce((SELECT jsonb_agg(jsonb_build_object('id', r.id, 'message_id', r.message_id, 'reason', r.reason,
            'status', r.status, 'resolution_note', r.resolution_note, 'created_at', r.created_at, 'resolved_at', r.resolved_at,
            'booking_id', m.booking_id, 'conversation_id', m.conversation_id, 'body', m.body, 'original_body', o.body,
            'masked', m.masked, 'hidden', m.hidden_at IS NOT NULL, 'sent_at', m.created_at, 'sender_name', sp.display_name,
            'reporter_name', rp.display_name, 'sender_id', m.sender_id, 'item_title', i.title,
            'cursor', rental_private.page_cursor(r.created_at, r.id)) ORDER BY k.place)
        FROM unnest(v_ids) WITH ORDINALITY k (id, place) JOIN public.message_reports r ON r.id = k.id
        JOIN public.booking_messages m ON m.id = r.message_id
        LEFT JOIN public.booking_message_originals o ON o.message_id = m.id
        JOIN public.profiles sp ON sp.id = m.sender_id JOIN public.profiles rp ON rp.id = r.reporter_id
        LEFT JOIN public.bookings b ON b.id = m.booking_id LEFT JOIN public.conversations c ON c.id = m.conversation_id
        LEFT JOIN public.items i ON i.id = coalesce(b.item_id, c.item_id)), '[]'::JSONB);
END;
$$;

DROP FUNCTION public.admin_list_reviews(BOOLEAN, INTEGER);
CREATE FUNCTION public.admin_list_reviews(p_hidden_only BOOLEAN DEFAULT FALSE, p_limit INTEGER DEFAULT 100, p_after TEXT DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_at TIMESTAMPTZ; v_id UUID; v_ids UUID[];
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    SELECT s.at, s.id INTO v_at, v_id FROM rental_private.page_start(p_after, TRUE) s;
    v_ids := ARRAY(SELECT r.id FROM public.reviews r WHERE r.rating IS NOT NULL
        AND (NOT coalesce(p_hidden_only, FALSE) OR r.hidden_at IS NOT NULL) AND (r.created_at, r.id) < (v_at, v_id)
        ORDER BY r.created_at DESC, r.id DESC LIMIT rental_private.page_size(p_limit, 100));
    RETURN coalesce((SELECT jsonb_agg(jsonb_build_object('id', r.id, 'booking_id', r.booking_id, 'rating', r.rating,
            'comment', r.comment, 'reviewer_role', r.reviewer_role, 'created_at', r.created_at, 'hidden_at', r.hidden_at,
            'hidden_reason', r.hidden_reason, 'reviewer_name', rp.display_name, 'target_name', tp.display_name,
            'item_title', i.title, 'cursor', rental_private.page_cursor(r.created_at, r.id)) ORDER BY k.place)
        FROM unnest(v_ids) WITH ORDINALITY k (id, place) JOIN public.reviews r ON r.id = k.id
        JOIN public.profiles rp ON rp.id = r.reviewer_id JOIN public.profiles tp ON tp.id = r.target_user_id
        JOIN public.bookings b ON b.id = r.booking_id LEFT JOIN public.items i ON i.id = b.item_id), '[]'::JSONB);
END;
$$;

DROP FUNCTION public.admin_list_gateway_payments(TEXT, INTEGER);
CREATE FUNCTION public.admin_list_gateway_payments(p_status TEXT DEFAULT NULL, p_limit INTEGER DEFAULT 100, p_after TEXT DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_limit INTEGER := rental_private.page_size(p_limit, 100); v_at TIMESTAMPTZ; v_id UUID; v_ids UUID[];
    v_all CONSTANT TEXT[] := ARRAY['pending', 'completed', 'failed', 'expired', 'superseded', 'refund_due'];
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    IF p_status IS NOT NULL AND p_status <> ALL (v_all) THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    SELECT s.at, s.id INTO v_at, v_id FROM rental_private.page_start(p_after, TRUE) s;
    v_ids := ARRAY(SELECT x.id FROM unnest(CASE WHEN p_status IS NULL THEN v_all ELSE ARRAY[p_status] END) s (status), LATERAL (
        SELECT i.id, i.created_at FROM public.payment_intents i WHERE i.status = s.status AND (i.created_at, i.id) < (v_at, v_id)
        ORDER BY i.created_at DESC, i.id DESC LIMIT v_limit) x ORDER BY x.created_at DESC, x.id DESC LIMIT v_limit);
    RETURN coalesce((SELECT jsonb_agg(jsonb_build_object('intent_id', i.id, 'booking_id', i.booking_id, 'gateway', i.gateway,
            'transaction_uuid', i.transaction_uuid, 'amount', i.amount::BIGINT, 'status', i.status, 'gateway_ref', i.gateway_ref,
            'gateway_status', i.gateway_status, 'failure_reason', i.failure_reason, 'created_at', i.created_at,
            'completed_at', i.completed_at, 'expires_at', i.expires_at, 'item_title', it.title,
            'borrower_name', p.display_name, 'booking_status', b.status,
            'cursor', rental_private.page_cursor(i.created_at, i.id)) ORDER BY k.place)
        FROM unnest(v_ids) WITH ORDINALITY k (id, place) JOIN public.payment_intents i ON i.id = k.id
        JOIN public.bookings b ON b.id = i.booking_id LEFT JOIN public.items it ON it.id = b.item_id
        LEFT JOIN public.profiles p ON p.id = i.borrower_id), '[]'::JSONB);
END;
$$;

-- Open complaints: the nearest deadline first. Closed ones: the newest first.
DROP FUNCTION public.admin_list_complaints(BOOLEAN);
CREATE FUNCTION public.admin_list_complaints(p_open BOOLEAN DEFAULT TRUE, p_limit INTEGER DEFAULT 200, p_after TEXT DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_open BOOLEAN := coalesce(p_open, TRUE); v_limit INTEGER := rental_private.page_size(p_limit, 200);
    v_at TIMESTAMPTZ; v_id UUID; v_ids UUID[];
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    SELECT s.at, s.id INTO v_at, v_id FROM rental_private.page_start(p_after, NOT v_open) s;
    IF v_open THEN
        v_ids := ARRAY(SELECT c.id FROM public.complaints c WHERE c.status IN ('received', 'in_review')
            AND (c.due_at, c.id) > (v_at, v_id) ORDER BY c.due_at, c.id LIMIT v_limit);
    ELSE
        v_ids := ARRAY(SELECT c.id FROM public.complaints c WHERE c.status IN ('resolved', 'rejected')
            AND (c.closed_at, c.id) < (v_at, v_id) ORDER BY c.closed_at DESC, c.id DESC LIMIT v_limit);
    END IF;
    RETURN coalesce((SELECT jsonb_agg(rental_private.complaint_json(c) || jsonb_build_object('user_id', c.user_id,
            'user_name', p.display_name, 'user_status', p.status, 'closed_by_name', a.display_name,
            'cursor', rental_private.page_cursor(CASE WHEN v_open THEN c.due_at ELSE c.closed_at END, c.id)) ORDER BY k.place)
        FROM unnest(v_ids) WITH ORDINALITY k (id, place) JOIN public.complaints c ON c.id = k.id
        JOIN public.profiles p ON p.id = c.user_id LEFT JOIN public.profiles a ON a.id = c.closed_by), '[]'::JSONB);
END;
$$;

-- The Owner's requests and bookings, newest first; only some statuses or one booking when asked.
DROP FUNCTION public.list_renter_inbox();
CREATE FUNCTION public.list_renter_inbox(p_limit INTEGER DEFAULT 100, p_after TEXT DEFAULT NULL, p_statuses TEXT[] DEFAULT NULL,
    p_booking_id UUID DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_at TIMESTAMPTZ; v_id UUID; v_me UUID := auth.uid();
BEGIN
    IF NOT public.is_active_user() THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    SELECT s.at, s.id INTO v_at, v_id FROM rental_private.page_start(p_after, TRUE) s;
    RETURN coalesce((SELECT jsonb_agg(x.r ORDER BY x.created_at DESC, x.id DESC) FROM (
        SELECT jsonb_build_object('booking', to_jsonb(b), 'item_title', i.title,
            'borrower_first_name', split_part(btrim(coalesce(p.display_name, '')), ' ', 1),
            'cursor', rental_private.page_cursor(b.created_at, b.id)) AS r, b.created_at, b.id
        FROM public.bookings b JOIN public.items i ON i.id = b.item_id JOIN public.profiles p ON p.id = b.borrower_id
        WHERE b.lender_id = v_me AND b.snapshot_recorded_at IS NOT NULL AND (b.created_at, b.id) < (v_at, v_id)
            AND (p_statuses IS NULL OR b.status = ANY (p_statuses)) AND (p_booking_id IS NULL OR b.id = p_booking_id)
        ORDER BY b.created_at DESC, b.id DESC LIMIT rental_private.page_size(p_limit, 100)) x), '[]'::JSONB);
END;
$$;

DROP FUNCTION public.list_my_earnings();
CREATE FUNCTION public.list_my_earnings(p_limit INTEGER DEFAULT 300, p_after TEXT DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_limit INTEGER := rental_private.page_size(p_limit, 300); v_at TIMESTAMPTZ; v_id UUID; v_me UUID := auth.uid();
BEGIN
    IF NOT public.is_active_user() THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    SELECT s.at, s.id INTO v_at, v_id FROM rental_private.page_start(p_after, TRUE) s;
    RETURN coalesce((SELECT jsonb_agg(jsonb_build_object('booking_id', b.id, 'item_title', i.title, 'start_date', b.start_date,
            'end_date', b.end_date, 'booking_status', b.status, 'ledger_id', x.ledger_id, 'amount', x.amount, 'status', x.status,
            'reference', x.reference, 'paid_at', x.paid_at, 'cursor', rental_private.page_cursor(x.at, x.id))
            ORDER BY x.at DESC, x.id DESC)
        FROM (SELECT * FROM (
                (SELECT e.id, e.created_at AS at, e.booking_id, e.id AS ledger_id, e.amount, e.status, e.reference, e.paid_at
                    FROM public.ledger_entries e WHERE e.user_id = v_me AND e.kind = 'lender_earning'
                        AND (e.created_at, e.id) < (v_at, v_id) ORDER BY e.created_at DESC, e.id DESC LIMIT v_limit)
                UNION ALL
                (SELECT o.id, o.updated_at, o.id, NULL, o.lender_earning, 'on_hold', NULL, NULL FROM public.bookings o
                    WHERE o.lender_id = v_me AND o.status IN ('payment_verified', 'handed_over', 'returned', 'disputed')
                        AND (o.updated_at, o.id) < (v_at, v_id) ORDER BY o.updated_at DESC, o.id DESC LIMIT v_limit)) u
            ORDER BY u.at DESC, u.id DESC LIMIT v_limit) x
        JOIN public.bookings b ON b.id = x.booking_id JOIN public.items i ON i.id = b.item_id), '[]'::JSONB);
END;
$$;

-- The three sums above the list, over every row and not only the pages loaded so far.
CREATE FUNCTION public.get_my_earning_totals()
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_me UUID := auth.uid();
BEGIN
    IF NOT public.is_active_user() THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    RETURN (SELECT jsonb_build_object(
            'on_hold', coalesce(sum(e.amount) FILTER (WHERE e.status = 'on_hold'), 0) + coalesce((
                SELECT sum(b.lender_earning) FROM public.bookings b WHERE b.lender_id = v_me
                    AND b.status IN ('payment_verified', 'handed_over', 'returned', 'disputed')), 0),
            'due', coalesce(sum(e.amount) FILTER (WHERE e.status = 'due'), 0),
            'paid', coalesce(sum(e.amount) FILTER (WHERE e.status = 'paid'), 0))
        FROM public.ledger_entries e WHERE e.user_id = v_me AND e.kind = 'lender_earning');
END;
$$;

DROP FUNCTION public.list_my_notifications(INTEGER, TIMESTAMPTZ);
CREATE FUNCTION public.list_my_notifications(p_limit INTEGER DEFAULT 50, p_before TIMESTAMPTZ DEFAULT NULL, p_after TEXT DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_uid UUID := auth.uid(); v_limit INTEGER := least(greatest(coalesce(p_limit, 50), 1), 100);
    v_at TIMESTAMPTZ; v_id UUID;
BEGIN
    IF v_uid IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    SELECT s.at, s.id INTO v_at, v_id FROM rental_private.page_start(p_after, TRUE) s;
    RETURN coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.created_at DESC, x.id DESC) FROM (
        SELECT n.id, n.event, n.booking_id, n.conversation_id, n.created_at, n.read_at, i.title AS item_title,
            CASE WHEN v_uid IN (b.borrower_id, c.renter_id) THEN 'borrower'
                 WHEN v_uid IN (b.lender_id, c.owner_id) THEN 'renter'
                 WHEN num_nonnulls(b.id, c.id) > 0 THEN 'admin' END AS role,
            rental_private.page_cursor(n.created_at, n.id) AS cursor
        FROM public.notifications n
        LEFT JOIN public.bookings b ON b.id = n.booking_id
        LEFT JOIN public.conversations c ON c.id = n.conversation_id
        LEFT JOIN public.items i ON i.id = coalesce(b.item_id, c.item_id)
        WHERE n.user_id = v_uid AND (n.created_at, n.id) < (v_at, v_id) AND (p_before IS NULL OR n.created_at < p_before)
        ORDER BY n.created_at DESC, n.id DESC
        LIMIT v_limit) x), '[]'::JSONB);
END;
$$;

-- ---------------------------------------------------------------- 5. the prohibited items check over all listings
-- A listing can match only when its title contains the first word of an entry. That finds the candidates quickly; only those
-- go through the exact check, which also knows the exceptions.
CREATE FUNCTION rental_private.prohibited_listings()
RETURNS TABLE (id UUID, title TEXT, grp TEXT) LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
    WITH candidates AS MATERIALIZED (
        SELECT i.id, i.title FROM public.items i WHERE i.status = 'active'
            AND string_to_array(rental_private.plain_words(i.title), ' ') && (SELECT array_agg(DISTINCT split_part(w, ' ', 1))
                FROM public.prohibited_items g, unnest(g.words) w WHERE g.active)
    ), checked AS MATERIALIZED (SELECT c.id, c.title, rental_private.prohibited_match(c.title) AS found FROM candidates c)
    SELECT * FROM checked WHERE found IS NOT NULL;
$$;

CREATE OR REPLACE FUNCTION public.admin_list_prohibited_items()
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    RETURN jsonb_build_object('approved', rental_private.prohibited_items_approved(),
        'items', coalesce((SELECT jsonb_agg(jsonb_build_object('id', id, 'name', name, 'examples', examples, 'words', words,
            'allowed', allowed, 'active', active) ORDER BY name) FROM public.prohibited_items), '[]'::JSONB),
        'listings', coalesce((SELECT jsonb_agg(jsonb_build_object('id', x.id, 'title', x.title, 'group', x.grp) ORDER BY x.title)
            FROM rental_private.prohibited_listings() x), '[]'::JSONB));
END;
$$;

-- The same checks as before; only the count of listings uses the faster function.
CREATE OR REPLACE FUNCTION rental_private.release_checks()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
    v_checks JSONB := '[]'::JSONB;
    v_missing TEXT[]; v_list TEXT[]; v_count INTEGER; v_last TIMESTAMPTZ; v_jobs INTEGER;
    v_required CONSTANT TEXT[] := ARRAY['commission_rate', 'deposit_rate', 'min_deposit_amount', 'late_fee_multiplier',
        'return_grace_hours', 'legal_action_period_days', 'request_expiry_hours', 'min_declared_value',
        'auto_approve_orders', 'id_photo_retention_days'];
    v_vault BOOLEAN := FALSE; v_min TEXT;
BEGIN

    SELECT array_agg(k ORDER BY k) INTO v_missing FROM unnest(v_required) k
        WHERE NOT EXISTS (SELECT 1 FROM public.app_settings s WHERE s.key = k);
    v_checks := v_checks || jsonb_build_object('key', 'settings', 'label', 'Platform settings complete',
        'level', CASE WHEN v_missing IS NULL THEN 'ok' ELSE 'fail' END,
        'detail', CASE WHEN v_missing IS NULL THEN 'All ' || array_length(v_required, 1) || ' settings are set.'
            ELSE 'Missing: ' || array_to_string(v_missing, ', ') END);

    SELECT array_agg(a ORDER BY a) INTO v_missing FROM unnest(ARRAY['general', 'borrower', 'renter']) a
        WHERE NOT EXISTS (SELECT 1 FROM public.terms_documents t WHERE t.audience = a AND t.is_active);
    v_checks := v_checks || jsonb_build_object('key', 'terms_active', 'label', 'Active terms for all three audiences',
        'level', CASE WHEN v_missing IS NULL THEN 'ok' ELSE 'fail' END,
        'detail', CASE WHEN v_missing IS NULL THEN 'General, borrower and renter terms are published.'
            ELSE 'No active terms for: ' || array_to_string(v_missing, ', ') END);

    SELECT array_agg(t.audience ORDER BY t.audience) INTO v_list FROM public.terms_documents t
        WHERE t.is_active AND t.reviewed_at IS NULL;
    v_checks := v_checks || jsonb_build_object('key', 'terms_reviewed', 'label', 'Terms reviewed by Sapati legal',
        'level', CASE WHEN v_list IS NULL AND EXISTS (SELECT 1 FROM public.terms_documents WHERE is_active)
                      THEN 'ok' ELSE 'warn' END,
        'detail', CASE WHEN NOT EXISTS (SELECT 1 FROM public.terms_documents WHERE is_active) THEN 'No active terms yet.'
                       WHEN v_list IS NULL THEN 'Every active version has a recorded review.'
            ELSE 'Not reviewed yet: ' || array_to_string(v_list, ', ')
                || '. Fine for the prototype; required before real users.' END);

    v_checks := v_checks || jsonb_build_object('key', 'privacy_policy', 'label', 'Privacy policy published',
        'level', CASE WHEN EXISTS (SELECT 1 FROM public.terms_documents WHERE audience = 'privacy' AND is_active)
                      THEN 'ok' ELSE 'warn' END,
        'detail', CASE WHEN EXISTS (SELECT 1 FROM public.terms_documents WHERE audience = 'privacy' AND is_active)
                       THEN 'Shown at sign-up and in Profile. The line above says whether it was reviewed.'
                       ELSE 'Not published: the app shows only a short summary. Publish it under Terms.' END);

    SELECT array_agg(k ORDER BY k) INTO v_missing FROM unnest(rental_private.company_setting_keys()) k
        WHERE NOT EXISTS (SELECT 1 FROM public.app_settings s WHERE s.key = k AND s.value <> '""'::JSONB);
    v_checks := v_checks || jsonb_build_object('key', 'company_details', 'label', 'Company details shown to users',
        'level', CASE WHEN v_missing IS NULL THEN 'ok' ELSE 'warn' END,
        'detail', CASE WHEN v_missing IS NULL THEN 'Every company detail is filled in.'
            ELSE 'Not filled in: ' || replace(array_to_string(v_missing, ', '), '_', ' ')
                || '. Required before real users.' END);

    -- Counts only: these details end up in the public workflow log.
    SELECT count(*) INTO v_count FROM rental_private.prohibited_listings();
    SELECT count(*) INTO v_jobs FROM public.prohibited_items WHERE active;
    v_checks := v_checks || jsonb_build_object('key', 'prohibited_items', 'label', 'Prohibited items list',
        'level', CASE WHEN v_jobs > 0 AND v_count = 0 AND rental_private.prohibited_items_approved() THEN 'ok' ELSE 'warn' END,
        'detail', concat_ws(' ', v_jobs || ' group(s) switched on.',
            CASE WHEN rental_private.prohibited_items_approved() THEN 'The list is approved.'
                 ELSE 'The list is a draft: approve it in Settings after a legal check.' END,
            CASE WHEN v_count > 0 THEN v_count || ' published listing(s) match it. See Prohibited items.' END));
    v_jobs := NULL;

    SELECT count(*) INTO v_count FROM public.profiles WHERE role = 'admin' AND status = 'active';
    v_checks := v_checks || jsonb_build_object('key', 'admins', 'label', 'Admin accounts',
        'level', CASE WHEN v_count BETWEEN 1 AND 3 THEN 'ok' WHEN v_count = 0 THEN 'fail' ELSE 'warn' END,
        'detail', v_count || ' active admin account(s). The plan expects one or two.');

    -- A count, no names: the daily operations check prints these details in the workflow log.
    SELECT count(*) INTO v_count FROM public.profiles p
        WHERE p.role = 'admin' AND p.status = 'active'
          AND NOT EXISTS (SELECT 1 FROM auth.mfa_factors f WHERE f.user_id = p.id AND f.status::TEXT = 'verified');
    v_checks := v_checks || jsonb_build_object('key', 'admin_two_step', 'label', 'Two-step sign-in for admins',
        'level', CASE WHEN rental_private.admin_two_step_required() AND v_count = 0 THEN 'ok' ELSE 'warn' END,
        'detail', concat_ws(' ',
            CASE WHEN rental_private.admin_two_step_required() THEN 'Required for every admin.'
                 ELSE 'Not required yet: turn it on in Settings.' END,
            CASE WHEN v_count = 0 THEN 'Every admin has set it up.'
                 ELSE v_count || ' admin account(s) have not set it up.' END));

    SELECT array_agg(id ORDER BY id) INTO v_list FROM storage.buckets
        WHERE (id IN ('kyc', 'handover', 'payment-proof') AND public)
           OR (id = 'item-photos' AND NOT public);
    SELECT array_agg(b ORDER BY b) INTO v_missing FROM unnest(ARRAY['item-photos', 'kyc', 'handover', 'payment-proof']) b
        WHERE NOT EXISTS (SELECT 1 FROM storage.buckets s WHERE s.id = b);
    v_checks := v_checks || jsonb_build_object('key', 'buckets', 'label', 'Storage buckets',
        'level', CASE WHEN v_list IS NULL AND v_missing IS NULL THEN 'ok' ELSE 'fail' END,
        'detail', CASE WHEN v_list IS NULL AND v_missing IS NULL
            THEN 'Item photos are public; ID, handover and payment proof buckets are private.'
            ELSE concat_ws('. ', 'Wrong visibility: ' || array_to_string(v_list, ', '),
                'Missing: ' || array_to_string(v_missing, ', ')) END);

    SELECT array_agg(c.relname::TEXT ORDER BY c.relname) INTO v_list FROM pg_catalog.pg_class c
        JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
        WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p') AND NOT c.relrowsecurity;
    v_checks := v_checks || jsonb_build_object('key', 'rls', 'label', 'Row level security on every table',
        'level', CASE WHEN v_list IS NULL THEN 'ok' ELSE 'fail' END,
        'detail', CASE WHEN v_list IS NULL THEN 'Enabled on every table in public.'
            ELSE 'Disabled on: ' || array_to_string(v_list, ', ') END);

    SELECT array_agg(p.oid::regprocedure::TEXT ORDER BY p.oid::regprocedure::TEXT) INTO v_list FROM pg_catalog.pg_proc p
        JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname IN ('public', 'rental_private') AND p.prosecdef
          AND NOT EXISTS (SELECT 1 FROM unnest(coalesce(p.proconfig, '{}'::TEXT[])) c WHERE c LIKE 'search_path=%');
    v_checks := v_checks || jsonb_build_object('key', 'definer_path', 'label', 'Security-definer functions pin search_path',
        'level', CASE WHEN v_list IS NULL THEN 'ok' ELSE 'fail' END,
        'detail', CASE WHEN v_list IS NULL THEN 'Every security-definer function has a fixed search_path.'
            ELSE 'Missing on: ' || array_to_string(v_list, ', ') END);

    SELECT array_agg(p.oid::regprocedure::TEXT ORDER BY p.oid::regprocedure::TEXT) INTO v_list FROM pg_catalog.pg_proc p
        JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public' AND has_function_privilege('anon', p.oid, 'EXECUTE')
          AND NOT EXISTS (SELECT 1 FROM pg_catalog.pg_depend d WHERE d.classid = 'pg_catalog.pg_proc'::regclass
                          AND d.objid = p.oid AND d.deptype = 'e')
          AND p.oid::regprocedure::TEXT <> ALL (rental_private.anon_allowed_functions());
    v_checks := v_checks || jsonb_build_object('key', 'anon_surface', 'label', 'Signed-out access is minimal',
        'level', CASE WHEN v_list IS NULL THEN 'ok' ELSE 'fail' END,
        'detail', CASE WHEN v_list IS NULL THEN 'Signed-out users can call only item_is_public, get_app_status and get_legal_info.'
            ELSE 'Also callable without signing in: ' || array_to_string(v_list, ', ') END);

    IF to_regclass('cron.job') IS NOT NULL THEN
        EXECUTE 'SELECT count(*) FROM cron.job WHERE jobname LIKE ''rental-%'' AND active' INTO v_jobs;
    END IF;
    SELECT max(finished_at) INTO v_last FROM rental_private.job_runs WHERE error IS NULL;
    v_checks := v_checks || jsonb_build_object('key', 'jobs', 'label', 'Scheduled jobs',
        'level', CASE WHEN coalesce(v_jobs, 0) >= 4 AND v_last > NOW() - INTERVAL '2 hours' THEN 'ok'
                      WHEN coalesce(v_jobs, 0) >= 4 THEN 'warn' ELSE 'warn' END,
        'detail', CASE WHEN v_jobs IS NULL THEN 'pg_cron is not available here: use "Run checks now".'
                       ELSE v_jobs || ' of 4 schedules active.' END
            || CASE WHEN v_last IS NULL THEN ' No successful run yet.'
                    ELSE ' Last successful run: ' || to_char(v_last AT TIME ZONE 'Asia/Kathmandu', 'YYYY-MM-DD HH24:MI')
                         || ' (Kathmandu).' END);

    IF to_regclass('vault.decrypted_secrets') IS NOT NULL THEN
        EXECUTE 'SELECT EXISTS (SELECT 1 FROM vault.decrypted_secrets WHERE name = $1)' INTO v_vault
            USING 'rental_handover_code_secret';
    END IF;
    v_checks := v_checks || jsonb_build_object('key', 'code_secret', 'label', 'Handover code secret in Vault',
        'level', CASE WHEN v_vault AND NOT EXISTS (SELECT 1 FROM rental_private.handover_code_secret) THEN 'ok'
                      ELSE 'warn' END,
        'detail', CASE WHEN v_vault AND NOT EXISTS (SELECT 1 FROM rental_private.handover_code_secret)
                       THEN 'Stored encrypted in Supabase Vault.'
                       WHEN v_vault THEN 'In Vault, but a plain copy is still in rental_private.'
                       ELSE 'Vault not available: the secret is in a private table (no client access).' END);

    SELECT value #>> '{}' INTO v_min FROM public.app_settings WHERE key = 'min_app_version';
    v_checks := v_checks || jsonb_build_object('key', 'app_version', 'label', 'Minimum app version',
        'level', CASE WHEN v_min IS NULL THEN 'warn' ELSE 'ok' END,
        'detail', CASE WHEN v_min IS NULL THEN 'Not set: old app versions are never asked to update.'
                       ELSE 'Apps older than ' || v_min || ' are asked to update.' END);

    v_checks := v_checks || rental_private.marketplace_checks();

    RETURN jsonb_build_object(
        'generated_at', NOW(),
        'checks', v_checks,
        'terms', coalesce((SELECT jsonb_agg(jsonb_build_object('id', t.id, 'audience', t.audience, 'version', t.version,
                'published_at', t.published_at, 'reviewed_at', t.reviewed_at, 'review_note', t.review_note,
                'reviewed_by_name', p.display_name) ORDER BY t.audience)
            FROM public.terms_documents t LEFT JOIN public.profiles p ON p.id = t.reviewed_by
            WHERE t.is_active), '[]'::JSONB),
        'app', public.get_app_status());
END;
$function$;

-- ---------------------------------------------------------------- grants
REVOKE ALL ON FUNCTION rental_private.page_cursor(TIMESTAMPTZ, UUID), rental_private.page_start(TEXT, BOOLEAN),
    rental_private.page_size(INTEGER, INTEGER), rental_private.case_flags(public.bookings), rental_private.prohibited_listings()
    FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.admin_list_bookings(TEXT[], INTEGER, TEXT, BOOLEAN),
    public.admin_list_ledger(TEXT, INTEGER, TEXT, BOOLEAN), public.admin_ledger_totals(TEXT), public.admin_list_cases(TEXT, INTEGER, TEXT),
    public.admin_list_users(TEXT, INTEGER, TEXT), public.admin_list_reports(TEXT, INTEGER, TEXT, BOOLEAN),
    public.admin_list_message_reports(TEXT, INTEGER, TEXT, BOOLEAN), public.admin_list_reviews(BOOLEAN, INTEGER, TEXT),
    public.admin_list_gateway_payments(TEXT, INTEGER, TEXT), public.admin_list_complaints(BOOLEAN, INTEGER, TEXT),
    public.list_renter_inbox(INTEGER, TEXT, TEXT[], UUID), public.list_my_earnings(INTEGER, TEXT),
    public.get_my_earning_totals(), public.list_my_notifications(INTEGER, TIMESTAMPTZ, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_bookings(TEXT[], INTEGER, TEXT, BOOLEAN),
    public.admin_list_ledger(TEXT, INTEGER, TEXT, BOOLEAN), public.admin_ledger_totals(TEXT), public.admin_list_cases(TEXT, INTEGER, TEXT),
    public.admin_list_users(TEXT, INTEGER, TEXT), public.admin_list_reports(TEXT, INTEGER, TEXT, BOOLEAN),
    public.admin_list_message_reports(TEXT, INTEGER, TEXT, BOOLEAN), public.admin_list_reviews(BOOLEAN, INTEGER, TEXT),
    public.admin_list_gateway_payments(TEXT, INTEGER, TEXT), public.admin_list_complaints(BOOLEAN, INTEGER, TEXT),
    public.list_renter_inbox(INTEGER, TEXT, TEXT[], UUID), public.list_my_earnings(INTEGER, TEXT),
    public.get_my_earning_totals(), public.list_my_notifications(INTEGER, TIMESTAMPTZ, TEXT) TO authenticated;

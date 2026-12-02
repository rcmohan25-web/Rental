-- Build 0.5 (Phase 2), part 2: booking flow. Additive.
-- 1. Idempotent create_booking_request (api-contract delta 12) with the open-ended availability block.
-- 2. renter_decide_booking: item lock first, overlapping requests auto-declined on accept (delta 5).
-- 3. admin_approve_order: decline path cancels with a reason (delta 2).
-- 4. cancel_booking and get_blocked_dates (delta 5 and 8).
-- 5. Realtime for bookings (RLS still applies).

CREATE TABLE public.idempotency_keys (
    user_id UUID NOT NULL REFERENCES public.profiles(id),
    operation TEXT NOT NULL,
    key UUID NOT NULL,
    result JSONB NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (user_id, operation, key)
);
ALTER TABLE public.idempotency_keys ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.idempotency_keys FROM PUBLIC, anon, authenticated;

-- The Phase 1 function keeps all its checks. It moves to the private schema and a thin
-- public wrapper adds the retry key and the open-ended block. Grants: wrapper only.
ALTER FUNCTION public.create_booking_request(UUID, DATE, DATE) SET SCHEMA rental_private;
REVOKE ALL ON FUNCTION rental_private.create_booking_request(UUID, DATE, DATE) FROM PUBLIC, anon, authenticated;

CREATE FUNCTION public.create_booking_request(p_item_id UUID, p_start_date DATE, p_end_date DATE,
    p_idempotency_key UUID DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_result JSONB;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    -- Open-ended block: an overdue handed-over item or an item in dispute is not available.
    IF EXISTS (SELECT 1 FROM public.bookings WHERE item_id = p_item_id
        AND (status = 'disputed' OR (status = 'handed_over' AND is_overdue))) THEN
        RAISE EXCEPTION 'DATES_TAKEN';
    END IF;
    IF p_idempotency_key IS NULL THEN
        RETURN rental_private.create_booking_request(p_item_id, p_start_date, p_end_date);
    END IF;
    PERFORM pg_catalog.pg_advisory_xact_lock(hashtextextended(auth.uid()::TEXT || p_idempotency_key::TEXT, 0));
    SELECT result INTO v_result FROM public.idempotency_keys
        WHERE user_id = auth.uid() AND operation = 'create_booking_request' AND key = p_idempotency_key;
    IF FOUND THEN RETURN v_result; END IF;
    v_result := rental_private.create_booking_request(p_item_id, p_start_date, p_end_date);
    INSERT INTO public.idempotency_keys(user_id, operation, key, result)
        VALUES (auth.uid(), 'create_booking_request', p_idempotency_key, v_result);
    RETURN v_result;
END;
$$;
REVOKE ALL ON FUNCTION public.create_booking_request(UUID, DATE, DATE, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_booking_request(UUID, DATE, DATE, UUID) TO authenticated;

-- Same as 20261124010800 plus: item lock before booking lock (one lock order, no deadlock with the
-- auto-decline below) and auto-decline of overlapping pending requests after an accept.
CREATE OR REPLACE FUNCTION public.renter_decide_booking(p_booking_id UUID, p_accept BOOLEAN,
    p_terms_accepted BOOLEAN, p_terms_id UUID DEFAULT NULL, p_reason TEXT DEFAULT NULL,
    p_app_version TEXT DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings; v_version TEXT; v_auto BOOLEAN; v_item UUID;
BEGIN
    IF NOT public.is_active_user() THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    SELECT item_id INTO v_item FROM public.bookings WHERE id = p_booking_id AND lender_id = auth.uid();
    IF v_item IS NOT NULL THEN PERFORM 1 FROM public.items WHERE id = v_item FOR UPDATE; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND OR b.lender_id <> auth.uid() THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    IF b.status <> 'requested' OR (b.expires_at IS NOT NULL AND b.expires_at <= NOW()) THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    IF p_accept IS NULL THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    IF NOT p_accept THEN
        UPDATE public.bookings SET status = 'declined', decline_reason = p_reason WHERE id = b.id;
    ELSE
        IF NOT public.can_rent() THEN RAISE EXCEPTION 'KYC_REQUIRED'; END IF;
        IF b.snapshot_recorded_at IS NULL THEN RAISE EXCEPTION 'SNAPSHOT_REQUIRED'; END IF;
        IF p_terms_accepted IS DISTINCT FROM TRUE THEN RAISE EXCEPTION 'TERMS_NOT_ACCEPTED'; END IF;
        IF coalesce(length(btrim(p_app_version)), 0) = 0 THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
        SELECT t.version INTO v_version FROM public.booking_terms bt JOIN public.terms_documents t ON t.id = bt.terms_document_id
            WHERE bt.booking_id = b.id AND bt.audience = 'renter' AND t.id = p_terms_id;
        IF NOT FOUND THEN RAISE EXCEPTION 'TERMS_VERSION_MISMATCH'; END IF;
        PERFORM 1 FROM public.items WHERE id = b.item_id AND status = 'active' FOR UPDATE;
        IF NOT FOUND THEN RAISE EXCEPTION 'ITEM_UNAVAILABLE'; END IF;
        PERFORM 1 FROM public.profiles WHERE id IN (b.lender_id, b.borrower_id) ORDER BY id FOR UPDATE;
        IF EXISTS (SELECT 1 FROM public.profiles WHERE id IN (b.lender_id, b.borrower_id) AND status <> 'active')
            THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
        SELECT (value #>> '{}')::BOOLEAN INTO v_auto FROM public.app_settings
            WHERE key = 'auto_approve_orders' AND jsonb_typeof(value) = 'boolean';
        IF v_auto IS NULL THEN RAISE EXCEPTION 'SETTING_UNAVAILABLE'; END IF;
        INSERT INTO public.terms_acceptances(booking_id, user_id, role, terms_document_id, accepted_version, app_version)
            VALUES (b.id, auth.uid(), 'renter', p_terms_id, v_version, p_app_version);
        UPDATE public.bookings SET status = CASE WHEN v_auto AND NOT EXISTS (
            SELECT 1 FROM public.profiles WHERE id IN (b.lender_id, b.borrower_id) AND kyc_status <> 'verified')
            THEN 'awaiting_payment' ELSE 'renter_accepted' END WHERE id = b.id;
        UPDATE public.bookings SET status = 'declined', decline_reason = 'dates_taken'
            WHERE item_id = b.item_id AND id <> b.id AND status = 'requested'
            AND daterange(start_date, end_date, '[]') && daterange(b.start_date, b.end_date, '[]');
    END IF;
    RETURN (SELECT jsonb_build_object('id', id, 'status', status) FROM public.bookings WHERE id = b.id);
EXCEPTION WHEN exclusion_violation THEN RAISE EXCEPTION 'DATES_TAKEN';
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_approve_order(p_booking_id UUID, p_approve BOOLEAN, p_reason TEXT DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings;
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    IF p_approve IS NULL THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND OR b.status <> 'renter_accepted' THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    IF NOT p_approve THEN
        IF coalesce(length(btrim(p_reason)), 0) = 0 THEN RAISE EXCEPTION 'REASON_REQUIRED'; END IF;
        UPDATE public.bookings SET status = 'cancelled', decline_reason = btrim(p_reason) WHERE id = b.id;
        INSERT INTO public.audit_log(actor_id, action, target_id, before_value, after_value)
            VALUES (auth.uid(), 'decline_order', b.id::TEXT, to_jsonb(b.status),
                jsonb_build_object('status', 'cancelled', 'reason', btrim(p_reason)));
        RETURN jsonb_build_object('id', b.id, 'status', 'cancelled');
    END IF;
    PERFORM 1 FROM public.profiles WHERE id IN (b.lender_id, b.borrower_id) ORDER BY id FOR UPDATE;
    IF EXISTS (SELECT 1 FROM public.profiles WHERE id IN (b.lender_id, b.borrower_id)
        AND (status <> 'active' OR kyc_status <> 'verified')) THEN RAISE EXCEPTION 'KYC_NOT_VERIFIED'; END IF;
    UPDATE public.bookings SET status = 'awaiting_payment' WHERE id = b.id;
    INSERT INTO public.audit_log(actor_id, action, target_id, before_value, after_value)
        VALUES (auth.uid(), 'approve_order', b.id::TEXT, to_jsonb(b.status), to_jsonb('awaiting_payment'::TEXT));
    RETURN jsonb_build_object('id', b.id, 'status', 'awaiting_payment');
END;
$$;

CREATE FUNCTION public.cancel_booking(p_booking_id UUID, p_reason TEXT DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings;
BEGIN
    IF NOT public.is_active_user() THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND OR b.borrower_id <> auth.uid() THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    IF b.status NOT IN ('requested', 'renter_accepted', 'awaiting_payment') THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    UPDATE public.bookings SET status = 'cancelled', decline_reason = nullif(btrim(p_reason), '') WHERE id = b.id;
    RETURN jsonb_build_object('id', b.id, 'status', 'cancelled');
END;
$$;

CREATE FUNCTION public.get_blocked_dates(p_item_id UUID)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_today DATE := (NOW() AT TIME ZONE 'Asia/Kathmandu')::DATE;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    IF NOT (public.item_is_public(p_item_id) OR public.is_admin()
        OR EXISTS (SELECT 1 FROM public.items WHERE id = p_item_id AND lender_id = auth.uid())) THEN
        RAISE EXCEPTION 'ITEM_UNAVAILABLE';
    END IF;
    RETURN jsonb_build_object(
        'ranges', coalesce((SELECT jsonb_agg(jsonb_build_object('start_date', start_date, 'end_date', end_date)
            ORDER BY start_date) FROM public.bookings WHERE item_id = p_item_id AND end_date >= v_today
            AND status IN ('renter_accepted', 'awaiting_payment', 'payment_submitted', 'payment_verified',
                'handed_over', 'returned', 'disputed')), '[]'::JSONB),
        'blocked_from', CASE WHEN EXISTS (SELECT 1 FROM public.bookings WHERE item_id = p_item_id
            AND (status = 'disputed' OR (status = 'handed_over' AND is_overdue))) THEN v_today END);
END;
$$;

REVOKE ALL ON FUNCTION public.renter_decide_booking(UUID, BOOLEAN, BOOLEAN, UUID, TEXT, TEXT),
    public.admin_approve_order(UUID, BOOLEAN, TEXT), public.cancel_booking(UUID, TEXT),
    public.get_blocked_dates(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.renter_decide_booking(UUID, BOOLEAN, BOOLEAN, UUID, TEXT, TEXT),
    public.admin_approve_order(UUID, BOOLEAN, TEXT), public.cancel_booking(UUID, TEXT),
    public.get_blocked_dates(UUID) TO authenticated;

DO $$ BEGIN
    IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.bookings;
    END IF;
END $$;

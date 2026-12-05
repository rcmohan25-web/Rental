-- Build 1.3 (Phase 8): eSewa payment gateway in TEST MODE (ePay v2, no real money).
--   1. Setting gateway_payments (on/off) and the error codes GATEWAY_DISABLED and GATEWAY_MISMATCH.
--   2. payment_intents: one row per attempt to pay a booking through eSewa. The amount is always the booking
--      snapshot total (rental_private.borrower_total), never a client value.
--   3. start_gateway_payment (Borrower): terms tick, then a new intent; a repeat with the same retry key returns
--      the same intent, so a double tap on Pay creates one payment. Older open intents of the booking are superseded.
--   4. service_complete_gateway_payment (service role, called by the Edge Function esewa after its server-side
--      status check): moves the booking to payment_verified exactly like admin_verify_payment (handover code,
--      contact unlocked). Replays return the first result; a wrong transaction id is refused; a wrong amount or a
--      booking that can no longer be paid is recorded (refund_due) and reported to the admins, never verified.
--   5. Reads: get_gateway_payment (Borrower, admin), admin_list_gateway_payments (admin, read-only).
--   6. Settlement and case decisions accept a completed eSewa payment (rental_private.payment_is_verified).
--   7. Job expire_payment_intents (every 5 minutes) marks abandoned intents expired.
-- The QR channels (eSewa, Khalti, bank) with a proof upload and the admin check stay exactly as before.
-- Owner: Srijan (built by Mohan, Build 1.3).

-- ---------------------------------------------------------------- 1. settings and events
CREATE OR REPLACE FUNCTION public.validate_setting()
RETURNS TRIGGER LANGUAGE plpgsql SET search_path = '' AS $$
DECLARE v_number NUMERIC; v_text TEXT;
BEGIN
    IF NEW.key NOT IN ('commission_rate', 'deposit_rate', 'min_deposit_amount', 'late_fee_multiplier',
        'return_grace_hours', 'legal_action_period_days', 'request_expiry_hours',
        'min_declared_value', 'auto_approve_orders', 'id_photo_retention_days',
        'min_app_version', 'service_notice', 'phone_required', 'gateway_payments') THEN RAISE EXCEPTION 'INVALID_KEY'; END IF;
    IF NEW.key IN ('min_app_version', 'service_notice') THEN
        IF jsonb_typeof(NEW.value) <> 'string' THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
        v_text := NEW.value #>> '{}';
        IF NEW.key = 'min_app_version' AND v_text !~ '^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$'
            THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
        IF NEW.key = 'service_notice' AND (length(v_text) > 280 OR v_text <> btrim(v_text))
            THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    ELSIF NEW.key IN ('auto_approve_orders', 'phone_required', 'gateway_payments') THEN
        IF jsonb_typeof(NEW.value) <> 'boolean' THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    ELSE
        IF jsonb_typeof(NEW.value) <> 'number' THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
        v_number := (NEW.value #>> '{}')::NUMERIC;
        IF v_number < 0 OR (NEW.key IN ('commission_rate', 'deposit_rate') AND v_number > 1)
            OR (NEW.key IN ('request_expiry_hours', 'legal_action_period_days', 'id_photo_retention_days')
                AND v_number <= 0)
            THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
        IF NEW.key IN ('commission_rate', 'deposit_rate') AND v_number <> round(v_number, 4)
            THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
        IF NEW.key IN ('min_deposit_amount', 'min_declared_value', 'id_photo_retention_days')
            AND v_number <> trunc(v_number) THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    END IF;
    RETURN NEW;
END;
$$;

-- eSewa in test mode is on for the prototype; an admin can switch it off (the QR channels stay).
INSERT INTO public.app_settings(key, value) VALUES ('gateway_payments', 'true'::JSONB) ON CONFLICT (key) DO NOTHING;

-- The app reads gateway_payments to decide whether to offer "Pay with eSewa".
CREATE OR REPLACE FUNCTION public.get_public_settings()
RETURNS JSONB LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
    SELECT coalesce(jsonb_object_agg(key, value), '{}'::JSONB) FROM public.app_settings
    WHERE key IN ('commission_rate', 'deposit_rate', 'min_deposit_amount', 'late_fee_multiplier',
        'return_grace_hours', 'request_expiry_hours', 'min_declared_value', 'gateway_payments');
$$;

-- New admin event: an eSewa payment arrived for a booking that could not take it (refund it by hand).
CREATE OR REPLACE FUNCTION rental_private.notification_events()
RETURNS TEXT[] LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
    SELECT ARRAY['welcome', 'booking_requested', 'booking_declined', 'booking_expired', 'booking_cancelled',
        'booking_renter_accepted', 'booking_awaiting_payment', 'booking_payment_submitted', 'booking_payment_verified',
        'booking_handed_over', 'booking_returned', 'booking_completed', 'booking_disputed', 'payout_paid', 'refund_paid',
        'reminder_return_tomorrow', 'reminder_return_today', 'reminder_pickup_today', 'reminder_pay_now',
        'reminder_request_expiring', 'review_received', 'report_reviewed', 'receipt_disagreement', 'return_issue',
        'damage_report', 'case_escalation_due', 'booking_overdue', 'report_submitted', 'gateway_refund_due'];
$$;
REVOKE ALL ON FUNCTION rental_private.notification_events() FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------- 2. money helpers
-- What the Borrower pays for a booking. Build 1.4 adds the delivery fee here, so every caller follows.
CREATE FUNCTION rental_private.borrower_total(b public.bookings)
RETURNS NUMERIC LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
    SELECT b.rental_fee + b.deposit_amount;
$$;
REVOKE ALL ON FUNCTION rental_private.borrower_total(public.bookings) FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------- 3. payment intents
CREATE TABLE public.payment_intents (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    booking_id UUID NOT NULL REFERENCES public.bookings(id),
    borrower_id UUID NOT NULL REFERENCES public.profiles(id),
    gateway TEXT NOT NULL DEFAULT 'esewa' CHECK (gateway IN ('esewa')),
    -- The id eSewa sees (transaction_uuid): letters, digits and dashes only.
    transaction_uuid TEXT NOT NULL UNIQUE CHECK (transaction_uuid ~ '^[A-Za-z0-9-]{8,64}$'),
    amount NUMERIC(16,2) NOT NULL CHECK (amount > 0 AND amount = trunc(amount)),
    status TEXT NOT NULL DEFAULT 'pending'
        CHECK (status IN ('pending', 'completed', 'failed', 'expired', 'superseded', 'refund_due')),
    gateway_ref TEXT,
    gateway_status TEXT,
    failure_reason TEXT,
    check_count INTEGER NOT NULL DEFAULT 0 CHECK (check_count >= 0),
    created_at TIMESTAMPTZ NOT NULL DEFAULT clock_timestamp(),
    expires_at TIMESTAMPTZ NOT NULL DEFAULT clock_timestamp() + INTERVAL '30 minutes',
    checked_at TIMESTAMPTZ,
    completed_at TIMESTAMPTZ,
    CHECK (status <> 'completed' OR (gateway_ref IS NOT NULL AND completed_at IS NOT NULL))
);
CREATE INDEX payment_intents_booking ON public.payment_intents(booking_id, created_at DESC);
CREATE INDEX payment_intents_open ON public.payment_intents(status, expires_at) WHERE status = 'pending';
-- At most one completed eSewa payment per booking.
CREATE UNIQUE INDEX payment_intents_one_completed ON public.payment_intents(booking_id) WHERE status = 'completed';
ALTER TABLE public.payment_intents ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.payment_intents FROM PUBLIC, anon, authenticated;
-- No client access: get_gateway_payment and admin_list_gateway_payments read it.

-- A gateway payment is a booking_payments row too, so every existing read (admin Orders, settlement) sees it.
ALTER TABLE public.booking_payments
    ADD COLUMN source TEXT NOT NULL DEFAULT 'manual' CHECK (source IN ('manual', 'gateway')),
    ADD COLUMN intent_id UUID REFERENCES public.payment_intents(id);
ALTER TABLE public.booking_payments ADD CONSTRAINT booking_payments_gateway_intent
    CHECK ((source = 'gateway') = (intent_id IS NOT NULL));
CREATE UNIQUE INDEX booking_payments_intent ON public.booking_payments(intent_id) WHERE intent_id IS NOT NULL;

-- ---------------------------------------------------------------- 4. start (Borrower)
CREATE FUNCTION public.start_gateway_payment(p_booking_id UUID, p_terms_accepted BOOLEAN, p_terms_id UUID,
    p_app_version TEXT, p_idempotency_key UUID DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings; v_version TEXT; v_result JSONB; v_on BOOLEAN; i public.payment_intents;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    IF NOT public.is_active_user() THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND OR b.borrower_id <> auth.uid() THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    -- Same key, same booking: the first intent again (double tap, lost response).
    IF p_idempotency_key IS NOT NULL THEN
        SELECT result INTO v_result FROM public.idempotency_keys
            WHERE user_id = auth.uid() AND operation = 'start_gateway_payment' AND key = p_idempotency_key;
        IF FOUND THEN
            IF v_result ->> 'booking_id' IS DISTINCT FROM p_booking_id::TEXT THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
            RETURN v_result;
        END IF;
    END IF;
    SELECT (value #>> '{}')::BOOLEAN INTO v_on FROM public.app_settings
        WHERE key = 'gateway_payments' AND jsonb_typeof(value) = 'boolean';
    IF v_on IS DISTINCT FROM TRUE THEN RAISE EXCEPTION 'GATEWAY_DISABLED'; END IF;
    IF b.status <> 'awaiting_payment' OR b.snapshot_recorded_at IS NULL THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    PERFORM 1 FROM public.profiles WHERE id IN (b.lender_id, b.borrower_id) ORDER BY id FOR UPDATE;
    IF EXISTS (SELECT 1 FROM public.profiles WHERE id IN (b.lender_id, b.borrower_id)
        AND (status <> 'active' OR kyc_status <> 'verified')) THEN RAISE EXCEPTION 'KYC_NOT_VERIFIED'; END IF;
    IF p_terms_accepted IS DISTINCT FROM TRUE THEN RAISE EXCEPTION 'TERMS_NOT_ACCEPTED'; END IF;
    IF coalesce(length(btrim(p_app_version)), 0) = 0 THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    SELECT t.version INTO v_version FROM public.booking_terms bt JOIN public.terms_documents t ON t.id = bt.terms_document_id
        WHERE bt.booking_id = b.id AND bt.audience = 'borrower' AND t.id = p_terms_id;
    IF NOT FOUND THEN RAISE EXCEPTION 'TERMS_VERSION_MISMATCH'; END IF;
    PERFORM rental_private.require_booking_integrity(b.id, 'renter');
    -- The Borrower ticks the terms just before paying (the same rule as the QR payment).
    INSERT INTO public.terms_acceptances(booking_id, user_id, role, terms_document_id, accepted_version, app_version)
        VALUES (b.id, auth.uid(), 'borrower', p_terms_id, v_version, p_app_version) ON CONFLICT DO NOTHING;
    -- Earlier open attempts are superseded; if one of them still completes at eSewa it is honoured (see below).
    UPDATE public.payment_intents SET status = 'superseded' WHERE booking_id = b.id AND status = 'pending';
    INSERT INTO public.payment_intents(booking_id, borrower_id, transaction_uuid, amount)
        VALUES (b.id, auth.uid(),
            'RNT-' || to_char(NOW() AT TIME ZONE 'Asia/Kathmandu', 'YYMMDD') || '-'
                || substr(replace(gen_random_uuid()::TEXT, '-', ''), 1, 20),
            rental_private.borrower_total(b))
        RETURNING * INTO i;
    v_result := jsonb_build_object('intent_id', i.id, 'booking_id', b.id, 'gateway', i.gateway,
        'transaction_uuid', i.transaction_uuid, 'amount', i.amount::BIGINT, 'expires_at', i.expires_at, 'test_mode', TRUE);
    IF p_idempotency_key IS NOT NULL THEN
        INSERT INTO public.idempotency_keys(user_id, operation, key, result)
            VALUES (auth.uid(), 'start_gateway_payment', p_idempotency_key, v_result);
    END IF;
    RETURN v_result;
END;
$$;
REVOKE ALL ON FUNCTION public.start_gateway_payment(UUID, BOOLEAN, UUID, TEXT, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.start_gateway_payment(UUID, BOOLEAN, UUID, TEXT, UUID) TO authenticated;

-- ---------------------------------------------------------------- 5. service functions (Edge Function esewa)
-- The intent with what the Edge Function needs to check the caller and to ask eSewa. Service role only.
CREATE FUNCTION public.service_gateway_intent(p_intent_id UUID)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE i public.payment_intents;
BEGIN
    PERFORM rental_private.require_service_role();
    SELECT * INTO i FROM public.payment_intents WHERE id = p_intent_id;
    IF NOT FOUND THEN RAISE EXCEPTION 'NOT_FOUND'; END IF;
    RETURN jsonb_build_object('intent_id', i.id, 'booking_id', i.booking_id, 'borrower_id', i.borrower_id,
        'transaction_uuid', i.transaction_uuid, 'amount', i.amount::BIGINT, 'status', i.status,
        'gateway_ref', i.gateway_ref, 'expires_at', i.expires_at,
        'booking_status', (SELECT status FROM public.bookings WHERE id = i.booking_id));
END;
$$;

-- Records eSewa's answer for one intent. Never raises for a gateway outcome (so the record is kept); returns
-- {intent_id, booking_id, result, booking_status, error?}. result: completed, already_completed, pending, failed,
-- refund_due. Raises only for a call that is wrong in itself: NOT_FOUND, GATEWAY_MISMATCH, INVALID_VALUE.
CREATE FUNCTION public.service_complete_gateway_payment(p_intent_id UUID, p_transaction_uuid TEXT,
    p_gateway_status TEXT, p_total_amount NUMERIC, p_gateway_ref TEXT DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE i public.payment_intents; b public.bookings; v_status TEXT := upper(btrim(coalesce(p_gateway_status, '')));
    v_reason TEXT; v_payment UUID;
BEGIN
    PERFORM rental_private.require_service_role();
    SELECT * INTO i FROM public.payment_intents WHERE id = p_intent_id FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'NOT_FOUND'; END IF;
    -- A callback for another transaction (forged or mixed up) never touches this intent.
    IF p_transaction_uuid IS DISTINCT FROM i.transaction_uuid THEN RAISE EXCEPTION 'GATEWAY_MISMATCH'; END IF;
    IF v_status = '' THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    -- Replay: the first result stands, nothing is written twice.
    IF i.status = 'completed' THEN
        RETURN jsonb_build_object('intent_id', i.id, 'booking_id', i.booking_id, 'result', 'already_completed',
            'booking_status', (SELECT status FROM public.bookings WHERE id = i.booking_id));
    END IF;
    IF i.status IN ('failed', 'refund_due') THEN
        RETURN jsonb_build_object('intent_id', i.id, 'booking_id', i.booking_id, 'result', i.status,
            'error', i.failure_reason, 'booking_status', (SELECT status FROM public.bookings WHERE id = i.booking_id));
    END IF;
    UPDATE public.payment_intents SET gateway_status = left(v_status, 40), checked_at = NOW(),
        check_count = check_count + 1 WHERE id = i.id;
    IF v_status <> 'COMPLETE' THEN
        -- eSewa says the money did not arrive (or was given back): the attempt is over.
        IF v_status IN ('CANCELED', 'CANCELLED', 'FULL_REFUND', 'PARTIAL_REFUND', 'NOT_FOUND') AND
            (v_status <> 'NOT_FOUND' OR i.expires_at < NOW()) THEN
            UPDATE public.payment_intents SET status = 'failed', failure_reason = lower(v_status) WHERE id = i.id;
            RETURN jsonb_build_object('intent_id', i.id, 'booking_id', i.booking_id, 'result', 'failed',
                'error', lower(v_status), 'booking_status', (SELECT status FROM public.bookings WHERE id = i.booking_id));
        END IF;
        RETURN jsonb_build_object('intent_id', i.id, 'booking_id', i.booking_id, 'result', 'pending',
            'booking_status', (SELECT status FROM public.bookings WHERE id = i.booking_id));
    END IF;
    IF coalesce(length(btrim(p_gateway_ref)), 0) = 0 THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    -- Money arrived. A different amount is never accepted as payment.
    IF p_total_amount IS NULL OR p_total_amount <> i.amount THEN
        v_reason := 'amount_mismatch';
    END IF;
    SELECT * INTO b FROM public.bookings WHERE id = i.booking_id FOR UPDATE;
    IF v_reason IS NULL AND (b.status NOT IN ('awaiting_payment', 'payment_submitted')
        OR i.amount <> rental_private.borrower_total(b)) THEN v_reason := 'booking_not_payable'; END IF;
    IF v_reason IS NULL THEN
        PERFORM 1 FROM public.profiles WHERE id IN (b.lender_id, b.borrower_id) ORDER BY id FOR UPDATE;
        IF EXISTS (SELECT 1 FROM public.profiles WHERE id IN (b.lender_id, b.borrower_id)
            AND (status <> 'active' OR kyc_status <> 'verified')) THEN v_reason := 'kyc_not_verified'; END IF;
    END IF;
    IF v_reason IS NULL AND NOT EXISTS (SELECT 1 FROM public.terms_acceptances
        WHERE booking_id = b.id AND role = 'borrower') THEN v_reason := 'terms_not_accepted'; END IF;
    IF v_reason IS NOT NULL THEN
        -- Paid but not usable: Sapati refunds it by hand. The admins are told.
        UPDATE public.payment_intents SET status = 'refund_due', failure_reason = v_reason,
            gateway_ref = left(btrim(p_gateway_ref), 100) WHERE id = i.id;
        INSERT INTO public.notifications(user_id, booking_id, event)
            SELECT id, i.booking_id, 'gateway_refund_due' FROM public.profiles WHERE role = 'admin' AND status = 'active';
        INSERT INTO public.audit_log(actor_id, action, target_id, before_value, after_value)
            VALUES (i.borrower_id, 'gateway_refund_due', i.booking_id::TEXT, jsonb_build_object('intent', i.id),
                jsonb_build_object('reason', v_reason, 'amount', p_total_amount, 'ref', left(btrim(p_gateway_ref), 100)));
        RETURN jsonb_build_object('intent_id', i.id, 'booking_id', i.booking_id, 'result', 'refund_due',
            'error', v_reason, 'booking_status', b.status);
    END IF;
    -- A proof the Borrower also uploaded for this booking is closed: the eSewa payment wins.
    UPDATE public.booking_payments SET status = 'rejected', reviewed_at = clock_timestamp(),
        reason = 'Paid online through eSewa. Sapati returns this transfer by hand.'
        WHERE booking_id = b.id AND status = 'submitted';
    PERFORM rental_private.require_booking_integrity(b.id, 'renter');
    PERFORM rental_private.require_booking_integrity(b.id, 'borrower');
    UPDATE public.payment_intents SET status = 'completed', completed_at = NOW(),
        gateway_ref = left(btrim(p_gateway_ref), 100) WHERE id = i.id;
    INSERT INTO public.booking_payments(booking_id, submitted_by, proof_path, reference, channel, status,
        amount_received, reviewed_at, source, intent_id)
        VALUES (b.id, b.borrower_id, 'gateway/esewa/' || i.transaction_uuid, left(btrim(p_gateway_ref), 100), 'esewa',
            'verified', i.amount, clock_timestamp(), 'gateway', i.id)
        RETURNING id INTO v_payment;
    -- The same state change as admin_verify_payment: handover code issued, contact details unlocked.
    UPDATE public.bookings SET status = 'payment_verified' WHERE id = b.id;
    PERFORM rental_private.prepare_handover_code(b.id);
    INSERT INTO public.audit_log(actor_id, action, target_id, before_value, after_value)
        VALUES (b.borrower_id, 'gateway_verify_payment', b.id::TEXT, jsonb_build_object('status', b.status),
            jsonb_build_object('status', 'payment_verified', 'amount_received', i.amount, 'gateway', 'esewa',
                'ref', left(btrim(p_gateway_ref), 100), 'payment_id', v_payment));
    RETURN jsonb_build_object('intent_id', i.id, 'booking_id', b.id, 'result', 'completed',
        'booking_status', 'payment_verified');
END;
$$;
REVOKE ALL ON FUNCTION public.service_gateway_intent(UUID),
    public.service_complete_gateway_payment(UUID, TEXT, TEXT, NUMERIC, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.service_gateway_intent(UUID),
    public.service_complete_gateway_payment(UUID, TEXT, TEXT, NUMERIC, TEXT) TO service_role;

-- ---------------------------------------------------------------- 6. reads
-- The newest eSewa attempt of a booking: the Borrower and admins. Null when there is none.
CREATE FUNCTION public.get_gateway_payment(p_booking_id UUID)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings; i public.payment_intents;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id;
    IF NOT FOUND OR NOT (b.borrower_id = auth.uid() OR public.is_admin()) THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    SELECT * INTO i FROM public.payment_intents WHERE booking_id = b.id ORDER BY created_at DESC LIMIT 1;
    IF NOT FOUND THEN RETURN NULL; END IF;
    RETURN jsonb_build_object('intent_id', i.id, 'booking_id', i.booking_id, 'gateway', i.gateway,
        'transaction_uuid', i.transaction_uuid, 'amount', i.amount::BIGINT, 'status', i.status,
        'gateway_ref', i.gateway_ref, 'failure_reason', i.failure_reason, 'created_at', i.created_at,
        'expires_at', i.expires_at, 'completed_at', i.completed_at, 'test_mode', TRUE);
END;
$$;

-- Every eSewa attempt for the admin Payments page. Read-only: nothing here changes money.
CREATE FUNCTION public.admin_list_gateway_payments(p_status TEXT DEFAULT NULL, p_limit INTEGER DEFAULT 100)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    IF p_status IS NOT NULL AND p_status NOT IN ('pending', 'completed', 'failed', 'expired', 'superseded', 'refund_due')
        THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    RETURN (SELECT coalesce(jsonb_agg(x ORDER BY x.created_at DESC), '[]'::JSONB) FROM (
        SELECT i.id AS intent_id, i.booking_id, i.gateway, i.transaction_uuid, i.amount::BIGINT AS amount, i.status,
            i.gateway_ref, i.gateway_status, i.failure_reason, i.created_at, i.completed_at, i.expires_at,
            it.title AS item_title, p.display_name AS borrower_name, b.status AS booking_status
        FROM public.payment_intents i
        JOIN public.bookings b ON b.id = i.booking_id
        LEFT JOIN public.items it ON it.id = b.item_id
        LEFT JOIN public.profiles p ON p.id = i.borrower_id
        WHERE p_status IS NULL OR i.status = p_status
        ORDER BY i.created_at DESC
        LIMIT least(greatest(coalesce(p_limit, 100), 1), 500)) x);
END;
$$;
REVOKE ALL ON FUNCTION public.get_gateway_payment(UUID), public.admin_list_gateway_payments(TEXT, INTEGER)
    FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_gateway_payment(UUID), public.admin_list_gateway_payments(TEXT, INTEGER)
    TO authenticated;

-- ---------------------------------------------------------------- 7. verification helper and settlement
-- One verified payment of the snapshot total: a manual one (proof file in the Borrower's folder, admin review) or
-- an eSewa one (completed intent, same amount, eSewa reference).
CREATE FUNCTION rental_private.payment_is_verified(b public.bookings)
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
    SELECT (SELECT count(*) FROM public.booking_payments WHERE booking_id = b.id AND status = 'verified') = 1
       AND (EXISTS (SELECT 1 FROM public.booking_payments p WHERE p.booking_id = b.id AND p.status = 'verified'
                AND p.source = 'manual' AND p.submitted_by = b.borrower_id
                AND p.amount_received = rental_private.borrower_total(b)
                AND p.reviewed_at IS NOT NULL AND p.reviewed_by IS NOT NULL
                AND length(btrim(p.reference)) > 0 AND split_part(p.proof_path, '/', 1) = b.borrower_id::TEXT
                AND split_part(p.proof_path, '/', 2) = b.id::TEXT
                AND EXISTS (SELECT 1 FROM storage.objects WHERE bucket_id = 'payment-proof' AND name = p.proof_path))
         OR EXISTS (SELECT 1 FROM public.booking_payments p JOIN public.payment_intents i ON i.id = p.intent_id
                WHERE p.booking_id = b.id AND p.status = 'verified' AND p.source = 'gateway'
                AND p.submitted_by = b.borrower_id AND p.amount_received = rental_private.borrower_total(b)
                AND i.booking_id = b.id AND i.status = 'completed' AND i.amount = p.amount_received
                AND length(btrim(coalesce(i.gateway_ref, ''))) > 0));
$$;
REVOKE ALL ON FUNCTION rental_private.payment_is_verified(public.bookings) FROM PUBLIC, anon, authenticated;

-- admin_verify_payment: the exact total now comes from rental_private.borrower_total. Manual payments only.
CREATE OR REPLACE FUNCTION public.admin_verify_payment(p_booking_id UUID, p_approve BOOLEAN,
    p_amount_received INTEGER DEFAULT NULL, p_reason TEXT DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings; pay public.booking_payments;
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    IF p_approve IS NULL THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND OR b.status <> 'payment_submitted' THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    SELECT * INTO pay FROM public.booking_payments WHERE booking_id = b.id AND status = 'submitted' FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    IF p_approve THEN
        IF p_amount_received IS NULL OR p_amount_received <> rental_private.borrower_total(b)
            THEN RAISE EXCEPTION 'AMOUNT_MISMATCH'; END IF;
        PERFORM 1 FROM public.profiles WHERE id IN (b.lender_id, b.borrower_id) ORDER BY id FOR UPDATE;
        IF EXISTS (SELECT 1 FROM public.profiles WHERE id IN (b.lender_id, b.borrower_id)
            AND (status <> 'active' OR kyc_status <> 'verified')) THEN RAISE EXCEPTION 'KYC_NOT_VERIFIED'; END IF;
        PERFORM rental_private.require_booking_integrity(b.id, 'renter');
        PERFORM rental_private.require_booking_integrity(b.id, 'borrower');
        UPDATE public.booking_payments SET status = 'verified', amount_received = p_amount_received,
            reviewed_at = clock_timestamp(), reviewed_by = auth.uid() WHERE id = pay.id;
        UPDATE public.bookings SET status = 'payment_verified' WHERE id = b.id;
        PERFORM rental_private.prepare_handover_code(b.id);
        INSERT INTO public.audit_log(actor_id, action, target_id, before_value, after_value)
            VALUES (auth.uid(), 'verify_payment', b.id::TEXT, jsonb_build_object('status', b.status),
                jsonb_build_object('status', 'payment_verified', 'amount_received', p_amount_received));
        RETURN jsonb_build_object('id', b.id, 'status', 'payment_verified', 'payment_status', 'verified');
    END IF;
    IF coalesce(length(btrim(p_reason)), 0) = 0 THEN RAISE EXCEPTION 'REASON_REQUIRED'; END IF;
    UPDATE public.booking_payments SET status = 'rejected', reason = btrim(p_reason), amount_received = p_amount_received,
        reviewed_at = clock_timestamp(), reviewed_by = auth.uid() WHERE id = pay.id;
    UPDATE public.bookings SET status = 'awaiting_payment' WHERE id = b.id;
    INSERT INTO public.audit_log(actor_id, action, target_id, before_value, after_value)
        VALUES (auth.uid(), 'reject_payment', b.id::TEXT, jsonb_build_object('status', b.status),
            jsonb_build_object('status', 'awaiting_payment', 'reason', btrim(p_reason)));
    RETURN jsonb_build_object('id', b.id, 'status', 'awaiting_payment', 'payment_status', 'rejected');
END;
$$;

-- settle_booking and admin_resolve_case: unchanged except the payment check (copied from their latest version).
CREATE OR REPLACE FUNCTION public.settle_booking(p_booking_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE b public.bookings; h public.handover_records; r public.handover_records; v_ledger JSONB; v_late JSONB;
    v_fee NUMERIC := 0; v_recoverable NUMERIC := 0; v_note TEXT;
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id=p_booking_id FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    PERFORM rental_private.require_booking_integrity(b.id,'renter');
    PERFORM rental_private.require_booking_integrity(b.id,'borrower');
    IF b.status='completed' AND EXISTS(SELECT 1 FROM public.booking_cases WHERE booking_id=b.id AND resolved_at IS NOT NULL) THEN
        IF (SELECT count(*) FROM public.ledger_entries WHERE booking_id=b.id)<>2 THEN RAISE EXCEPTION 'LEDGER_MISMATCH'; END IF;
        SELECT jsonb_agg(jsonb_build_object('id',id,'kind',kind,'amount',amount,'status',status) ORDER BY kind)
            INTO v_ledger FROM public.ledger_entries WHERE booking_id=b.id;
        RETURN jsonb_build_object('id',b.id,'status','completed','already_settled',TRUE,'ledger',v_ledger);
    END IF;
    IF b.status='completed' THEN
        IF (SELECT count(*) FROM public.ledger_entries WHERE booking_id=b.id)<>2
            OR NOT EXISTS(SELECT 1 FROM public.ledger_entries WHERE booking_id=b.id AND kind='lender_earning'
                AND user_id=b.lender_id AND amount=b.lender_earning)
            OR NOT EXISTS(SELECT 1 FROM public.ledger_entries WHERE booking_id=b.id AND kind='deposit_refund'
                AND user_id=b.borrower_id AND amount=b.deposit_amount)
            THEN RAISE EXCEPTION 'LEDGER_MISMATCH'; END IF;
        SELECT jsonb_agg(jsonb_build_object('id',id,'kind',kind,'amount',amount,'status',status) ORDER BY kind)
            INTO v_ledger FROM public.ledger_entries WHERE booking_id=b.id;
        RETURN jsonb_build_object('id',b.id,'status','completed','already_settled',TRUE,'ledger',v_ledger);
    END IF;
    IF b.status<>'returned' OR b.returned_at IS NULL THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    -- Build 1.3: a manual payment (proof file, admin review) or a completed eSewa payment.
    IF NOT rental_private.payment_is_verified(b) THEN RAISE EXCEPTION 'PAYMENT_NOT_VERIFIED'; END IF;
    SELECT * INTO h FROM public.handover_records WHERE booking_id=b.id AND stage='pickup';
    IF NOT FOUND OR h.recorded_by<>b.lender_id OR h.checklist IS NULL
        OR jsonb_typeof(h.checklist)<>'object' OR h.checklist='{}'::JSONB
        OR h.borrower_face_path=ANY(h.item_photo_paths) OR h.borrower_id_photo_path=ANY(h.item_photo_paths)
        OR NOT rental_private.evidence_paths_valid(b.id,b.lender_id,h.item_photo_paths)
        OR NOT rental_private.evidence_paths_valid(b.id,b.lender_id,ARRAY[h.borrower_face_path,h.borrower_id_photo_path])
        THEN RAISE EXCEPTION 'HANDOVER_MISSING'; END IF;
    SELECT * INTO r FROM public.handover_records WHERE booking_id=b.id AND stage='return';
    IF NOT FOUND OR r.recorded_by<>b.lender_id OR r.recorded_at<h.recorded_at
        OR b.returned_at<>r.recorded_at
        OR NOT rental_private.evidence_paths_valid(b.id,b.lender_id,r.item_photo_paths)
        THEN RAISE EXCEPTION 'RETURN_EVIDENCE_MISSING'; END IF;
    IF r.no_issues IS DISTINCT FROM TRUE
        OR EXISTS(SELECT 1 FROM public.damage_reports WHERE booking_id=b.id)
        OR EXISTS(SELECT 1 FROM public.receipt_confirmations WHERE booking_id=b.id AND NOT condition_ok)
        THEN RAISE EXCEPTION 'OPEN_CASE_EXISTS'; END IF;
    IF EXISTS(SELECT 1 FROM public.ledger_entries WHERE booking_id=b.id) THEN RAISE EXCEPTION 'LEDGER_MISMATCH'; END IF;

    -- Late rule (approved 3 Dec 2026).
    v_late := rental_private.late_fee(b);
    IF v_late IS NULL THEN RAISE EXCEPTION 'SETTING_UNAVAILABLE'; END IF;
    v_fee := (v_late->>'fee')::NUMERIC;
    v_recoverable := greatest((v_late->>'uncapped_fee')::NUMERIC - v_fee, 0);

    INSERT INTO public.ledger_entries(booking_id, user_id, kind, amount, status, reference, paid_at)
    SELECT b.id, x.user_id, x.kind, x.amount,
        CASE WHEN x.amount = 0 THEN 'paid' ELSE 'due' END,
        CASE WHEN x.amount = 0 THEN 'NOTHING_DUE' END,
        CASE WHEN x.amount = 0 THEN NOW() END
    FROM (VALUES (b.lender_id, 'lender_earning', b.lender_earning + v_fee),
                 (b.borrower_id, 'deposit_refund', b.deposit_amount - v_fee)) AS x(user_id, kind, amount);
    IF v_fee > 0 THEN
        v_note := format('Late return: %s day(s) x NPR %s x %s = NPR %s, taken from the deposit%s.',
            v_late->>'late_days', b.agreed_daily_rate::INTEGER, v_late->>'multiplier', (v_late->>'uncapped_fee'),
            CASE WHEN v_recoverable > 0 THEN format(' (capped at the deposit, NPR %s recorded to recover offline)',
                v_recoverable::INTEGER) ELSE '' END);
        INSERT INTO public.booking_cases(booking_id, decision, deduction_amount, recoverable_amount, resolution_note,
            resolved_by, resolved_at)
            VALUES (b.id, 'deduct', v_fee, v_recoverable, v_note, auth.uid(), NOW());
    END IF;
    UPDATE public.bookings SET status='completed' WHERE id=b.id;
    SELECT jsonb_agg(jsonb_build_object('id',id,'kind',kind,'amount',amount,'status',status) ORDER BY kind)
        INTO v_ledger FROM public.ledger_entries WHERE booking_id=b.id;
    INSERT INTO public.audit_log(actor_id,action,target_id,before_value,after_value)
        VALUES(auth.uid(),'settle_booking',b.id::TEXT,jsonb_build_object('status',b.status),
            jsonb_build_object('status','completed','ledger',v_ledger,'late',v_late));
    RETURN jsonb_build_object('id',b.id,'status','completed','already_settled',FALSE,'ledger',v_ledger,
        'late_days',(v_late->>'late_days')::INTEGER,'late_fee',v_fee::INTEGER,'recoverable_amount',v_recoverable::INTEGER);
END;
$function$;
CREATE OR REPLACE FUNCTION public.admin_resolve_case(p_booking_id uuid, p_decision text, p_deduction_amount integer DEFAULT NULL::integer, p_note text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE b public.bookings; k public.booking_cases; v_note TEXT := btrim(p_note); v_deduct NUMERIC;
    v_recoverable NUMERIC := 0; v_claim NUMERIC; v_period NUMERIC; v_has_return BOOLEAN; v_ledger JSONB;
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    IF p_decision IS NULL OR p_decision NOT IN ('open_dispute', 'no_deduction', 'deduct', 'escalate')
        THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    IF coalesce(length(v_note), 0) = 0 THEN RAISE EXCEPTION 'NOTE_REQUIRED'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    SELECT * INTO k FROM public.booking_cases WHERE booking_id = b.id FOR UPDATE;
    v_has_return := EXISTS (SELECT 1 FROM public.handover_records WHERE booking_id = b.id AND stage = 'return');

    IF p_decision = 'open_dispute' THEN
        IF b.status = 'returned' THEN
            UPDATE public.bookings SET status = 'disputed' WHERE id = b.id;
        ELSIF b.status = 'handed_over' THEN
            IF rental_private.is_past_grace(b.end_date) IS NULL THEN RAISE EXCEPTION 'SETTING_UNAVAILABLE'; END IF;
            IF NOT rental_private.is_past_grace(b.end_date) THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
            UPDATE public.bookings SET status = 'disputed', is_overdue = TRUE WHERE id = b.id;
        ELSE
            RAISE EXCEPTION 'INVALID_STATE';
        END IF;
        INSERT INTO public.booking_cases(booking_id, opened_by, opened_at, open_note)
            VALUES (b.id, auth.uid(), NOW(), v_note)
            ON CONFLICT (booking_id) DO UPDATE SET opened_by = EXCLUDED.opened_by,
                opened_at = EXCLUDED.opened_at, open_note = EXCLUDED.open_note;
        INSERT INTO public.audit_log(actor_id, action, target_id, before_value, after_value)
            VALUES (auth.uid(), 'open_dispute', b.id::TEXT, jsonb_build_object('status', b.status),
                jsonb_build_object('status', 'disputed', 'note', v_note));
        RETURN jsonb_build_object('id', b.id, 'decision', p_decision, 'status', 'disputed');
    END IF;

    IF p_decision = 'escalate' THEN
        IF b.status <> 'disputed' OR k.escalated_at IS NOT NULL THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
        v_period := rental_private.setting_number('legal_action_period_days');
        IF v_period IS NULL THEN RAISE EXCEPTION 'SETTING_UNAVAILABLE'; END IF;
        -- Escalation (offline legal process) only after the legal action period from the due date.
        IF NOW() < rental_private.booking_due_at(b.end_date) + make_interval(days => v_period::INTEGER)
            THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
        INSERT INTO public.booking_cases(booking_id, escalated_by, escalated_at, escalation_note)
            VALUES (b.id, auth.uid(), NOW(), v_note)
            ON CONFLICT (booking_id) DO UPDATE SET escalated_by = EXCLUDED.escalated_by,
                escalated_at = EXCLUDED.escalated_at, escalation_note = EXCLUDED.escalation_note;
        UPDATE public.damage_reports SET status = 'escalated', escalated_at = NOW()
            WHERE booking_id = b.id AND status = 'open';
        INSERT INTO public.audit_log(actor_id, action, target_id, before_value, after_value)
            VALUES (auth.uid(), 'escalate_case', b.id::TEXT, NULL, jsonb_build_object('note', v_note));
        RETURN jsonb_build_object('id', b.id, 'decision', p_decision, 'status', b.status, 'escalated', TRUE);
    END IF;

    -- no_deduction or deduct: final decision, writes the ledger and completes the booking.
    IF b.status NOT IN ('returned', 'disputed') THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    -- Without a recorded return only an escalated (non-return) case can be closed.
    IF NOT v_has_return AND k.escalated_at IS NULL THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    IF p_decision = 'no_deduction' THEN
        IF coalesce(p_deduction_amount, 0) <> 0 THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
        v_deduct := 0;
    ELSE
        IF p_deduction_amount IS NULL OR p_deduction_amount <= 0 OR p_deduction_amount > b.deposit_amount
            THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
        v_deduct := p_deduction_amount;
    END IF;
    PERFORM rental_private.require_booking_integrity(b.id, 'renter');
    PERFORM rental_private.require_booking_integrity(b.id, 'borrower');
    -- Build 1.3: a manual payment or a completed eSewa payment of the snapshot total.
    IF NOT EXISTS (SELECT 1 FROM public.booking_payments WHERE booking_id = b.id AND status = 'verified'
        AND amount_received = rental_private.borrower_total(b)) THEN RAISE EXCEPTION 'PAYMENT_NOT_VERIFIED'; END IF;
    IF NOT EXISTS (SELECT 1 FROM public.handover_records WHERE booking_id = b.id AND stage = 'pickup')
        THEN RAISE EXCEPTION 'HANDOVER_MISSING'; END IF;
    IF EXISTS (SELECT 1 FROM public.ledger_entries WHERE booking_id = b.id) THEN RAISE EXCEPTION 'LEDGER_MISMATCH'; END IF;
    -- What stays open after the whole deposit is used is recorded for offline recovery, never executed.
    IF v_deduct = b.deposit_amount THEN
        SELECT max(claimed_amount) INTO v_claim FROM public.damage_reports
            WHERE booking_id = b.id AND status IN ('open', 'escalated');
        IF v_claim IS NOT NULL THEN
            v_recoverable := greatest(v_claim - v_deduct, 0);
        ELSIF NOT v_has_return THEN
            v_recoverable := greatest(b.declared_value_snapshot - v_deduct, 0);
        END IF;
    END IF;
    INSERT INTO public.ledger_entries(booking_id, user_id, kind, amount, status, reference, paid_at)
    SELECT b.id, x.user_id, x.kind, x.amount,
        CASE WHEN x.amount = 0 THEN 'paid' ELSE 'due' END,
        CASE WHEN x.amount = 0 THEN 'NOTHING_DUE' END,
        CASE WHEN x.amount = 0 THEN NOW() END
    FROM (VALUES (b.lender_id, 'lender_earning', b.lender_earning + v_deduct),
                 (b.borrower_id, 'deposit_refund', b.deposit_amount - v_deduct)) AS x(user_id, kind, amount);
    UPDATE public.damage_reports SET status = 'resolved' WHERE booking_id = b.id AND status IN ('open', 'escalated');
    INSERT INTO public.booking_cases(booking_id, decision, deduction_amount, recoverable_amount, resolution_note,
        resolved_by, resolved_at)
        VALUES (b.id, p_decision, v_deduct, v_recoverable, v_note, auth.uid(), NOW())
        ON CONFLICT (booking_id) DO UPDATE SET decision = EXCLUDED.decision,
            deduction_amount = EXCLUDED.deduction_amount, recoverable_amount = EXCLUDED.recoverable_amount,
            resolution_note = EXCLUDED.resolution_note, resolved_by = EXCLUDED.resolved_by,
            resolved_at = EXCLUDED.resolved_at;
    UPDATE public.bookings SET status = 'completed' WHERE id = b.id;
    SELECT jsonb_agg(jsonb_build_object('id', id, 'kind', kind, 'amount', amount, 'status', status) ORDER BY kind)
        INTO v_ledger FROM public.ledger_entries WHERE booking_id = b.id;
    INSERT INTO public.audit_log(actor_id, action, target_id, before_value, after_value)
        VALUES (auth.uid(), 'resolve_case', b.id::TEXT, jsonb_build_object('status', b.status),
            jsonb_build_object('status', 'completed', 'decision', p_decision, 'deduction_amount', v_deduct,
                'recoverable_amount', v_recoverable, 'note', v_note, 'ledger', v_ledger));
    RETURN jsonb_build_object('id', b.id, 'decision', p_decision, 'status', 'completed',
        'deduction_amount', v_deduct, 'recoverable_amount', v_recoverable, 'ledger', v_ledger);
END;
$function$;

-- ---------------------------------------------------------------- 8. job: expire abandoned attempts
CREATE FUNCTION rental_private.expire_payment_intents()
RETURNS INTEGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_count INTEGER;
BEGIN
    UPDATE public.payment_intents SET status = 'expired' WHERE status = 'pending' AND expires_at <= NOW();
    GET DIAGNOSTICS v_count = ROW_COUNT;
    RETURN v_count;
END;
$$;
REVOKE ALL ON FUNCTION rental_private.expire_payment_intents() FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION rental_private.run_job(p_job TEXT, p_actor UUID DEFAULT NULL)
RETURNS INTEGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_id BIGINT; v_n INTEGER;
BEGIN
    IF p_job IS NULL OR p_job NOT IN ('expire_requests', 'flag_overdue', 'send_reminders', 'escalation_due',
        'expire_payment_intents') THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    DELETE FROM rental_private.job_runs WHERE started_at < NOW() - INTERVAL '30 days';
    INSERT INTO rental_private.job_runs(job, triggered_by) VALUES (p_job, p_actor) RETURNING id INTO v_id;
    BEGIN
        v_n := CASE p_job
            WHEN 'expire_requests' THEN rental_private.expire_requests()
            WHEN 'flag_overdue' THEN rental_private.flag_overdue_bookings()
            WHEN 'send_reminders' THEN rental_private.send_reminders()
            WHEN 'escalation_due' THEN rental_private.flag_escalation_due()
            WHEN 'expire_payment_intents' THEN rental_private.expire_payment_intents()
        END;
        UPDATE rental_private.job_runs SET finished_at = NOW(), changed = v_n WHERE id = v_id;
    EXCEPTION WHEN OTHERS THEN
        UPDATE rental_private.job_runs SET finished_at = NOW(), error = SQLERRM WHERE id = v_id;
        v_n := -1;
    END;
    RETURN v_n;
END;
$$;

CREATE OR REPLACE FUNCTION rental_private.run_all_jobs(p_actor UUID DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    RETURN jsonb_build_object(
        'expire_requests', rental_private.run_job('expire_requests', p_actor),
        'flag_overdue', rental_private.run_job('flag_overdue', p_actor),
        'send_reminders', rental_private.run_job('send_reminders', p_actor),
        'escalation_due', rental_private.run_job('escalation_due', p_actor),
        'expire_payment_intents', rental_private.run_job('expire_payment_intents', p_actor));
END;
$$;

DO $do$
DECLARE v_cron_db TEXT := current_setting('cron.database_name', true);
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_available_extensions WHERE name = 'pg_cron') THEN
        RAISE NOTICE 'pg_cron is not available here: expire_payment_intents runs through admin_run_jobs().';
    ELSIF v_cron_db IS NULL OR v_cron_db <> current_database() THEN
        RAISE NOTICE 'pg_cron serves database %: schedule not created here.', coalesce(v_cron_db, '(none)');
    ELSE
        CREATE EXTENSION IF NOT EXISTS pg_cron WITH SCHEMA pg_catalog;
        PERFORM cron.schedule('rental-expire-payment-intents', '*/5 * * * *',
            $job$SELECT rental_private.run_job('expire_payment_intents')$job$);
    END IF;
END
$do$;

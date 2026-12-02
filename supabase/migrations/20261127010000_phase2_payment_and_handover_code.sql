-- Build 0.5 (Phase 2), part 1. Additive: earlier migrations are not edited.
-- 1. Payment channel on payment proofs (api-contract delta 3).
-- 2. admin_verify_payment (approve or reject a payment).
-- 3. Handover code: derived 6-digit code, hash-only storage, borrower-only read, admin reset.
-- Honest note: the code secret lives in rental_private (no client access). The contract
-- names Supabase Vault; moving the secret there is a hardening step before real users.

ALTER TABLE public.booking_payments
    ADD COLUMN channel TEXT CHECK (channel IN ('esewa', 'khalti', 'bank'));

-- submit_payment_proof now takes the channel (contract order: channel before app version).
DROP FUNCTION public.submit_payment_proof(UUID, BOOLEAN, UUID, TEXT, TEXT, TEXT);
CREATE FUNCTION public.submit_payment_proof(p_booking_id UUID, p_terms_accepted BOOLEAN,
    p_terms_id UUID, p_proof_path TEXT, p_reference TEXT, p_channel TEXT,
    p_app_version TEXT DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings; v_version TEXT; v_payment UUID;
BEGIN
    IF NOT public.is_active_user() THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND OR b.borrower_id <> auth.uid() THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    IF b.status <> 'awaiting_payment' OR b.snapshot_recorded_at IS NULL THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    PERFORM 1 FROM public.profiles WHERE id IN (b.lender_id, b.borrower_id) ORDER BY id FOR UPDATE;
    IF EXISTS (SELECT 1 FROM public.profiles WHERE id IN (b.lender_id, b.borrower_id)
        AND (status <> 'active' OR kyc_status <> 'verified')) THEN RAISE EXCEPTION 'KYC_NOT_VERIFIED'; END IF;
    IF p_terms_accepted IS DISTINCT FROM TRUE THEN RAISE EXCEPTION 'TERMS_NOT_ACCEPTED'; END IF;
    IF coalesce(length(btrim(p_reference)), 0) = 0 OR coalesce(length(btrim(p_app_version)), 0) = 0
        OR p_channel IS NULL OR p_channel NOT IN ('esewa', 'khalti', 'bank')
        THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    SELECT t.version INTO v_version FROM public.booking_terms bt JOIN public.terms_documents t ON t.id = bt.terms_document_id
        WHERE bt.booking_id = b.id AND bt.audience = 'borrower' AND t.id = p_terms_id;
    IF NOT FOUND THEN RAISE EXCEPTION 'TERMS_VERSION_MISMATCH'; END IF;
    IF p_proof_path IS NULL OR split_part(p_proof_path, '/', 1) <> auth.uid()::TEXT
        OR split_part(p_proof_path, '/', 2) <> b.id::TEXT
        OR NOT EXISTS (SELECT 1 FROM storage.objects WHERE bucket_id = 'payment-proof' AND name = p_proof_path)
        THEN RAISE EXCEPTION 'PROOF_MISSING'; END IF;
    INSERT INTO public.terms_acceptances(booking_id, user_id, role, terms_document_id, accepted_version, app_version)
        VALUES (b.id, auth.uid(), 'borrower', p_terms_id, v_version, p_app_version) ON CONFLICT DO NOTHING;
    INSERT INTO public.booking_payments(booking_id, submitted_by, proof_path, reference, channel)
        VALUES (b.id, auth.uid(), p_proof_path, btrim(p_reference), p_channel) RETURNING id INTO v_payment;
    UPDATE public.bookings SET status = 'payment_submitted' WHERE id = b.id;
    RETURN jsonb_build_object('id', b.id, 'status', 'payment_submitted', 'payment_id', v_payment);
END;
$$;
REVOKE ALL ON FUNCTION public.submit_payment_proof(UUID, BOOLEAN, UUID, TEXT, TEXT, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_payment_proof(UUID, BOOLEAN, UUID, TEXT, TEXT, TEXT, TEXT) TO authenticated;

-- ---------------------------------------------------------------- handover code
CREATE TABLE rental_private.handover_code_secret (
    id BOOLEAN PRIMARY KEY DEFAULT TRUE CHECK (id),
    secret BYTEA NOT NULL
);
INSERT INTO rental_private.handover_code_secret(secret) VALUES (extensions.gen_random_bytes(32));
REVOKE ALL ON rental_private.handover_code_secret FROM PUBLIC, anon, authenticated;

CREATE TABLE public.booking_handover_codes (
    booking_id UUID PRIMARY KEY REFERENCES public.bookings(id),
    nonce TEXT NOT NULL,
    code_hash TEXT NOT NULL,
    attempts INTEGER NOT NULL DEFAULT 0 CHECK (attempts >= 0),
    locked_at TIMESTAMPTZ,
    used_at TIMESTAMPTZ,
    reset_count INTEGER NOT NULL DEFAULT 0 CHECK (reset_count >= 0),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
-- No policy and no grant: no client, not even an admin, can read this table.
ALTER TABLE public.booking_handover_codes ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.booking_handover_codes FROM PUBLIC, anon, authenticated;

CREATE FUNCTION rental_private.derive_handover_code(p_booking UUID, p_nonce TEXT)
RETURNS TEXT LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_mac BYTEA; v_num BIGINT;
BEGIN
    SELECT extensions.hmac(convert_to(p_booking::TEXT || ':' || p_nonce, 'UTF8'), s.secret, 'sha256')
        INTO v_mac FROM rental_private.handover_code_secret s;
    v_num := (get_byte(v_mac, 0)::BIGINT << 24) + (get_byte(v_mac, 1)::BIGINT << 16)
        + (get_byte(v_mac, 2)::BIGINT << 8) + get_byte(v_mac, 3)::BIGINT;
    RETURN lpad((v_num % 1000000)::TEXT, 6, '0');
END;
$$;

-- Verifier stored in the table (used by record_handover in Phase 3).
CREATE FUNCTION rental_private.handover_code_hash(p_booking UUID, p_nonce TEXT, p_code TEXT)
RETURNS TEXT LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
    SELECT encode(extensions.hmac(convert_to('verify:' || p_booking::TEXT || ':' || p_nonce || ':' || p_code, 'UTF8'),
        s.secret, 'sha256'), 'hex') FROM rental_private.handover_code_secret s;
$$;

CREATE FUNCTION rental_private.prepare_handover_code(p_booking UUID)
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_nonce TEXT := encode(extensions.gen_random_bytes(16), 'hex');
BEGIN
    INSERT INTO public.booking_handover_codes(booking_id, nonce, code_hash)
    VALUES (p_booking, v_nonce, rental_private.handover_code_hash(p_booking, v_nonce,
        rental_private.derive_handover_code(p_booking, v_nonce)))
    ON CONFLICT (booking_id) DO NOTHING;
END;
$$;
REVOKE ALL ON FUNCTION rental_private.derive_handover_code(UUID, TEXT),
    rental_private.handover_code_hash(UUID, TEXT, TEXT), rental_private.prepare_handover_code(UUID)
FROM PUBLIC, anon, authenticated;

CREATE FUNCTION public.get_handover_code(p_booking_id UUID)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings; c public.booking_handover_codes;
BEGIN
    IF NOT public.is_active_user() THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id;
    IF NOT FOUND OR b.borrower_id <> auth.uid() THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    IF b.status <> 'payment_verified' THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    SELECT * INTO c FROM public.booking_handover_codes WHERE booking_id = b.id;
    IF NOT FOUND THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    IF c.used_at IS NOT NULL THEN RAISE EXCEPTION 'CODE_USED'; END IF;
    IF c.locked_at IS NOT NULL THEN RAISE EXCEPTION 'CODE_LOCKED'; END IF;
    RETURN jsonb_build_object('code', rental_private.derive_handover_code(b.id, c.nonce));
END;
$$;

CREATE FUNCTION public.admin_reset_handover_code(p_booking_id UUID, p_reason TEXT)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings; v_nonce TEXT := encode(extensions.gen_random_bytes(16), 'hex'); v_count INTEGER;
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    IF coalesce(length(btrim(p_reason)), 0) = 0 THEN RAISE EXCEPTION 'REASON_REQUIRED'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND OR b.status <> 'payment_verified' THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    UPDATE public.booking_handover_codes SET nonce = v_nonce,
        code_hash = rental_private.handover_code_hash(b.id, v_nonce, rental_private.derive_handover_code(b.id, v_nonce)),
        attempts = 0, locked_at = NULL, reset_count = reset_count + 1
        WHERE booking_id = b.id AND used_at IS NULL RETURNING reset_count INTO v_count;
    IF NOT FOUND THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    INSERT INTO public.audit_log(actor_id, action, target_id, before_value, after_value)
        VALUES (auth.uid(), 'reset_handover_code', b.id::TEXT, NULL, jsonb_build_object('reason', p_reason, 'reset_count', v_count));
    RETURN jsonb_build_object('booking_id', b.id, 'reset_count', v_count);
END;
$$;

CREATE FUNCTION public.admin_verify_payment(p_booking_id UUID, p_approve BOOLEAN,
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
        IF p_amount_received IS NULL OR p_amount_received <> (b.rental_fee + b.deposit_amount)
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

REVOKE ALL ON FUNCTION public.get_handover_code(UUID), public.admin_reset_handover_code(UUID, TEXT),
    public.admin_verify_payment(UUID, BOOLEAN, INTEGER, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_handover_code(UUID), public.admin_reset_handover_code(UUID, TEXT),
    public.admin_verify_payment(UUID, BOOLEAN, INTEGER, TEXT) TO authenticated;

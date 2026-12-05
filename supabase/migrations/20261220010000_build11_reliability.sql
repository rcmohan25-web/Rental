-- Build 1.1 (Phase 6): reliability and contract gaps.
--   1. Signed-out surface: no public function outside the allow-list is executable by anon (Supabase adds
--      public.rls_auto_enable(), an event trigger function, which anon could execute; Release checks went red).
--   2. Phone number required: normalised Nepali mobile format, one account per number, stored from sign-up
--      metadata, set_my_phone RPC, PHONE_REQUIRED gate on request, accept and publishing (setting phone_required).
--   3. Retry key on submit_payment_proof: a retry returns the first result instead of INVALID_STATE.
--   4. General-terms acceptance: every borrower or renter tick also records the general terms version of the
--      booking snapshot in general_terms_acceptances.
-- Owner: Srijan (built by Mohan, Build 1.1).

-- ---------------------------------------------------------------- 1. signed-out surface
DO $$
DECLARE r RECORD; v_path TEXT := current_setting('search_path');
BEGIN
    -- Empty search_path so regprocedure prints schema-qualified names, as in admin_release_status.
    PERFORM set_config('search_path', '', TRUE);
    FOR r IN
        SELECT p.oid::regprocedure AS fn, p.prorettype::regtype::TEXT AS returns
        FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public'
          AND NOT EXISTS (SELECT 1 FROM pg_catalog.pg_depend d WHERE d.classid = 'pg_catalog.pg_proc'::regclass
                          AND d.objid = p.oid AND d.deptype = 'e')
          AND p.oid::regprocedure::TEXT <> ALL (rental_private.anon_allowed_functions())
          AND (has_function_privilege('anon', p.oid, 'EXECUTE') OR p.prorettype::regtype::TEXT IN ('trigger', 'event_trigger'))
    LOOP
        EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM PUBLIC, anon', r.fn);
        -- Trigger and event trigger functions are never called through the API.
        IF r.returns IN ('trigger', 'event_trigger') THEN
            EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM authenticated', r.fn);
        END IF;
    END LOOP;
    PERFORM set_config('search_path', v_path, TRUE);
END;
$$;

-- ---------------------------------------------------------------- 2. phone number
-- Accepts 98XXXXXXXX, +977 98XXXXXXXX, 977-98..., spaces and dashes; stores the ten-digit form.
-- Nepali mobile numbers start with 96, 97 or 98. Returns NULL for anything else.
CREATE FUNCTION rental_private.normalize_phone(p_phone TEXT)
RETURNS TEXT LANGUAGE plpgsql IMMUTABLE SET search_path = '' AS $$
DECLARE v TEXT := regexp_replace(coalesce(p_phone, ''), '[\s\-()]', '', 'g');
BEGIN
    IF v LIKE '+977%' THEN v := substr(v, 5);
    ELSIF v LIKE '00977%' THEN v := substr(v, 6);
    ELSIF v LIKE '977%' AND length(v) = 13 THEN v := substr(v, 4);
    END IF;
    IF v ~ '^9[678][0-9]{8}$' THEN RETURN v; END IF;
    RETURN NULL;
END;
$$;
REVOKE ALL ON FUNCTION rental_private.normalize_phone(TEXT) FROM PUBLIC, anon, authenticated;

CREATE FUNCTION rental_private.profile_private_phone()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF NEW.phone IS NOT NULL AND btrim(NEW.phone) = '' THEN NEW.phone := NULL; END IF;
    IF NEW.phone IS NOT NULL THEN
        IF rental_private.normalize_phone(NEW.phone) IS NULL THEN
            -- A write to someone else's row is left to row level security (42501).
            IF auth.uid() IS NOT NULL AND NEW.user_id IS DISTINCT FROM auth.uid() THEN RETURN NEW; END IF;
            RAISE EXCEPTION 'INVALID_PHONE';
        END IF;
        NEW.phone := rental_private.normalize_phone(NEW.phone);
    END IF;
    RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION rental_private.profile_private_phone() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER profile_private_phone BEFORE INSERT OR UPDATE OF phone ON public.profile_private
    FOR EACH ROW EXECUTE FUNCTION rental_private.profile_private_phone();

-- Existing values in the old free format are normalised where possible (invalid ones stay; the trigger
-- only fires when the phone is written again).
UPDATE public.profile_private SET phone = rental_private.normalize_phone(phone)
    WHERE phone IS NOT NULL AND rental_private.normalize_phone(phone) IS NOT NULL
      AND phone <> rental_private.normalize_phone(phone);
CREATE UNIQUE INDEX profile_private_phone_unique ON public.profile_private(phone) WHERE phone IS NOT NULL;

-- The signed-in user sets or changes their own number. Errors: INVALID_PHONE, PHONE_TAKEN.
CREATE FUNCTION public.set_my_phone(p_phone TEXT)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_uid UUID := auth.uid(); v_phone TEXT;
BEGIN
    IF v_uid IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    IF NOT EXISTS (SELECT 1 FROM public.profiles WHERE id = v_uid AND status <> 'deleted')
        THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    v_phone := rental_private.normalize_phone(p_phone);
    IF v_phone IS NULL THEN RAISE EXCEPTION 'INVALID_PHONE'; END IF;
    IF EXISTS (SELECT 1 FROM public.profile_private WHERE phone = v_phone AND user_id <> v_uid)
        THEN RAISE EXCEPTION 'PHONE_TAKEN'; END IF;
    BEGIN
        INSERT INTO public.profile_private(user_id, phone) VALUES (v_uid, v_phone)
            ON CONFLICT (user_id) DO UPDATE SET phone = EXCLUDED.phone;
    EXCEPTION WHEN unique_violation THEN RAISE EXCEPTION 'PHONE_TAKEN';
    END;
    RETURN jsonb_build_object('phone', v_phone);
END;
$$;
REVOKE ALL ON FUNCTION public.set_my_phone(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_my_phone(TEXT) TO authenticated;

-- Sign-up keeps the number typed in the form (user metadata "phone") when it is valid and free. A bad or taken
-- number never blocks the sign-up itself: the app then asks for it through set_my_phone (PHONE_REQUIRED gate).
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_phone TEXT := rental_private.normalize_phone(NEW.raw_user_meta_data ->> 'phone');
BEGIN
    INSERT INTO public.profiles (id, display_name) VALUES (NEW.id, NEW.raw_user_meta_data ->> 'display_name');
    IF v_phone IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.profile_private WHERE phone = v_phone) THEN
        INSERT INTO public.profile_private(user_id, phone) VALUES (NEW.id, v_phone)
            ON CONFLICT (user_id) DO NOTHING;
    END IF;
    RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.handle_new_user() FROM PUBLIC, anon, authenticated;

-- Setting phone_required (boolean). Missing or false: no gate. The migration turns it on.
CREATE OR REPLACE FUNCTION public.validate_setting()
RETURNS TRIGGER LANGUAGE plpgsql SET search_path = '' AS $$
DECLARE v_number NUMERIC; v_text TEXT;
BEGIN
    IF NEW.key NOT IN ('commission_rate', 'deposit_rate', 'min_deposit_amount', 'late_fee_multiplier',
        'return_grace_hours', 'legal_action_period_days', 'request_expiry_hours',
        'min_declared_value', 'auto_approve_orders', 'id_photo_retention_days',
        'min_app_version', 'service_notice', 'phone_required') THEN RAISE EXCEPTION 'INVALID_KEY'; END IF;
    IF NEW.key IN ('min_app_version', 'service_notice') THEN
        IF jsonb_typeof(NEW.value) <> 'string' THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
        v_text := NEW.value #>> '{}';
        IF NEW.key = 'min_app_version' AND v_text !~ '^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$'
            THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
        IF NEW.key = 'service_notice' AND (length(v_text) > 280 OR v_text <> btrim(v_text))
            THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    ELSIF NEW.key IN ('auto_approve_orders', 'phone_required') THEN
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
REVOKE ALL ON FUNCTION public.validate_setting() FROM PUBLIC, anon, authenticated;

INSERT INTO public.app_settings(key, value, description)
    VALUES ('phone_required', 'true'::JSONB, 'A saved phone number is needed to request, accept or publish')
    ON CONFLICT (key) DO NOTHING;

CREATE FUNCTION rental_private.phone_required()
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
    SELECT coalesce((SELECT value = 'true'::JSONB FROM public.app_settings WHERE key = 'phone_required'), FALSE);
$$;
REVOKE ALL ON FUNCTION rental_private.phone_required() FROM PUBLIC, anon, authenticated;
-- Has the signed-in user saved a phone number? Used by the app gate.
CREATE FUNCTION public.get_my_phone_status()
RETURNS JSONB LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
    SELECT jsonb_build_object(
        'has_phone', EXISTS (SELECT 1 FROM public.profile_private WHERE user_id = auth.uid() AND phone IS NOT NULL),
        'required', rental_private.phone_required());
$$;

REVOKE ALL ON FUNCTION public.get_my_phone_status() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_my_phone_status() TO authenticated;

CREATE FUNCTION rental_private.has_phone(p_user UUID)
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
    SELECT EXISTS (SELECT 1 FROM public.profile_private WHERE user_id = p_user AND phone IS NOT NULL);
$$;
REVOKE ALL ON FUNCTION rental_private.has_phone(UUID) FROM PUBLIC, anon, authenticated;

-- Gate: a new request needs the Borrower's phone, an accept needs the Renter's phone.
CREATE FUNCTION rental_private.booking_phone_gate()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF NOT rental_private.phone_required() THEN RETURN NEW; END IF;
    IF TG_OP = 'INSERT' THEN
        IF NOT rental_private.has_phone(NEW.borrower_id) THEN RAISE EXCEPTION 'PHONE_REQUIRED'; END IF;
    ELSIF OLD.status = 'requested' AND NEW.status IN ('renter_accepted', 'awaiting_payment') THEN
        IF NOT rental_private.has_phone(NEW.lender_id) THEN RAISE EXCEPTION 'PHONE_REQUIRED'; END IF;
    END IF;
    RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION rental_private.booking_phone_gate() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER booking_phone_gate BEFORE INSERT OR UPDATE OF status ON public.bookings
    FOR EACH ROW EXECUTE FUNCTION rental_private.booking_phone_gate();

-- Gate: publishing a listing (becoming active) needs the Renter's phone. Pausing or deleting never does.
CREATE FUNCTION rental_private.item_phone_gate()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF NEW.status = 'active' AND (TG_OP = 'INSERT' OR OLD.status IS DISTINCT FROM 'active')
        AND rental_private.phone_required() AND NOT rental_private.has_phone(NEW.lender_id)
        THEN RAISE EXCEPTION 'PHONE_REQUIRED'; END IF;
    RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION rental_private.item_phone_gate() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER item_phone_gate BEFORE INSERT OR UPDATE OF status ON public.items
    FOR EACH ROW EXECUTE FUNCTION rental_private.item_phone_gate();

-- ---------------------------------------------------------------- 3. retry key on submit_payment_proof
DROP FUNCTION public.submit_payment_proof(UUID, BOOLEAN, UUID, TEXT, TEXT, TEXT, TEXT);
CREATE FUNCTION public.submit_payment_proof(p_booking_id UUID, p_terms_accepted BOOLEAN,
    p_terms_id UUID, p_proof_path TEXT, p_reference TEXT, p_channel TEXT,
    p_app_version TEXT DEFAULT NULL, p_idempotency_key UUID DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings; v_version TEXT; v_payment UUID; v_result JSONB;
BEGIN
    IF NOT public.is_active_user() THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND OR b.borrower_id <> auth.uid() THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    -- A retry with the same key (double tap, lost response) returns the first result. Checked after the
    -- booking lock, so two calls with one key run one after the other.
    IF p_idempotency_key IS NOT NULL THEN
        SELECT result INTO v_result FROM public.idempotency_keys
            WHERE user_id = auth.uid() AND operation = 'submit_payment_proof' AND key = p_idempotency_key;
        IF FOUND THEN
            IF v_result ->> 'id' IS DISTINCT FROM p_booking_id::TEXT THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
            RETURN v_result;
        END IF;
    END IF;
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
    v_result := jsonb_build_object('id', b.id, 'status', 'payment_submitted', 'payment_id', v_payment);
    IF p_idempotency_key IS NOT NULL THEN
        INSERT INTO public.idempotency_keys(user_id, operation, key, result)
            VALUES (auth.uid(), 'submit_payment_proof', p_idempotency_key, v_result);
    END IF;
    RETURN v_result;
END;
$$;
REVOKE ALL ON FUNCTION public.submit_payment_proof(UUID, BOOLEAN, UUID, TEXT, TEXT, TEXT, TEXT, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_payment_proof(UUID, BOOLEAN, UUID, TEXT, TEXT, TEXT, TEXT, UUID) TO authenticated;

-- ---------------------------------------------------------------- 4. general-terms acceptance
-- Kept apart from terms_acceptances so its role foreign key (role = audience) stays exact.
CREATE TABLE public.general_terms_acceptances (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    booking_id UUID NOT NULL,
    user_id UUID NOT NULL REFERENCES public.profiles(id),
    role TEXT NOT NULL CHECK (role IN ('borrower', 'renter')),
    audience TEXT NOT NULL DEFAULT 'general' CHECK (audience = 'general'),
    terms_document_id UUID NOT NULL,
    accepted_version TEXT NOT NULL,
    accepted_at TIMESTAMPTZ NOT NULL,
    app_version TEXT NOT NULL CHECK (length(btrim(app_version)) > 0),
    source_acceptance_id UUID NOT NULL UNIQUE REFERENCES public.terms_acceptances(id),
    FOREIGN KEY (booking_id, audience, terms_document_id)
        REFERENCES public.booking_terms(booking_id, audience, terms_document_id),
    UNIQUE (booking_id, role, user_id, terms_document_id)
);
ALTER TABLE public.general_terms_acceptances ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.general_terms_acceptances FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.general_terms_acceptances TO authenticated;
CREATE POLICY general_terms_acceptances_read ON public.general_terms_acceptances FOR SELECT TO authenticated
    USING (user_id = auth.uid() OR public.is_admin());

CREATE FUNCTION rental_private.record_general_terms()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_doc UUID; v_version TEXT;
BEGIN
    SELECT bt.terms_document_id, t.version INTO v_doc, v_version
        FROM public.booking_terms bt JOIN public.terms_documents t ON t.id = bt.terms_document_id
        WHERE bt.booking_id = NEW.booking_id AND bt.audience = 'general';
    IF FOUND THEN
        INSERT INTO public.general_terms_acceptances(booking_id, user_id, role, terms_document_id, accepted_version,
            accepted_at, app_version, source_acceptance_id)
        VALUES (NEW.booking_id, NEW.user_id, NEW.role, v_doc, v_version, NEW.accepted_at, NEW.app_version, NEW.id)
        ON CONFLICT DO NOTHING;
    END IF;
    RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION rental_private.record_general_terms() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER terms_acceptance_general AFTER INSERT ON public.terms_acceptances
    FOR EACH ROW EXECUTE FUNCTION rental_private.record_general_terms();

-- ---------------------------------------------------------------- 5. handover item photos for both parties
-- The item photos recorded at pickup and at return (never the Borrower's face or ID photo) become readable by the
-- Borrower and the Renter of that booking, through short-lived signed URLs, so both see the same evidence.
CREATE FUNCTION public.can_read_handover_item_photo(p_name TEXT)
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
    SELECT EXISTS (
        SELECT 1 FROM public.handover_records h JOIN public.bookings b ON b.id = h.booking_id
        WHERE p_name = ANY (h.item_photo_paths) AND auth.uid() IN (b.borrower_id, b.lender_id));
$$;
REVOKE ALL ON FUNCTION public.can_read_handover_item_photo(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.can_read_handover_item_photo(TEXT) TO authenticated;
CREATE POLICY handover_party_read_item_photos ON storage.objects FOR SELECT TO authenticated
    USING (bucket_id = 'handover' AND public.can_read_handover_item_photo(name));

-- Pickup and return item photo paths for the two parties (and admins), from handed_over onward.
CREATE FUNCTION public.get_handover_photos(p_booking_id UUID)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id;
    IF NOT FOUND OR NOT (auth.uid() IN (b.borrower_id, b.lender_id) OR public.is_admin())
        THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    RETURN coalesce((SELECT jsonb_agg(jsonb_build_object('stage', h.stage, 'recorded_at', h.recorded_at,
            'paths', to_jsonb(h.item_photo_paths)) ORDER BY h.recorded_at)
        FROM public.handover_records h WHERE h.booking_id = b.id), '[]'::JSONB);
END;
$$;
REVOKE ALL ON FUNCTION public.get_handover_photos(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_handover_photos(UUID) TO authenticated;

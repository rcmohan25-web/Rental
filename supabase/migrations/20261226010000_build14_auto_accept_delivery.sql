-- Build 1.4: Renter auto-accept (instant booking) and delivery by the Renter.
--   1. Delivery fee: items.delivery_fee (set by the Renter), snapshotted on the booking. The Borrower pays it on top
--      of fee and deposit; the Renter keeps all of it (no commission). So:
--          borrower_pays  = rental_fee + deposit_amount + delivery_fee
--          lender_earning = rental_fee - commission_amount + delivery_fee
--      calculate_money gets a 7-argument form; the 5- and 6-argument forms are unchanged (old fixtures).
--   2. Delivery address: the Borrower's default address with a map pin (profile_private), copied to the booking
--      (booking_delivery) and editable until the payment. The Renter sees it only from payment_verified.
--      Pick-up by the Borrower is retired from the apps (item_pickup_details stays for old bookings).
--   3. Auto-accept: items.auto_accept (only through set_auto_accept), a standing renter-terms tick per version
--      (renter_standing_terms). A request for such a listing goes straight to awaiting_payment when both IDs are
--      verified, the Renter's standing tick covers the snapshot version and eSewa is on. Those bookings are paid
--      online only (ONLINE_PAYMENT_ONLY) within payment_hold_minutes (30); then the job release_payment_holds
--      cancels them and the dates are free again.
-- Owner: Srijan (built by Mohan, Build 1.4).

-- ---------------------------------------------------------------- 1. settings
CREATE OR REPLACE FUNCTION public.validate_setting()
RETURNS TRIGGER LANGUAGE plpgsql SET search_path = '' AS $$
DECLARE v_number NUMERIC; v_text TEXT;
BEGIN
    IF NEW.key NOT IN ('commission_rate', 'deposit_rate', 'min_deposit_amount', 'late_fee_multiplier',
        'return_grace_hours', 'legal_action_period_days', 'request_expiry_hours',
        'min_declared_value', 'auto_approve_orders', 'id_photo_retention_days',
        'min_app_version', 'service_notice', 'phone_required', 'gateway_payments', 'payment_hold_minutes',
        'delivery_address_required') THEN RAISE EXCEPTION 'INVALID_KEY'; END IF;
    IF NEW.key IN ('min_app_version', 'service_notice') THEN
        IF jsonb_typeof(NEW.value) <> 'string' THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
        v_text := NEW.value #>> '{}';
        IF NEW.key = 'min_app_version' AND v_text !~ '^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$'
            THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
        IF NEW.key = 'service_notice' AND (length(v_text) > 280 OR v_text <> btrim(v_text))
            THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    ELSIF NEW.key IN ('auto_approve_orders', 'phone_required', 'gateway_payments', 'delivery_address_required') THEN
        IF jsonb_typeof(NEW.value) <> 'boolean' THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    ELSE
        IF jsonb_typeof(NEW.value) <> 'number' THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
        v_number := (NEW.value #>> '{}')::NUMERIC;
        IF v_number < 0 OR (NEW.key IN ('commission_rate', 'deposit_rate') AND v_number > 1)
            OR (NEW.key IN ('request_expiry_hours', 'legal_action_period_days', 'id_photo_retention_days')
                AND v_number <= 0)
            OR (NEW.key = 'payment_hold_minutes' AND (v_number < 5 OR v_number > 1440))
            THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
        IF NEW.key IN ('commission_rate', 'deposit_rate') AND v_number <> round(v_number, 4)
            THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
        IF NEW.key IN ('min_deposit_amount', 'min_declared_value', 'id_photo_retention_days', 'payment_hold_minutes')
            AND v_number <> trunc(v_number) THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    END IF;
    RETURN NEW;
END;
$$;
-- Approved 5 Dec 2026: 30 minutes to pay an instant booking. The Renter delivers, so a delivery address is needed
-- before paying (an admin can switch the check off; missing = off, like phone_required).
INSERT INTO public.app_settings(key, value) VALUES ('payment_hold_minutes', '30'::JSONB),
    ('delivery_address_required', 'true'::JSONB) ON CONFLICT (key) DO NOTHING;

CREATE FUNCTION rental_private.delivery_address_required()
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
    SELECT coalesce((SELECT (value #>> '{}')::BOOLEAN FROM public.app_settings
        WHERE key = 'delivery_address_required' AND jsonb_typeof(value) = 'boolean'), FALSE);
$$;
REVOKE ALL ON FUNCTION rental_private.delivery_address_required() FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.get_public_settings()
RETURNS JSONB LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
    SELECT coalesce(jsonb_object_agg(key, value), '{}'::JSONB) FROM public.app_settings
    WHERE key IN ('commission_rate', 'deposit_rate', 'min_deposit_amount', 'late_fee_multiplier',
        'return_grace_hours', 'request_expiry_hours', 'min_declared_value', 'gateway_payments', 'payment_hold_minutes',
        'delivery_address_required');
$$;

-- ---------------------------------------------------------------- 2. delivery fee and money
ALTER TABLE public.items
    ADD COLUMN delivery_fee NUMERIC(12,2) NOT NULL DEFAULT 0
        CHECK (delivery_fee >= 0 AND delivery_fee <= 100000 AND delivery_fee = trunc(delivery_fee)),
    ADD COLUMN auto_accept BOOLEAN NOT NULL DEFAULT FALSE;
-- The Renter edits the fee with the listing; auto_accept only through set_auto_accept (no column grant).
GRANT INSERT (delivery_fee), UPDATE (delivery_fee) ON public.items TO authenticated;

ALTER TABLE public.bookings
    ADD COLUMN delivery_fee NUMERIC(16,2) NOT NULL DEFAULT 0
        CHECK (delivery_fee >= 0 AND delivery_fee = trunc(delivery_fee)),
    ADD COLUMN instant BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN payment_hold_until TIMESTAMPTZ;
ALTER TABLE public.bookings DROP CONSTRAINT booking_snapshot_values;
ALTER TABLE public.bookings ADD CONSTRAINT booking_snapshot_values CHECK (snapshot_recorded_at IS NULL OR (
    agreed_daily_rate > 0 AND declared_value_snapshot >= 0 AND rental_fee = rental_days::NUMERIC * agreed_daily_rate
    AND deposit_amount >= 0 AND deposit_amount = trunc(deposit_amount) AND commission_amount >= 0
    AND commission_amount <= rental_fee AND lender_earning = rental_fee - commission_amount + delivery_fee));

-- 7 arguments: the delivery fee goes to the Renter in full and is paid by the Borrower.
CREATE FUNCTION rental_private.calculate_money(p_days INTEGER, p_daily NUMERIC, p_declared NUMERIC,
    p_commission NUMERIC, p_deposit NUMERIC, p_min_deposit NUMERIC, p_delivery_fee NUMERIC)
RETURNS JSONB LANGUAGE plpgsql IMMUTABLE SET search_path = '' AS $$
DECLARE base JSONB;
BEGIN
    IF p_delivery_fee IS NULL OR p_delivery_fee::TEXT IN ('NaN', 'Infinity', '-Infinity')
        OR p_delivery_fee < 0 OR p_delivery_fee > 100000 OR p_delivery_fee <> trunc(p_delivery_fee)
        THEN RAISE EXCEPTION 'INVALID_MONEY'; END IF;
    base := rental_private.calculate_money(p_days, p_daily, p_declared, p_commission, p_deposit, p_min_deposit);
    RETURN base || jsonb_build_object('delivery_fee', p_delivery_fee,
        'lender_earning', (base ->> 'lender_earning')::NUMERIC + p_delivery_fee,
        'borrower_total', (base ->> 'borrower_total')::NUMERIC + p_delivery_fee);
END;
$$;
REVOKE ALL ON FUNCTION rental_private.calculate_money(INTEGER, NUMERIC, NUMERIC, NUMERIC, NUMERIC, NUMERIC, NUMERIC)
    FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION rental_private.valid_snapshot(b public.bookings)
RETURNS BOOLEAN LANGUAGE plpgsql IMMUTABLE SET search_path = '' AS $$
DECLARE amounts JSONB;
BEGIN
    IF b.snapshot_recorded_at IS NULL OR NOT isfinite(b.start_date) OR NOT isfinite(b.end_date)
        OR num_nonnulls(b.agreed_daily_rate, b.declared_value_snapshot, b.rental_fee,
            b.deposit_amount, b.commission_amount, b.lender_earning, b.delivery_fee) <> 7 THEN RETURN FALSE; END IF;
    amounts := rental_private.calculate_money(b.end_date - b.start_date + 1, b.agreed_daily_rate,
        b.declared_value_snapshot, b.commission_rate, b.deposit_rate, b.min_deposit_amount, b.delivery_fee);
    RETURN coalesce(b.rental_fee = (amounts ->> 'rental_fee')::NUMERIC
        AND b.deposit_amount = (amounts ->> 'deposit_amount')::NUMERIC
        AND b.commission_amount = (amounts ->> 'commission_amount')::NUMERIC
        AND b.lender_earning = (amounts ->> 'lender_earning')::NUMERIC, FALSE);
EXCEPTION WHEN SQLSTATE 'P0001' OR numeric_value_out_of_range OR datetime_field_overflow THEN
    RETURN FALSE;
END;
$$;

CREATE OR REPLACE FUNCTION public.guard_booking_snapshot()
RETURNS TRIGGER LANGUAGE plpgsql SET search_path = '' AS $$
BEGIN
    IF OLD.snapshot_recorded_at IS NOT NULL AND
        ROW(NEW.item_id, NEW.lender_id, NEW.borrower_id, NEW.start_date, NEW.end_date,
            NEW.agreed_daily_rate, NEW.declared_value_snapshot, NEW.rental_fee,
            NEW.deposit_amount, NEW.commission_rate, NEW.deposit_rate, NEW.min_deposit_amount,
            NEW.commission_amount, NEW.lender_earning, NEW.snapshot_recorded_at, NEW.terms_version_ids,
            NEW.delivery_fee)
        IS DISTINCT FROM
        ROW(OLD.item_id, OLD.lender_id, OLD.borrower_id, OLD.start_date, OLD.end_date,
            OLD.agreed_daily_rate, OLD.declared_value_snapshot, OLD.rental_fee,
            OLD.deposit_amount, OLD.commission_rate, OLD.deposit_rate, OLD.min_deposit_amount,
            OLD.commission_amount, OLD.lender_earning, OLD.snapshot_recorded_at, OLD.terms_version_ids,
            OLD.delivery_fee)
        THEN RAISE EXCEPTION 'SNAPSHOT_IMMUTABLE'; END IF;
    RETURN NEW;
END;
$$;

-- Every check of "the exact total" (admin_verify_payment, eSewa, settlement) follows this helper.
CREATE OR REPLACE FUNCTION rental_private.borrower_total(b public.bookings)
RETURNS NUMERIC LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
    SELECT b.rental_fee + b.deposit_amount + coalesce(b.delivery_fee, 0);
$$;

-- Explore and Item details show the delivery fee and the instant badge.
CREATE OR REPLACE VIEW public.public_items AS
    SELECT i.id, i.lender_id, i.title, i.description, i.daily_rate, i.declared_value, i.pickup_area, i.status,
        i.category, i.condition, i.rules, i.photo_paths, i.created_at,
        split_part(btrim(coalesce(p.display_name, '')), ' ', 1) AS lender_first_name,
        i.delivery_fee, i.auto_accept
    FROM public.items i JOIN public.profiles p ON p.id = i.lender_id
    WHERE i.status = 'active' AND i.deleted_at IS NULL AND p.status = 'active'
      AND p.kyc_status IN ('pending', 'verified');

-- ---------------------------------------------------------------- 3. delivery address
ALTER TABLE public.profile_private
    ADD COLUMN address_text TEXT CHECK (address_text IS NULL OR length(btrim(address_text)) BETWEEN 5 AND 300),
    ADD COLUMN address_lat NUMERIC(9,6) CHECK (address_lat IS NULL OR address_lat BETWEEN 26.3 AND 30.5),
    ADD COLUMN address_lng NUMERIC(9,6) CHECK (address_lng IS NULL OR address_lng BETWEEN 80.0 AND 88.3),
    ADD COLUMN address_note TEXT CHECK (address_note IS NULL OR length(address_note) <= 200);
ALTER TABLE public.profile_private ADD CONSTRAINT profile_private_address_pin
    CHECK ((address_lat IS NULL) = (address_lng IS NULL));

CREATE TABLE public.booking_delivery (
    booking_id UUID PRIMARY KEY REFERENCES public.bookings(id),
    address_text TEXT NOT NULL CHECK (length(btrim(address_text)) BETWEEN 5 AND 300),
    latitude NUMERIC(9,6) NOT NULL CHECK (latitude BETWEEN 26.3 AND 30.5),
    longitude NUMERIC(9,6) NOT NULL CHECK (longitude BETWEEN 80.0 AND 88.3),
    note TEXT CHECK (note IS NULL OR length(note) <= 200),
    updated_by UUID NOT NULL REFERENCES public.profiles(id),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
ALTER TABLE public.booking_delivery ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.booking_delivery FROM PUBLIC, anon, authenticated;

-- Checks an address and pin; raises INVALID_VALUE (pin outside Nepal, empty or too long text).
CREATE FUNCTION rental_private.check_address(p_address TEXT, p_lat NUMERIC, p_lng NUMERIC, p_note TEXT)
RETURNS VOID LANGUAGE plpgsql IMMUTABLE SET search_path = '' AS $$
BEGIN
    IF p_address IS NULL OR length(btrim(p_address)) NOT BETWEEN 5 AND 300
        OR p_lat IS NULL OR p_lng IS NULL OR p_lat NOT BETWEEN 26.3 AND 30.5 OR p_lng NOT BETWEEN 80.0 AND 88.3
        OR (p_note IS NOT NULL AND length(p_note) > 200) THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
END;
$$;
REVOKE ALL ON FUNCTION rental_private.check_address(TEXT, NUMERIC, NUMERIC, TEXT) FROM PUBLIC, anon, authenticated;

-- The Borrower's own default address (Profile and the request screen).
CREATE FUNCTION public.set_my_address(p_address TEXT, p_lat NUMERIC, p_lng NUMERIC, p_note TEXT DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    IF NOT public.is_active_user() THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    PERFORM rental_private.check_address(p_address, p_lat, p_lng, p_note);
    INSERT INTO public.profile_private(user_id) VALUES (auth.uid()) ON CONFLICT (user_id) DO NOTHING;
    UPDATE public.profile_private SET address_text = btrim(p_address), address_lat = round(p_lat, 6),
        address_lng = round(p_lng, 6), address_note = nullif(btrim(coalesce(p_note, '')), '') WHERE user_id = auth.uid();
    RETURN public.get_my_address();
END;
$$;

CREATE FUNCTION public.get_my_address()
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE p public.profile_private;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    SELECT * INTO p FROM public.profile_private WHERE user_id = auth.uid();
    IF NOT FOUND OR p.address_text IS NULL THEN RETURN NULL; END IF;
    RETURN jsonb_build_object('address', p.address_text, 'latitude', p.address_lat, 'longitude', p.address_lng,
        'note', p.address_note);
END;
$$;

-- The delivery address of one booking. The Borrower may change it until the payment is made.
CREATE FUNCTION public.set_booking_delivery(p_booking_id UUID, p_address TEXT, p_lat NUMERIC, p_lng NUMERIC,
    p_note TEXT DEFAULT NULL, p_save_as_default BOOLEAN DEFAULT FALSE)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    IF NOT public.is_active_user() THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND OR b.borrower_id <> auth.uid() THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    IF b.status NOT IN ('requested', 'renter_accepted', 'awaiting_payment') THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    PERFORM rental_private.check_address(p_address, p_lat, p_lng, p_note);
    INSERT INTO public.booking_delivery(booking_id, address_text, latitude, longitude, note, updated_by)
        VALUES (b.id, btrim(p_address), round(p_lat, 6), round(p_lng, 6), nullif(btrim(coalesce(p_note, '')), ''),
            auth.uid())
        ON CONFLICT (booking_id) DO UPDATE SET address_text = EXCLUDED.address_text, latitude = EXCLUDED.latitude,
            longitude = EXCLUDED.longitude, note = EXCLUDED.note, updated_by = EXCLUDED.updated_by, updated_at = NOW();
    IF p_save_as_default IS TRUE THEN PERFORM public.set_my_address(p_address, p_lat, p_lng, p_note); END IF;
    RETURN public.get_booking_delivery(b.id);
END;
$$;

-- Delivery details of a booking. Borrower and admin: always. Renter: the fee and whether an address exists; the
-- address and pin only from payment_verified (the same gate as the phone number).
CREATE FUNCTION public.get_booking_delivery(p_booking_id UUID)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings; d public.booking_delivery; v_unlocked BOOLEAN; v_show BOOLEAN;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id;
    IF NOT FOUND OR NOT (b.borrower_id = auth.uid() OR b.lender_id = auth.uid() OR public.is_admin()) THEN
        RAISE EXCEPTION 'NOT_ALLOWED';
    END IF;
    v_unlocked := b.status IN ('payment_verified', 'handed_over', 'returned', 'completed', 'disputed');
    v_show := b.borrower_id = auth.uid() OR public.is_admin() OR v_unlocked;
    SELECT * INTO d FROM public.booking_delivery WHERE booking_id = b.id;
    RETURN jsonb_build_object('booking_id', b.id, 'delivery_fee', b.delivery_fee::BIGINT, 'has_address', d.booking_id IS NOT NULL,
        'unlocked', v_unlocked,
        'address', CASE WHEN v_show THEN d.address_text END,
        'latitude', CASE WHEN v_show THEN d.latitude END,
        'longitude', CASE WHEN v_show THEN d.longitude END,
        'note', CASE WHEN v_show THEN d.note END);
END;
$$;
REVOKE ALL ON FUNCTION public.set_my_address(TEXT, NUMERIC, NUMERIC, TEXT), public.get_my_address(),
    public.set_booking_delivery(UUID, TEXT, NUMERIC, NUMERIC, TEXT, BOOLEAN), public.get_booking_delivery(UUID)
    FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_my_address(TEXT, NUMERIC, NUMERIC, TEXT), public.get_my_address(),
    public.set_booking_delivery(UUID, TEXT, NUMERIC, NUMERIC, TEXT, BOOLEAN), public.get_booking_delivery(UUID)
    TO authenticated;

-- The contact gate now also covers the Borrower's delivery address for the Renter (from payment_verified):
-- exact_address is the delivery address for the Renter, with its pin. The Borrower still gets the listing's old
-- pick-up address when one was saved (the apps no longer show it: the Renter delivers).
CREATE OR REPLACE FUNCTION public.get_booking_contact(p_booking_id UUID)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings; v_other UUID; v_unlocked BOOLEAN; v_name TEXT; v_phone TEXT;
    v_area TEXT; v_lender_side BOOLEAN; d public.booking_delivery; v_addr TEXT;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id;
    IF NOT FOUND OR NOT (b.borrower_id = auth.uid() OR b.lender_id = auth.uid() OR public.is_admin()) THEN
        RAISE EXCEPTION 'NOT_ALLOWED';
    END IF;
    v_lender_side := b.lender_id = auth.uid();
    v_other := CASE WHEN v_lender_side THEN b.borrower_id ELSE b.lender_id END;
    v_unlocked := b.status IN ('payment_verified', 'handed_over', 'returned', 'completed', 'disputed');
    SELECT split_part(btrim(coalesce(display_name, '')), ' ', 1) INTO v_name FROM public.profiles WHERE id = v_other;
    IF v_lender_side THEN
        SELECT coalesce(area, '') INTO v_area FROM public.profile_private WHERE user_id = v_other;
    ELSE
        SELECT pickup_area INTO v_area FROM public.items WHERE id = b.item_id;
    END IF;
    IF v_unlocked THEN
        SELECT phone INTO v_phone FROM public.profile_private WHERE user_id = v_other;
        IF v_lender_side THEN
            SELECT * INTO d FROM public.booking_delivery WHERE booking_id = b.id;
            v_addr := d.address_text;
        ELSE
            SELECT exact_address INTO v_addr FROM public.item_pickup_details WHERE item_id = b.item_id;
        END IF;
    END IF;
    RETURN jsonb_build_object('first_name', v_name, 'area', coalesce(v_area, ''), 'unlocked', v_unlocked,
        'phone', v_phone, 'exact_address', v_addr, 'latitude', d.latitude, 'longitude', d.longitude,
        'delivery_note', d.note);
END;
$$;

-- ---------------------------------------------------------------- 4. auto-accept
CREATE TABLE public.renter_standing_terms (
    user_id UUID NOT NULL REFERENCES public.profiles(id),
    terms_document_id UUID NOT NULL REFERENCES public.terms_documents(id),
    accepted_version TEXT NOT NULL,
    accepted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    app_version TEXT NOT NULL CHECK (length(btrim(app_version)) > 0),
    PRIMARY KEY (user_id, terms_document_id)
);
ALTER TABLE public.renter_standing_terms ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.renter_standing_terms FROM PUBLIC, anon, authenticated;

-- One tick for the current renter terms version, valid for every auto-accepted request snapshotting that version.
CREATE FUNCTION public.accept_standing_renter_terms(p_terms_id UUID, p_app_version TEXT)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE t public.terms_documents;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    IF NOT public.is_active_user() THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    IF coalesce(length(btrim(p_app_version)), 0) = 0 THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    SELECT * INTO t FROM public.terms_documents WHERE id = p_terms_id AND audience = 'renter' AND is_active
        AND status = 'published';
    IF NOT FOUND THEN RAISE EXCEPTION 'TERMS_VERSION_MISMATCH'; END IF;
    INSERT INTO public.renter_standing_terms(user_id, terms_document_id, accepted_version, app_version)
        VALUES (auth.uid(), t.id, t.version, left(btrim(p_app_version), 40)) ON CONFLICT DO NOTHING;
    RETURN public.get_auto_accept_status();
END;
$$;

CREATE FUNCTION public.get_auto_accept_status()
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE t public.terms_documents; v_on BOOLEAN;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    SELECT * INTO t FROM public.terms_documents WHERE audience = 'renter' AND is_active AND status = 'published' LIMIT 1;
    SELECT (value #>> '{}')::BOOLEAN INTO v_on FROM public.app_settings
        WHERE key = 'gateway_payments' AND jsonb_typeof(value) = 'boolean';
    RETURN jsonb_build_object(
        'terms_id', t.id, 'terms_version', t.version, 'terms_content', t.content,
        'terms_accepted', EXISTS (SELECT 1 FROM public.renter_standing_terms
            WHERE user_id = auth.uid() AND terms_document_id = t.id),
        'kyc_verified', EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND kyc_status = 'verified'),
        'gateway_on', coalesce(v_on, FALSE),
        'hold_minutes', rental_private.setting_number('payment_hold_minutes'),
        'items', coalesce((SELECT jsonb_agg(jsonb_build_object('id', id, 'title', title, 'auto_accept', auto_accept,
            'status', status) ORDER BY created_at DESC) FROM public.items
            WHERE lender_id = auth.uid() AND deleted_at IS NULL), '[]'::JSONB));
END;
$$;

-- p_item_id NULL = every own listing ("apply to all"). Turning it on needs a verified ID, the standing tick of
-- the current renter terms and eSewa switched on; turning it off always works.
CREATE FUNCTION public.set_auto_accept(p_item_id UUID, p_enabled BOOLEAN)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_n INTEGER; v_on BOOLEAN;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    IF NOT public.is_active_user() THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    IF p_enabled IS NULL THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    IF p_item_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.items WHERE id = p_item_id
        AND lender_id = auth.uid() AND deleted_at IS NULL) THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    IF p_enabled THEN
        IF NOT EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND kyc_status = 'verified')
            THEN RAISE EXCEPTION 'KYC_NOT_VERIFIED'; END IF;
        IF NOT EXISTS (SELECT 1 FROM public.renter_standing_terms s JOIN public.terms_documents t
            ON t.id = s.terms_document_id WHERE s.user_id = auth.uid() AND t.audience = 'renter' AND t.is_active)
            THEN RAISE EXCEPTION 'TERMS_NOT_ACCEPTED'; END IF;
        SELECT (value #>> '{}')::BOOLEAN INTO v_on FROM public.app_settings
            WHERE key = 'gateway_payments' AND jsonb_typeof(value) = 'boolean';
        IF v_on IS DISTINCT FROM TRUE THEN RAISE EXCEPTION 'GATEWAY_DISABLED'; END IF;
    END IF;
    UPDATE public.items SET auto_accept = p_enabled
        WHERE lender_id = auth.uid() AND deleted_at IS NULL AND (p_item_id IS NULL OR id = p_item_id)
          AND auto_accept IS DISTINCT FROM p_enabled;
    GET DIAGNOSTICS v_n = ROW_COUNT;
    RETURN jsonb_build_object('updated', v_n, 'enabled', p_enabled);
END;
$$;
REVOKE ALL ON FUNCTION public.accept_standing_renter_terms(UUID, TEXT), public.get_auto_accept_status(),
    public.set_auto_accept(UUID, BOOLEAN) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.accept_standing_renter_terms(UUID, TEXT), public.get_auto_accept_status(),
    public.set_auto_accept(UUID, BOOLEAN) TO authenticated;

-- ---------------------------------------------------------------- 5. the request with delivery and the instant path
CREATE OR REPLACE FUNCTION rental_private.create_booking_request(p_item_id UUID, p_start_date DATE, p_end_date DATE)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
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
    PERFORM 1 FROM public.profiles WHERE id IN (i.lender_id,auth.uid()) ORDER BY id FOR UPDATE;
    IF EXISTS(SELECT 1 FROM public.profiles WHERE id IN(i.lender_id,auth.uid())
        AND (status<>'active' OR kyc_status NOT IN('pending','verified'))) THEN RAISE EXCEPTION 'KYC_REQUIRED'; END IF;
    IF EXISTS(SELECT 1 FROM public.bookings WHERE item_id=i.id AND status IN
        ('renter_accepted','awaiting_payment','payment_submitted','payment_verified','handed_over','returned','disputed')
        AND daterange(start_date,end_date,'[]') && daterange(p_start_date,p_end_date,'[]')) THEN RAISE EXCEPTION 'DATES_TAKEN'; END IF;
    IF EXISTS(SELECT 1 FROM public.bookings WHERE item_id=i.id AND borrower_id=auth.uid()
        AND status='requested' AND (expires_at IS NULL OR expires_at>NOW())
        AND start_date=p_start_date AND end_date=p_end_date) THEN RAISE EXCEPTION 'DUPLICATE_REQUEST'; END IF;
    PERFORM pg_catalog.pg_advisory_xact_lock(624001);
    PERFORM pg_catalog.pg_advisory_xact_lock(624002);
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
$$;

-- ---------------------------------------------------------------- 6. payment rules for delivery and instant bookings
-- Proof upload (QR): an address is needed; instant bookings are paid online only.
CREATE OR REPLACE FUNCTION public.submit_payment_proof(p_booking_id UUID, p_terms_accepted BOOLEAN, p_terms_id UUID,
    p_proof_path TEXT, p_reference TEXT, p_channel TEXT, p_app_version TEXT DEFAULT NULL,
    p_idempotency_key UUID DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings; v_version TEXT; v_payment UUID; v_result JSONB;
BEGIN
    IF NOT public.is_active_user() THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND OR b.borrower_id <> auth.uid() THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    IF p_idempotency_key IS NOT NULL THEN
        SELECT result INTO v_result FROM public.idempotency_keys
            WHERE user_id = auth.uid() AND operation = 'submit_payment_proof' AND key = p_idempotency_key;
        IF FOUND THEN
            IF v_result ->> 'id' IS DISTINCT FROM p_booking_id::TEXT THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
            RETURN v_result;
        END IF;
    END IF;
    IF b.status <> 'awaiting_payment' OR b.snapshot_recorded_at IS NULL THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    IF b.instant THEN RAISE EXCEPTION 'ONLINE_PAYMENT_ONLY'; END IF;
    IF rental_private.delivery_address_required()
        AND NOT EXISTS (SELECT 1 FROM public.booking_delivery WHERE booking_id = b.id) THEN
        RAISE EXCEPTION 'ADDRESS_REQUIRED';
    END IF;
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

-- eSewa: an address is needed before paying too. Otherwise unchanged from Build 1.3.
CREATE OR REPLACE FUNCTION public.start_gateway_payment(p_booking_id UUID, p_terms_accepted BOOLEAN, p_terms_id UUID,
    p_app_version TEXT, p_idempotency_key UUID DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings; v_version TEXT; v_result JSONB; v_on BOOLEAN; i public.payment_intents;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    IF NOT public.is_active_user() THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND OR b.borrower_id <> auth.uid() THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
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
    -- An instant booking whose hold has run out cannot be paid any more (the job cancels it shortly).
    IF b.instant AND b.payment_hold_until IS NOT NULL AND b.payment_hold_until <= NOW() THEN
        RAISE EXCEPTION 'INVALID_STATE';
    END IF;
    IF rental_private.delivery_address_required()
        AND NOT EXISTS (SELECT 1 FROM public.booking_delivery WHERE booking_id = b.id) THEN
        RAISE EXCEPTION 'ADDRESS_REQUIRED';
    END IF;
    PERFORM 1 FROM public.profiles WHERE id IN (b.lender_id, b.borrower_id) ORDER BY id FOR UPDATE;
    IF EXISTS (SELECT 1 FROM public.profiles WHERE id IN (b.lender_id, b.borrower_id)
        AND (status <> 'active' OR kyc_status <> 'verified')) THEN RAISE EXCEPTION 'KYC_NOT_VERIFIED'; END IF;
    IF p_terms_accepted IS DISTINCT FROM TRUE THEN RAISE EXCEPTION 'TERMS_NOT_ACCEPTED'; END IF;
    IF coalesce(length(btrim(p_app_version)), 0) = 0 THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    SELECT t.version INTO v_version FROM public.booking_terms bt JOIN public.terms_documents t ON t.id = bt.terms_document_id
        WHERE bt.booking_id = b.id AND bt.audience = 'borrower' AND t.id = p_terms_id;
    IF NOT FOUND THEN RAISE EXCEPTION 'TERMS_VERSION_MISMATCH'; END IF;
    PERFORM rental_private.require_booking_integrity(b.id, 'renter');
    INSERT INTO public.terms_acceptances(booking_id, user_id, role, terms_document_id, accepted_version, app_version)
        VALUES (b.id, auth.uid(), 'borrower', p_terms_id, v_version, p_app_version) ON CONFLICT DO NOTHING;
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

-- ---------------------------------------------------------------- 7. job: release unpaid instant bookings
-- An instant booking not paid within the hold is cancelled, unless an eSewa attempt is still open.
CREATE FUNCTION rental_private.release_payment_holds()
RETURNS INTEGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_count INTEGER;
BEGIN
    UPDATE public.bookings b SET status = 'cancelled', decline_reason = 'payment_hold_expired'
        WHERE b.status = 'awaiting_payment' AND b.instant AND b.payment_hold_until <= NOW()
          AND NOT EXISTS (SELECT 1 FROM public.payment_intents i WHERE i.booking_id = b.id
              AND i.status = 'pending' AND i.expires_at > NOW());
    GET DIAGNOSTICS v_count = ROW_COUNT;
    RETURN v_count;
END;
$$;
REVOKE ALL ON FUNCTION rental_private.release_payment_holds() FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION rental_private.run_job(p_job TEXT, p_actor UUID DEFAULT NULL)
RETURNS INTEGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_id BIGINT; v_n INTEGER;
BEGIN
    IF p_job IS NULL OR p_job NOT IN ('expire_requests', 'flag_overdue', 'send_reminders', 'escalation_due',
        'expire_payment_intents', 'release_payment_holds') THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    DELETE FROM rental_private.job_runs WHERE started_at < NOW() - INTERVAL '30 days';
    INSERT INTO rental_private.job_runs(job, triggered_by) VALUES (p_job, p_actor) RETURNING id INTO v_id;
    BEGIN
        v_n := CASE p_job
            WHEN 'expire_requests' THEN rental_private.expire_requests()
            WHEN 'flag_overdue' THEN rental_private.flag_overdue_bookings()
            WHEN 'send_reminders' THEN rental_private.send_reminders()
            WHEN 'escalation_due' THEN rental_private.flag_escalation_due()
            WHEN 'expire_payment_intents' THEN rental_private.expire_payment_intents()
            WHEN 'release_payment_holds' THEN rental_private.release_payment_holds()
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
        'expire_payment_intents', rental_private.run_job('expire_payment_intents', p_actor),
        'release_payment_holds', rental_private.run_job('release_payment_holds', p_actor));
END;
$$;

DO $do$
DECLARE v_cron_db TEXT := current_setting('cron.database_name', true);
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_available_extensions WHERE name = 'pg_cron') THEN
        RAISE NOTICE 'pg_cron is not available here: release_payment_holds runs through admin_run_jobs().';
    ELSIF v_cron_db IS NULL OR v_cron_db <> current_database() THEN
        RAISE NOTICE 'pg_cron serves database %: schedule not created here.', coalesce(v_cron_db, '(none)');
    ELSE
        CREATE EXTENSION IF NOT EXISTS pg_cron WITH SCHEMA pg_catalog;
        PERFORM cron.schedule('rental-release-payment-holds', '*/5 * * * *',
            $job$SELECT rental_private.run_job('release_payment_holds')$job$);
    END IF;
END
$do$;

-- ---------------------------------------------------------------- 8. account deletion erases the address
CREATE FUNCTION rental_private.forget_address_on_delete()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    UPDATE public.profile_private SET address_text = NULL, address_lat = NULL, address_lng = NULL, address_note = NULL
        WHERE user_id = NEW.id;
    DELETE FROM public.renter_standing_terms WHERE user_id = NEW.id;
    UPDATE public.items SET auto_accept = FALSE WHERE lender_id = NEW.id AND auto_accept;
    RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION rental_private.forget_address_on_delete() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER profile_deleted_forget_address AFTER UPDATE OF status ON public.profiles
    FOR EACH ROW WHEN (NEW.status = 'deleted' AND OLD.status IS DISTINCT FROM 'deleted')
    EXECUTE FUNCTION rental_private.forget_address_on_delete();

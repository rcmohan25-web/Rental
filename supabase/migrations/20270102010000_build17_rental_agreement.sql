-- Build 1.7 (UI and agreement): one printable rental agreement per booking.
--   * rental_agreements keeps the frozen agreement content and its SHA-256 fingerprint. It is written the first time a
--     party (or an admin) opens the agreement, from payment_verified on, and never changes afterwards, so a printed
--     copy can always be checked against the fingerprint.
--   * get_rental_agreement(booking): Borrower, Renter or admin. Both parties' first and verified legal names, phone
--     numbers, the item, the dates, every snapshot amount (rent, deposit, Renter delivery fee, commission, Renter
--     earning, Borrower total, late fee multiplier), the delivery address, the accepted terms versions with the
--     acceptance times, and the fingerprint. An admin opening it is audited (print_agreement).
--   * verify_rental_agreement(booking, fingerprint): anyone signed in who is a party or an admin can check whether a
--     printed fingerprint matches.
-- The PDF itself (with signature lines for both parties) is drawn by the apps from this content.
-- Note: the agreement holds the parties' names and phone numbers as they were at payment. Account deletion keeps the
-- booking history (see docs/limitations.md), and the agreement with it.

CREATE TABLE public.rental_agreements (
    booking_id UUID PRIMARY KEY REFERENCES public.bookings(id),
    content JSONB NOT NULL,
    fingerprint TEXT NOT NULL CHECK (fingerprint ~ '^[0-9a-f]{64}$'),
    issued_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
ALTER TABLE public.rental_agreements ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.rental_agreements FROM PUBLIC, anon, authenticated;

-- Frozen rows: no update, no delete.
CREATE FUNCTION rental_private.guard_rental_agreement()
RETURNS TRIGGER LANGUAGE plpgsql SET search_path = '' AS $$
BEGIN
    RAISE EXCEPTION 'AGREEMENT_IMMUTABLE';
END;
$$;
REVOKE ALL ON FUNCTION rental_private.guard_rental_agreement() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER rental_agreement_guard BEFORE UPDATE OR DELETE ON public.rental_agreements
    FOR EACH ROW EXECUTE FUNCTION rental_private.guard_rental_agreement();

-- The content of the agreement as it stands now (not yet frozen).
CREATE FUNCTION rental_private.build_agreement_content(b public.bookings)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_item public.items; v_party JSONB; v_terms JSONB; d public.booking_delivery;
BEGIN
    SELECT * INTO v_item FROM public.items WHERE id = b.item_id;
    SELECT * INTO d FROM public.booking_delivery WHERE booking_id = b.id;
    SELECT jsonb_object_agg(x.side, x.j) INTO v_party FROM (
        SELECT CASE WHEN p.id = b.borrower_id THEN 'borrower' ELSE 'renter' END AS side,
            jsonb_build_object('user_id', p.id,
                'name', btrim(coalesce(p.display_name, '')),
                'legal_name', pp.legal_name,
                'legal_name_verified', pp.legal_name IS NOT NULL,
                'phone', pp.phone,
                'id_verified', p.kyc_status = 'verified') AS j
        FROM public.profiles p LEFT JOIN public.profile_private pp ON pp.user_id = p.id
        WHERE p.id IN (b.borrower_id, b.lender_id)) x;
    SELECT coalesce(jsonb_agg(jsonb_build_object('role', a.role, 'title', t.title, 'version', t.version,
            'accepted_at', a.accepted_at, 'app_version', a.app_version) ORDER BY a.role, a.accepted_at), '[]'::JSONB)
        INTO v_terms
        FROM public.terms_acceptances a JOIN public.terms_documents t ON t.id = a.terms_document_id
        WHERE a.booking_id = b.id;
    RETURN jsonb_build_object(
        'agreement_number', 'RA-' || upper(left(replace(b.id::TEXT, '-', ''), 10)),
        'booking_id', b.id,
        'item', jsonb_build_object('id', v_item.id, 'title', v_item.title, 'category', v_item.category,
            'condition', v_item.condition, 'declared_value', b.declared_value_snapshot),
        'start_date', b.start_date, 'end_date', b.end_date, 'rental_days', b.rental_days,
        'money', jsonb_build_object(
            'daily_rate', b.agreed_daily_rate,
            'rental_fee', b.rental_fee,
            'deposit_amount', b.deposit_amount,
            'delivery_fee', b.delivery_fee,
            'commission_amount', b.commission_amount,
            'lender_earning', b.lender_earning,
            'borrower_total', rental_private.borrower_total(b),
            'late_fee_multiplier', b.late_fee_multiplier,
            'return_grace_hours', b.return_grace_hours,
            'currency', 'NPR'),
        'borrower', v_party -> 'borrower',
        'renter', v_party -> 'renter',
        'delivery', CASE WHEN d.booking_id IS NULL THEN NULL ELSE jsonb_build_object('address', d.address_text,
            'latitude', d.latitude, 'longitude', d.longitude, 'note', d.note) END,
        'terms', v_terms,
        'company', 'Sapati',
        'notes', jsonb_build_array(
            'Prototype: payments, refunds and payouts are recorded by Sapati; eSewa runs in test mode.',
            'The deposit is returned after the item comes back, less any approved late fee or damage.',
            'Signatures are optional and only confirm the details above; the accepted terms apply either way.'));
END;
$$;
REVOKE ALL ON FUNCTION rental_private.build_agreement_content(public.bookings) FROM PUBLIC, anon, authenticated;

CREATE FUNCTION public.get_rental_agreement(p_booking_id UUID)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings; v_admin BOOLEAN; a public.rental_agreements; v_content JSONB;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    v_admin := public.is_admin();
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id;
    IF NOT FOUND OR NOT (b.borrower_id = auth.uid() OR b.lender_id = auth.uid() OR v_admin) THEN
        RAISE EXCEPTION 'NOT_ALLOWED';
    END IF;
    SELECT * INTO a FROM public.rental_agreements WHERE booking_id = b.id;
    IF NOT FOUND THEN
        IF b.status NOT IN ('payment_verified', 'handed_over', 'returned', 'completed', 'disputed') THEN
            RAISE EXCEPTION 'AGREEMENT_NOT_READY';
        END IF;
        v_content := rental_private.build_agreement_content(b);
        INSERT INTO public.rental_agreements(booking_id, content, fingerprint)
            VALUES (b.id, v_content, encode(extensions.digest(convert_to(v_content::TEXT, 'UTF8'), 'sha256'), 'hex'))
            ON CONFLICT (booking_id) DO NOTHING;
        SELECT * INTO a FROM public.rental_agreements WHERE booking_id = b.id;
    END IF;
    IF v_admin AND NOT (b.borrower_id = auth.uid() OR b.lender_id = auth.uid()) THEN
        INSERT INTO public.audit_log(actor_id, action, target_id, before_value, after_value)
            VALUES (auth.uid(), 'print_agreement', b.id::TEXT, NULL, jsonb_build_object('fingerprint', a.fingerprint));
    END IF;
    RETURN a.content || jsonb_build_object('fingerprint', a.fingerprint, 'issued_at', a.issued_at,
        'status', b.status, 'viewer', CASE WHEN b.borrower_id = auth.uid() THEN 'borrower'
            WHEN b.lender_id = auth.uid() THEN 'renter' ELSE 'admin' END);
END;
$$;
REVOKE ALL ON FUNCTION public.get_rental_agreement(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_rental_agreement(UUID) TO authenticated;

CREATE FUNCTION public.verify_rental_agreement(p_booking_id UUID, p_fingerprint TEXT)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings; a public.rental_agreements;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id;
    IF NOT FOUND OR NOT (b.borrower_id = auth.uid() OR b.lender_id = auth.uid() OR public.is_admin()) THEN
        RAISE EXCEPTION 'NOT_ALLOWED';
    END IF;
    SELECT * INTO a FROM public.rental_agreements WHERE booking_id = b.id;
    IF NOT FOUND THEN RAISE EXCEPTION 'AGREEMENT_NOT_READY'; END IF;
    RETURN jsonb_build_object('matches', a.fingerprint = lower(btrim(coalesce(p_fingerprint, ''))),
        'issued_at', a.issued_at);
END;
$$;
REVOKE ALL ON FUNCTION public.verify_rental_agreement(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.verify_rental_agreement(UUID, TEXT) TO authenticated;

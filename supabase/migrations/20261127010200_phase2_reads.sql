-- Build 0.5 (Phase 2), part 3: narrow read RPCs. Additive.
-- get_booking_contact, get_active_terms, list_renter_inbox, admin_list_bookings.

-- Always returns first name and area. Phone and exact address stay null until the booking is
-- payment_verified or later. The exact address only goes to the Borrower (or an admin).
CREATE FUNCTION public.get_booking_contact(p_booking_id UUID)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings; v_other UUID; v_unlocked BOOLEAN; v_name TEXT; v_phone TEXT;
    v_area TEXT; v_addr TEXT; v_lender_side BOOLEAN;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id;
    IF NOT FOUND OR NOT (b.borrower_id = auth.uid() OR b.lender_id = auth.uid() OR public.is_admin()) THEN
        RAISE EXCEPTION 'NOT_ALLOWED';
    END IF;
    -- v_lender_side: the caller is the Renter, so the other person is the Borrower.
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
        IF NOT v_lender_side THEN
            SELECT exact_address INTO v_addr FROM public.item_pickup_details WHERE item_id = b.item_id;
        END IF;
    END IF;
    RETURN jsonb_build_object('first_name', v_name, 'area', coalesce(v_area, ''), 'unlocked', v_unlocked,
        'phone', v_phone, 'exact_address', v_addr);
END;
$$;

CREATE FUNCTION public.get_active_terms(p_audience TEXT)
RETURNS JSONB LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
    SELECT jsonb_build_object('id', id, 'audience', audience, 'version', version,
        'content', content, 'published_at', published_at)
    FROM public.terms_documents
    WHERE audience = p_audience AND is_active AND status = 'published' AND auth.uid() IS NOT NULL;
$$;

CREATE FUNCTION public.list_renter_inbox()
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF NOT public.is_active_user() THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    RETURN coalesce((SELECT jsonb_agg(x.r ORDER BY x.created_at DESC) FROM (
        SELECT jsonb_build_object('booking', to_jsonb(b), 'item_title', i.title,
            'borrower_first_name', split_part(btrim(coalesce(p.display_name, '')), ' ', 1)) AS r, b.created_at
        FROM public.bookings b JOIN public.items i ON i.id = b.item_id JOIN public.profiles p ON p.id = b.borrower_id
        WHERE b.lender_id = auth.uid() AND b.snapshot_recorded_at IS NOT NULL
        ORDER BY b.created_at DESC LIMIT 100) x), '[]'::JSONB);
END;
$$;

CREATE FUNCTION public.admin_list_bookings(p_statuses TEXT[] DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    RETURN coalesce((SELECT jsonb_agg(x.r ORDER BY x.created_at) FROM (
        SELECT jsonb_build_object('booking', to_jsonb(b), 'item_title', i.title,
            'lender_name', pl.display_name, 'borrower_name', pb.display_name,
            'lender_kyc', pl.kyc_status, 'borrower_kyc', pb.kyc_status,
            'payment', (SELECT to_jsonb(p) FROM public.booking_payments p WHERE p.booking_id = b.id
                ORDER BY p.submitted_at DESC LIMIT 1)) AS r, b.created_at
        FROM public.bookings b JOIN public.items i ON i.id = b.item_id
        JOIN public.profiles pl ON pl.id = b.lender_id JOIN public.profiles pb ON pb.id = b.borrower_id
        WHERE b.snapshot_recorded_at IS NOT NULL AND (p_statuses IS NULL OR b.status = ANY (p_statuses))
        ORDER BY b.created_at LIMIT 200) x), '[]'::JSONB);
END;
$$;

REVOKE ALL ON FUNCTION public.get_booking_contact(UUID), public.get_active_terms(TEXT),
    public.list_renter_inbox(), public.admin_list_bookings(TEXT[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_booking_contact(UUID), public.get_active_terms(TEXT),
    public.list_renter_inbox(), public.admin_list_bookings(TEXT[]) TO authenticated;

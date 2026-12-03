-- Build 0.6 (Phase 3), part 2: payout and refund marking, and the narrow read RPCs of Phase 3.
-- Additive. Owner: Srijan.
-- admin_mark_ledger_paid, get_handover_check, get_booking_settlement, list_my_earnings,
-- admin_list_cases, admin_get_case, admin_list_ledger, admin_list_users.

-- ---------------------------------------------------------------- payout and refund marking
ALTER TABLE public.ledger_entries ADD COLUMN proof_path TEXT;

-- Optional payout proof: the admin uploads into payment-proof/<admin id>/payouts/<file>.
CREATE POLICY payout_proof_insert_admin ON storage.objects FOR INSERT TO authenticated
    WITH CHECK (bucket_id = 'payment-proof' AND (storage.foldername(name))[1] = auth.uid()::TEXT
        AND (storage.foldername(name))[2] = 'payouts' AND public.is_admin());

-- Records a payout (Renter earning) or refund (Borrower deposit) made OUTSIDE the app.
CREATE FUNCTION public.admin_mark_ledger_paid(p_ledger_entry_id UUID, p_reference TEXT,
    p_proof_path TEXT DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE e public.ledger_entries; v_ref TEXT := btrim(p_reference); v_now TIMESTAMPTZ := NOW();
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    IF coalesce(length(v_ref), 0) = 0 THEN RAISE EXCEPTION 'REASON_REQUIRED'; END IF;
    SELECT * INTO e FROM public.ledger_entries WHERE id = p_ledger_entry_id FOR UPDATE;
    IF NOT FOUND OR e.status <> 'due' THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    IF p_proof_path IS NOT NULL AND (split_part(p_proof_path, '/', 1) <> auth.uid()::TEXT
        OR split_part(p_proof_path, '/', 2) <> 'payouts'
        OR NOT EXISTS (SELECT 1 FROM storage.objects WHERE bucket_id = 'payment-proof' AND name = p_proof_path))
        THEN RAISE EXCEPTION 'PROOF_MISSING'; END IF;
    UPDATE public.ledger_entries SET status = 'paid', reference = v_ref, paid_at = v_now, proof_path = p_proof_path
        WHERE id = e.id;
    INSERT INTO public.notifications(user_id, booking_id, event)
        VALUES (e.user_id, e.booking_id, CASE e.kind WHEN 'deposit_refund' THEN 'refund_paid' ELSE 'payout_paid' END);
    INSERT INTO public.audit_log(actor_id, action, target_id, before_value, after_value)
        VALUES (auth.uid(), 'mark_ledger_paid', e.id::TEXT, jsonb_build_object('status', e.status),
            jsonb_build_object('status', 'paid', 'reference', v_ref, 'amount', e.amount, 'kind', e.kind));
    RETURN jsonb_build_object('id', e.id, 'status', 'paid', 'paid_at', v_now);
END;
$$;

-- ---------------------------------------------------------------- Renter: handover screen facts
-- Only the Renter of the booking. The full verified name (not just the first name) so the Renter can
-- compare it with the original ID. Never the ID photo, never the code.
CREATE FUNCTION public.get_handover_check(p_booking_id UUID)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings; c public.booking_handover_codes; p public.profiles; v_title TEXT;
BEGIN
    IF NOT public.is_active_user() THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id;
    IF NOT FOUND OR b.lender_id <> auth.uid() THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    IF b.status NOT IN ('payment_verified', 'handed_over') THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    SELECT * INTO c FROM public.booking_handover_codes WHERE booking_id = b.id;
    SELECT * INTO p FROM public.profiles WHERE id = b.borrower_id;
    SELECT title INTO v_title FROM public.items WHERE id = b.item_id;
    RETURN jsonb_build_object('booking_id', b.id, 'item_title', coalesce(v_title, 'Item'),
        'borrower_name', coalesce(p.display_name, ''), 'borrower_verified', p.kyc_status = 'verified',
        'attempts_left', greatest(5 - coalesce(c.attempts, 0), 0),
        'locked', c.locked_at IS NOT NULL, 'used', c.used_at IS NOT NULL);
END;
$$;

-- ---------------------------------------------------------------- parties: settlement outcome
-- Each party sees only their own ledger row. Admin notes stay admin-only.
CREATE FUNCTION public.get_booking_settlement(p_booking_id UUID)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings; k public.booking_cases;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id;
    IF NOT FOUND OR NOT (b.borrower_id = auth.uid() OR b.lender_id = auth.uid() OR public.is_admin())
        THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    SELECT * INTO k FROM public.booking_cases WHERE booking_id = b.id;
    RETURN jsonb_build_object('booking_id', b.id, 'status', b.status,
        'deposit_amount', b.deposit_amount, 'lender_earning', b.lender_earning,
        'returned_at', b.returned_at, 'is_overdue', b.is_overdue,
        'decision', k.decision, 'deduction_amount', k.deduction_amount,
        'in_dispute', b.status = 'disputed', 'escalated', k.escalated_at IS NOT NULL,
        'entries', coalesce((SELECT jsonb_agg(jsonb_build_object('id', e.id, 'kind', e.kind, 'amount', e.amount,
            'status', e.status, 'reference', e.reference, 'paid_at', e.paid_at, 'created_at', e.created_at)
            ORDER BY e.kind) FROM public.ledger_entries e WHERE e.booking_id = b.id AND e.user_id = auth.uid()),
            '[]'::JSONB));
END;
$$;

-- ---------------------------------------------------------------- Renter: earnings
-- Ledger rows of the caller (lender_earning) plus bookings whose earning is not written yet (on hold).
CREATE FUNCTION public.list_my_earnings()
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF NOT public.is_active_user() THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    RETURN coalesce((SELECT jsonb_agg(x.r ORDER BY x.sort_at DESC) FROM (
        SELECT jsonb_build_object('booking_id', b.id, 'item_title', i.title, 'start_date', b.start_date,
            'end_date', b.end_date, 'booking_status', b.status, 'ledger_id', e.id, 'amount', e.amount,
            'status', e.status, 'reference', e.reference, 'paid_at', e.paid_at) AS r, e.created_at AS sort_at
        FROM public.ledger_entries e JOIN public.bookings b ON b.id = e.booking_id JOIN public.items i ON i.id = b.item_id
        WHERE e.user_id = auth.uid() AND e.kind = 'lender_earning'
        UNION ALL
        SELECT jsonb_build_object('booking_id', b.id, 'item_title', i.title, 'start_date', b.start_date,
            'end_date', b.end_date, 'booking_status', b.status, 'ledger_id', NULL, 'amount', b.lender_earning,
            'status', 'on_hold', 'reference', NULL, 'paid_at', NULL), b.updated_at
        FROM public.bookings b JOIN public.items i ON i.id = b.item_id
        WHERE b.lender_id = auth.uid() AND b.status IN ('payment_verified', 'handed_over', 'returned', 'disputed')
        LIMIT 300) x), '[]'::JSONB);
END;
$$;

-- ---------------------------------------------------------------- admin: case queues
-- One row per booking with the flags the admin needs to decide. p_queue:
--   handover: payment_verified and handed_over (code state, overdue)
--   settle:   returned with no flag (ready for settle_booking)
--   disputes: returned with a flag, or disputed, or handed_over past grace
--   closed:   completed (newest first)
CREATE FUNCTION rental_private.case_row(b public.bookings)
RETURNS JSONB LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
    SELECT jsonb_build_object('booking', to_jsonb(b), 'item_title', i.title,
        'lender_name', pl.display_name, 'borrower_name', pb.display_name,
        'lender_kyc', pl.kyc_status, 'borrower_kyc', pb.kyc_status,
        'payment', (SELECT to_jsonb(p) FROM public.booking_payments p WHERE p.booking_id = b.id
            ORDER BY p.submitted_at DESC LIMIT 1),
        'flags', to_jsonb(array_remove(ARRAY[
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
            CASE WHEN k.escalated_at IS NOT NULL THEN 'escalated' END,
            CASE WHEN c.locked_at IS NOT NULL AND c.used_at IS NULL THEN 'code_locked' END
        ], NULL)),
        'late_days', greatest(0, coalesce((b.returned_at AT TIME ZONE 'Asia/Kathmandu')::DATE,
            (NOW() AT TIME ZONE 'Asia/Kathmandu')::DATE) - b.end_date),
        'decision', k.decision, 'deduction_amount', k.deduction_amount, 'recoverable_amount', k.recoverable_amount)
    FROM public.items i, public.profiles pl, public.profiles pb
    LEFT JOIN public.booking_cases k ON k.booking_id = b.id
    LEFT JOIN public.booking_handover_codes c ON c.booking_id = b.id
    WHERE i.id = b.item_id AND pl.id = b.lender_id AND pb.id = b.borrower_id;
$$;
REVOKE ALL ON FUNCTION rental_private.case_row(public.bookings) FROM PUBLIC, anon, authenticated;

CREATE FUNCTION public.admin_list_cases(p_queue TEXT)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    IF p_queue IS NULL OR p_queue NOT IN ('handover', 'settle', 'disputes', 'closed') THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    RETURN coalesce((SELECT jsonb_agg(x.r ORDER BY x.sort_at) FROM (
        SELECT r, CASE WHEN p_queue = 'closed' THEN -extract(epoch FROM b.updated_at) ELSE extract(epoch FROM b.end_date::TIMESTAMP) END AS sort_at
        FROM public.bookings b, LATERAL (SELECT rental_private.case_row(b) AS r) cr
        WHERE b.snapshot_recorded_at IS NOT NULL AND (
            (p_queue = 'handover' AND b.status IN ('payment_verified', 'handed_over'))
            OR (p_queue = 'settle' AND b.status = 'returned' AND jsonb_array_length(cr.r->'flags') = 0)
            OR (p_queue = 'disputes' AND (b.status = 'disputed'
                OR (b.status = 'returned' AND jsonb_array_length(cr.r->'flags') > 0)
                OR (b.status = 'handed_over' AND coalesce(rental_private.is_past_grace(b.end_date), FALSE))))
            OR (p_queue = 'closed' AND b.status = 'completed'))
        ORDER BY sort_at LIMIT 200) x), '[]'::JSONB);
END;
$$;

-- Everything an admin needs to decide one case. Evidence comes as storage paths; the app turns them
-- into short-lived signed URLs (handover bucket: admin read only). The code hash is never returned.
CREATE FUNCTION public.admin_get_case(p_booking_id UUID)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings;
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id;
    IF NOT FOUND THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    RETURN rental_private.case_row(b) || jsonb_build_object(
        'pickup', (SELECT jsonb_build_object('recorded_at', h.recorded_at, 'item_photo_paths', to_jsonb(h.item_photo_paths),
            'checklist', h.checklist, 'borrower_face_path', h.borrower_face_path,
            'borrower_id_photo_path', h.borrower_id_photo_path, 'note', h.note)
            FROM public.handover_records h WHERE h.booking_id = b.id AND h.stage = 'pickup'),
        'return', (SELECT jsonb_build_object('recorded_at', h.recorded_at, 'item_photo_paths', to_jsonb(h.item_photo_paths),
            'no_issues', h.no_issues, 'note', h.note)
            FROM public.handover_records h WHERE h.booking_id = b.id AND h.stage = 'return'),
        'receipt', (SELECT jsonb_build_object('condition_ok', r.condition_ok, 'note', r.note, 'confirmed_at', r.confirmed_at)
            FROM public.receipt_confirmations r WHERE r.booking_id = b.id),
        'damage', coalesce((SELECT jsonb_agg(jsonb_build_object('id', d.id, 'description', d.description,
            'photo_paths', to_jsonb(d.photo_paths), 'claimed_amount', d.claimed_amount, 'status', d.status,
            'created_at', d.created_at, 'escalated_at', d.escalated_at) ORDER BY d.created_at)
            FROM public.damage_reports d WHERE d.booking_id = b.id), '[]'::JSONB),
        'case', (SELECT jsonb_build_object('opened_at', k.opened_at, 'open_note', k.open_note,
            'escalated_at', k.escalated_at, 'escalation_note', k.escalation_note, 'decision', k.decision,
            'deduction_amount', k.deduction_amount, 'recoverable_amount', k.recoverable_amount,
            'resolution_note', k.resolution_note, 'resolved_at', k.resolved_at)
            FROM public.booking_cases k WHERE k.booking_id = b.id),
        'code', (SELECT jsonb_build_object('attempts', c.attempts, 'locked', c.locked_at IS NOT NULL,
            'used', c.used_at IS NOT NULL, 'reset_count', c.reset_count)
            FROM public.booking_handover_codes c WHERE c.booking_id = b.id),
        'ledger', coalesce((SELECT jsonb_agg(jsonb_build_object('id', e.id, 'kind', e.kind, 'amount', e.amount,
            'status', e.status, 'reference', e.reference, 'paid_at', e.paid_at) ORDER BY e.kind)
            FROM public.ledger_entries e WHERE e.booking_id = b.id), '[]'::JSONB),
        'legal_action_period_days', rental_private.setting_number('legal_action_period_days'),
        'return_grace_hours', rental_private.setting_number('return_grace_hours'));
END;
$$;

-- ---------------------------------------------------------------- admin: ledger
CREATE FUNCTION public.admin_list_ledger(p_status TEXT DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    IF p_status IS NOT NULL AND p_status NOT IN ('on_hold', 'due', 'paid') THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    RETURN coalesce((SELECT jsonb_agg(x.r ORDER BY x.created_at) FROM (
        SELECT jsonb_build_object('id', e.id, 'booking_id', e.booking_id, 'user_id', e.user_id, 'kind', e.kind,
            'amount', e.amount, 'status', e.status, 'reference', e.reference, 'paid_at', e.paid_at,
            'created_at', e.created_at, 'item_title', i.title, 'user_name', p.display_name,
            'phone', pp.phone, 'payout_details', pp.payout_details) AS r, e.created_at
        FROM public.ledger_entries e JOIN public.bookings b ON b.id = e.booking_id
        JOIN public.items i ON i.id = b.item_id JOIN public.profiles p ON p.id = e.user_id
        LEFT JOIN public.profile_private pp ON pp.user_id = e.user_id
        WHERE p_status IS NULL OR e.status = p_status
        ORDER BY e.created_at LIMIT 500) x), '[]'::JSONB);
END;
$$;

-- ---------------------------------------------------------------- admin: users
CREATE FUNCTION public.admin_list_users(p_search TEXT DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_q TEXT := nullif(btrim(p_search), '');
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    RETURN coalesce((SELECT jsonb_agg(x.r ORDER BY x.created_at DESC) FROM (
        SELECT jsonb_build_object('id', p.id, 'display_name', p.display_name, 'role', p.role, 'status', p.status,
            'kyc_status', p.kyc_status, 'created_at', p.created_at, 'phone', pp.phone, 'area', pp.area,
            'open_bookings', (SELECT count(*) FROM public.bookings b WHERE (b.lender_id = p.id OR b.borrower_id = p.id)
                AND b.status NOT IN ('declined', 'expired', 'cancelled', 'completed'))) AS r, p.created_at
        FROM public.profiles p LEFT JOIN public.profile_private pp ON pp.user_id = p.id
        WHERE v_q IS NULL OR p.display_name ILIKE '%' || v_q || '%' OR pp.phone ILIKE '%' || v_q || '%'
        ORDER BY p.created_at DESC LIMIT 200) x), '[]'::JSONB);
END;
$$;

REVOKE ALL ON FUNCTION public.admin_mark_ledger_paid(UUID, TEXT, TEXT), public.get_handover_check(UUID),
    public.get_booking_settlement(UUID), public.list_my_earnings(), public.admin_list_cases(TEXT),
    public.admin_get_case(UUID), public.admin_list_ledger(TEXT), public.admin_list_users(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_mark_ledger_paid(UUID, TEXT, TEXT), public.get_handover_check(UUID),
    public.get_booking_settlement(UUID), public.list_my_earnings(), public.admin_list_cases(TEXT),
    public.admin_get_case(UUID), public.admin_list_ledger(TEXT), public.admin_list_users(TEXT) TO authenticated;

-- Build 0.6 (Phase 3), part 1: handover, return, overdue and case resolution. Additive: earlier
-- migrations are not edited. Owner: Srijan.
-- 1. record_handover: evidence first, then the 6-digit code (wrong code counted and RETURNED, not raised,
--    so the attempt counter and the 5-try lock survive; see docs/security.md).
-- 2. record_return also accepts an overdue (disputed) booking that has no return yet.
-- 3. booking_cases: one case per booking (open, escalate, resolve). damage_reports.escalated_at.
-- 4. admin_resolve_case: open_dispute, no_deduction, deduct, escalate. Writes the two ledger rows.
-- 5. settle_booking: a booking completed through admin_resolve_case counts as settled.
-- 6. rental_private.flag_overdue_bookings(): the job body (scheduling is Phase 4).

-- ---------------------------------------------------------------- helpers
CREATE FUNCTION rental_private.setting_number(p_key TEXT)
RETURNS NUMERIC LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
    SELECT CASE WHEN jsonb_typeof(value) = 'number' THEN (value #>> '{}')::NUMERIC END
    FROM public.app_settings WHERE key = p_key;
$$;

-- End of the last booked day in Kathmandu (dates are inclusive), as a timestamptz.
CREATE FUNCTION rental_private.booking_due_at(p_end DATE)
RETURNS TIMESTAMPTZ LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
    SELECT ((p_end + 1)::TIMESTAMP AT TIME ZONE 'Asia/Kathmandu');
$$;

-- True when the item should be back: end of the booking plus return_grace_hours. NULL when the
-- grace setting is missing (never guessed).
CREATE FUNCTION rental_private.is_past_grace(p_end DATE)
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
    SELECT CASE WHEN g IS NULL THEN NULL
        ELSE NOW() > rental_private.booking_due_at(p_end) + make_interval(hours => g::INTEGER) END
    FROM (SELECT rental_private.setting_number('return_grace_hours') AS g) s;
$$;

REVOKE ALL ON FUNCTION rental_private.setting_number(TEXT), rental_private.booking_due_at(DATE),
    rental_private.is_past_grace(DATE) FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------- cases
ALTER TABLE public.damage_reports ADD COLUMN escalated_at TIMESTAMPTZ;

CREATE TABLE public.booking_cases (
    booking_id UUID PRIMARY KEY REFERENCES public.bookings(id),
    opened_by UUID REFERENCES public.profiles(id),
    opened_at TIMESTAMPTZ,
    open_note TEXT,
    escalated_by UUID REFERENCES public.profiles(id),
    escalated_at TIMESTAMPTZ,
    escalation_note TEXT,
    decision TEXT CHECK (decision IN ('no_deduction', 'deduct')),
    deduction_amount NUMERIC(16,2) CHECK (deduction_amount >= 0),
    recoverable_amount NUMERIC(16,2) CHECK (recoverable_amount >= 0),
    resolution_note TEXT,
    resolved_by UUID REFERENCES public.profiles(id),
    resolved_at TIMESTAMPTZ,
    CHECK ((decision IS NULL) = (resolved_at IS NULL)),
    CHECK (decision IS NULL OR (deduction_amount IS NOT NULL AND recoverable_amount IS NOT NULL
        AND resolved_by IS NOT NULL AND length(btrim(resolution_note)) > 0))
);
-- Admin read only. Parties learn the outcome through get_booking_settlement (no internal notes).
ALTER TABLE public.booking_cases ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.booking_cases FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.booking_cases TO authenticated;
CREATE POLICY booking_cases_admin_read ON public.booking_cases FOR SELECT TO authenticated USING (public.is_admin());

-- ---------------------------------------------------------------- record_handover
CREATE FUNCTION public.record_handover(p_booking_id UUID, p_code TEXT, p_item_photo_paths TEXT[],
    p_checklist JSONB, p_borrower_face_path TEXT, p_borrower_id_photo_path TEXT)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings; c public.booking_handover_codes; v_id UUID; v_attempts INTEGER;
BEGIN
    IF NOT public.is_active_user() THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND OR b.lender_id <> auth.uid() THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    IF b.status <> 'payment_verified' THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    SELECT * INTO c FROM public.booking_handover_codes WHERE booking_id = b.id FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    IF c.used_at IS NOT NULL THEN RAISE EXCEPTION 'CODE_USED'; END IF;
    IF c.locked_at IS NOT NULL THEN RAISE EXCEPTION 'CODE_LOCKED'; END IF;
    -- Evidence is checked before the code, so a missing photo never costs an attempt.
    IF p_checklist IS NULL OR jsonb_typeof(p_checklist) <> 'object' OR p_checklist = '{}'::JSONB
        THEN RAISE EXCEPTION 'EVIDENCE_MISSING'; END IF;
    IF cardinality(p_item_photo_paths) > 5 THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    PERFORM public.check_evidence_paths(b.id, p_item_photo_paths);
    IF p_borrower_face_path IS NULL OR p_borrower_id_photo_path IS NULL
        OR p_borrower_face_path = p_borrower_id_photo_path
        OR p_borrower_face_path = ANY (p_item_photo_paths) OR p_borrower_id_photo_path = ANY (p_item_photo_paths)
        OR NOT rental_private.evidence_paths_valid(b.id, auth.uid(), ARRAY[p_borrower_face_path, p_borrower_id_photo_path])
        THEN RAISE EXCEPTION 'EVIDENCE_MISSING'; END IF;
    IF p_code IS NULL OR p_code !~ '^[0-9]{6}$'
        OR rental_private.handover_code_hash(b.id, c.nonce, p_code) <> c.code_hash THEN
        UPDATE public.booking_handover_codes SET attempts = attempts + 1,
            locked_at = CASE WHEN attempts + 1 >= 5 THEN NOW() END
            WHERE booking_id = b.id RETURNING attempts INTO v_attempts;
        IF v_attempts >= 5 THEN
            INSERT INTO public.notifications(user_id, booking_id, event)
                SELECT id, b.id, 'handover_code_locked' FROM public.profiles WHERE role = 'admin' AND status = 'active';
        END IF;
        -- Returned, not raised: raising would roll back the counter and the lock.
        RETURN jsonb_build_object('id', b.id, 'status', b.status,
            'error', CASE WHEN v_attempts >= 5 THEN 'CODE_LOCKED' ELSE 'CODE_INVALID' END,
            'attempts_left', greatest(5 - v_attempts, 0));
    END IF;
    UPDATE public.booking_handover_codes SET used_at = NOW() WHERE booking_id = b.id;
    INSERT INTO public.handover_records(booking_id, stage, recorded_by, item_photo_paths, checklist,
        borrower_face_path, borrower_id_photo_path)
        VALUES (b.id, 'pickup', auth.uid(), p_item_photo_paths, p_checklist, p_borrower_face_path, p_borrower_id_photo_path)
        RETURNING id INTO v_id;
    UPDATE public.bookings SET status = 'handed_over' WHERE id = b.id;
    RETURN jsonb_build_object('id', b.id, 'status', 'handed_over', 'handover_id', v_id);
END;
$$;
REVOKE ALL ON FUNCTION public.record_handover(UUID, TEXT, TEXT[], JSONB, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_handover(UUID, TEXT, TEXT[], JSONB, TEXT, TEXT) TO authenticated;

-- ---------------------------------------------------------------- record_return
-- Same as 20261124011000 plus: an overdue booking already moved to disputed can still get its return
-- (it stays disputed for the admin). Return time stays server-side.
CREATE OR REPLACE FUNCTION public.record_return(p_booking_id UUID, p_return_photo_paths TEXT[],
    p_no_issues BOOLEAN, p_note TEXT DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings; v_status TEXT; v_now TIMESTAMPTZ := NOW();
BEGIN
    IF NOT public.is_active_user() THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND OR b.lender_id <> auth.uid() THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    IF p_no_issues IS NULL THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    IF NOT ((b.status = 'handed_over' OR (b.status = 'disputed' AND NOT EXISTS (
        SELECT 1 FROM public.handover_records WHERE booking_id = b.id AND stage = 'return')))
        AND EXISTS (SELECT 1 FROM public.handover_records WHERE booking_id = b.id AND stage = 'pickup'))
        THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    IF NOT p_no_issues AND coalesce(length(btrim(p_note)), 0) = 0 THEN RAISE EXCEPTION 'NOTE_REQUIRED'; END IF;
    IF cardinality(p_return_photo_paths) > 5 THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    PERFORM public.check_evidence_paths(b.id, p_return_photo_paths);
    INSERT INTO public.handover_records(booking_id, stage, recorded_by, item_photo_paths, no_issues, note, recorded_at)
        VALUES (b.id, 'return', auth.uid(), p_return_photo_paths, p_no_issues, nullif(btrim(p_note), ''), v_now);
    v_status := CASE WHEN b.status = 'disputed' THEN 'disputed' ELSE 'returned' END;
    UPDATE public.bookings SET status = v_status, returned_at = v_now WHERE id = b.id;
    RETURN jsonb_build_object('id', b.id, 'status', v_status, 'returned_at', v_now);
END;
$$;

-- report_damage: also on a disputed booking that already has its return (same evidence rules).
CREATE OR REPLACE FUNCTION public.report_damage(p_booking_id UUID, p_description TEXT, p_photo_paths TEXT[],
    p_claimed_amount INTEGER)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings; v_id UUID;
BEGIN
    IF NOT public.is_active_user() THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND OR b.lender_id <> auth.uid() THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    IF NOT (b.status = 'returned' OR (b.status = 'disputed' AND EXISTS (
        SELECT 1 FROM public.handover_records WHERE booking_id = b.id AND stage = 'return')))
        THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    IF EXISTS (SELECT 1 FROM public.damage_reports WHERE booking_id = b.id AND status IN ('open', 'escalated'))
        THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    IF p_claimed_amount IS NULL OR p_claimed_amount < 0 OR coalesce(length(btrim(p_description)), 0) = 0
        THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    IF cardinality(p_photo_paths) > 5 THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    PERFORM public.check_evidence_paths(b.id, p_photo_paths);
    INSERT INTO public.damage_reports(booking_id, reported_by, description, photo_paths, claimed_amount)
        VALUES (b.id, auth.uid(), btrim(p_description), p_photo_paths, p_claimed_amount) RETURNING id INTO v_id;
    RETURN jsonb_build_object('report_id', v_id, 'status', 'open', 'booking_status', b.status);
END;
$$;

-- ---------------------------------------------------------------- overdue job body
-- handed_over past end date + grace: set is_overdue and move to disputed (contract transition 14).
-- Not scheduled here; Phase 4 adds pg_cron. Returns the number of bookings changed.
CREATE FUNCTION rental_private.flag_overdue_bookings()
RETURNS INTEGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_count INTEGER;
BEGIN
    IF rental_private.setting_number('return_grace_hours') IS NULL THEN RETURN 0; END IF;
    UPDATE public.bookings SET is_overdue = TRUE, status = 'disputed'
        WHERE status = 'handed_over' AND rental_private.is_past_grace(end_date);
    GET DIAGNOSTICS v_count = ROW_COUNT;
    RETURN v_count;
END;
$$;
REVOKE ALL ON FUNCTION rental_private.flag_overdue_bookings() FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------- admin_resolve_case
CREATE FUNCTION public.admin_resolve_case(p_booking_id UUID, p_decision TEXT,
    p_deduction_amount INTEGER DEFAULT NULL, p_note TEXT DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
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
    IF NOT EXISTS (SELECT 1 FROM public.booking_payments WHERE booking_id = b.id AND status = 'verified'
        AND amount_received = b.rental_fee + b.deposit_amount) THEN RAISE EXCEPTION 'PAYMENT_NOT_VERIFIED'; END IF;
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
$$;
REVOKE ALL ON FUNCTION public.admin_resolve_case(UUID, TEXT, INTEGER, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_resolve_case(UUID, TEXT, INTEGER, TEXT) TO authenticated;

-- ---------------------------------------------------------------- settle_booking
-- Same as 20261124011800 plus: a booking completed by admin_resolve_case is reported as already settled
-- (its ledger legitimately differs from the snapshot by the deduction).
CREATE OR REPLACE FUNCTION public.settle_booking(p_booking_id UUID)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings; h public.handover_records; r public.handover_records; v_ledger JSONB;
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
    IF (SELECT count(*) FROM public.booking_payments WHERE booking_id=b.id AND status='verified')<>1
        OR NOT EXISTS(SELECT 1 FROM public.booking_payments p WHERE p.booking_id=b.id AND p.status='verified'
            AND p.submitted_by=b.borrower_id AND p.amount_received=b.rental_fee+b.deposit_amount
            AND p.reviewed_at IS NOT NULL AND p.reviewed_by IS NOT NULL
            AND length(btrim(p.reference))>0 AND split_part(p.proof_path,'/',1)=b.borrower_id::TEXT
            AND split_part(p.proof_path,'/',2)=b.id::TEXT
            AND EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='payment-proof' AND name=p.proof_path))
        THEN RAISE EXCEPTION 'PAYMENT_NOT_VERIFIED'; END IF;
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
    IF (b.returned_at AT TIME ZONE 'Asia/Kathmandu')::DATE>b.end_date THEN RAISE EXCEPTION 'LATE_RULE_NOT_APPROVED'; END IF;
    IF EXISTS(SELECT 1 FROM public.ledger_entries WHERE booking_id=b.id) THEN RAISE EXCEPTION 'LEDGER_MISMATCH'; END IF;
    INSERT INTO public.ledger_entries(booking_id,user_id,kind,amount) VALUES
        (b.id,b.lender_id,'lender_earning',b.lender_earning),(b.id,b.borrower_id,'deposit_refund',b.deposit_amount);
    UPDATE public.bookings SET status='completed' WHERE id=b.id;
    SELECT jsonb_agg(jsonb_build_object('id',id,'kind',kind,'amount',amount,'status',status) ORDER BY kind)
        INTO v_ledger FROM public.ledger_entries WHERE booking_id=b.id;
    INSERT INTO public.audit_log(actor_id,action,target_id,before_value,after_value)
        VALUES(auth.uid(),'settle_booking',b.id::TEXT,jsonb_build_object('status',b.status),
            jsonb_build_object('status','completed','ledger',v_ledger));
    RETURN jsonb_build_object('id',b.id,'status','completed','already_settled',FALSE,'ledger',v_ledger);
END;
$$;
REVOKE ALL ON FUNCTION public.settle_booking(UUID) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.settle_booking(UUID) TO authenticated;

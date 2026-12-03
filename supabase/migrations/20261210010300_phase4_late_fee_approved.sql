-- Build 0.7 (Phase 4), part 4: the late-return rule, approved by the supervisor on 3 December 2026.
-- Additive. Written by Mohan. Same formula as Money.lateDays / Money.lateFee in rental_core (shared fixtures
-- shared/fixtures/money_cases.json "lateFee"):
--   deadline  = end of the end date in Kathmandu + return_grace_hours
--   late days = 0 when returned at or before the deadline, otherwise every started 24 hours after it (ceiling)
--   late fee  = round half up(late days x agreed daily rate x late_fee_multiplier), at most the deposit
--   The fee is taken from the deposit and added to the Renter earning (no commission on it). What the uncapped fee
--   is above the deposit is recorded as recoverable_amount for an offline process, never charged.
-- Snapshot rule: late_fee_multiplier and return_grace_hours are copied into the booking when it is created, so a later
-- settings change never changes an existing booking. Bookings created before this migration use the current setting.
-- settle_booking settles a late return with the fee (no more LATE_RULE_NOT_APPROVED); the Settle queue now takes returns
-- whose only flag is late_return.

-- ---------------------------------------------------------------- snapshot columns
-- Names match the frozen Booking model (late_fee_multiplier, return_grace_hours), so the apps read them as they are.
ALTER TABLE public.bookings
    ADD COLUMN late_fee_multiplier NUMERIC(6,2) CHECK (late_fee_multiplier IS NULL OR late_fee_multiplier >= 0),
    ADD COLUMN return_grace_hours INTEGER CHECK (return_grace_hours IS NULL OR return_grace_hours >= 0);

CREATE FUNCTION rental_private.snapshot_late_rule()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        NEW.late_fee_multiplier := rental_private.setting_number('late_fee_multiplier');
        NEW.return_grace_hours := rental_private.setting_number('return_grace_hours')::INTEGER;
    ELSIF NEW.late_fee_multiplier IS DISTINCT FROM OLD.late_fee_multiplier
        OR NEW.return_grace_hours IS DISTINCT FROM OLD.return_grace_hours THEN
        RAISE EXCEPTION 'SNAPSHOT_IMMUTABLE';
    END IF;
    RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION rental_private.snapshot_late_rule() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER booking_snapshot_late_rule BEFORE INSERT OR UPDATE ON public.bookings
    FOR EACH ROW EXECUTE FUNCTION rental_private.snapshot_late_rule();

-- ---------------------------------------------------------------- the rule
-- {late_days, fee, uncapped_fee, multiplier, grace_hours, deadline}. NULL when the booking has no return yet, or when
-- it came back after the end date and a needed setting is missing (never guessed).
CREATE FUNCTION rental_private.late_fee(b public.bookings)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_mult NUMERIC := coalesce(b.late_fee_multiplier, rental_private.setting_number('late_fee_multiplier'));
    v_grace NUMERIC := coalesce(b.return_grace_hours, rental_private.setting_number('return_grace_hours'));
    v_deadline TIMESTAMPTZ; v_minutes NUMERIC; v_days INTEGER := 0; v_raw NUMERIC := 0;
BEGIN
    IF b.returned_at IS NULL THEN RETURN NULL; END IF;
    -- Back by the end of the end date: never late, whatever the settings (same as before this migration).
    IF b.returned_at <= rental_private.booking_due_at(b.end_date) THEN
        RETURN jsonb_build_object('late_days', 0, 'fee', 0, 'uncapped_fee', 0, 'multiplier', v_mult,
            'grace_hours', v_grace, 'deadline', rental_private.booking_due_at(b.end_date));
    END IF;
    IF v_mult IS NULL OR v_grace IS NULL THEN RETURN NULL; END IF;
    v_deadline := rental_private.booking_due_at(b.end_date) + make_interval(hours => v_grace::INTEGER);
    IF b.returned_at > v_deadline THEN
        v_minutes := floor(extract(epoch FROM (b.returned_at - v_deadline)) / 60);
        v_days := ceil(greatest(v_minutes, 1) / 1440.0)::INTEGER;
        -- Half up on whole NPR, same as Dart: (price x days x multiplierX100 + 50) ~/ 100.
        v_raw := floor((b.agreed_daily_rate * v_days * round(v_mult * 100) + 50) / 100);
    END IF;
    RETURN jsonb_build_object('late_days', v_days, 'fee', least(v_raw, b.deposit_amount), 'uncapped_fee', v_raw,
        'multiplier', v_mult, 'grace_hours', v_grace, 'deadline', v_deadline);
END;
$$;
REVOKE ALL ON FUNCTION rental_private.late_fee(public.bookings) FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------- settle_booking
-- Same checks as 20261203010000; the only change is the late branch: instead of LATE_RULE_NOT_APPROVED the fee is
-- applied. A late settlement is recorded in booking_cases as decision 'deduct' (resolved by the settling admin, note
-- "Late return: ..."), so the parties see the deducted amount through get_booking_settlement, and settling again is
-- harmless.
CREATE OR REPLACE FUNCTION public.settle_booking(p_booking_id UUID)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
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
$$;
REVOKE ALL ON FUNCTION public.settle_booking(UUID) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.settle_booking(UUID) TO authenticated;

-- ---------------------------------------------------------------- queues
-- Same as 20261203010100 except: a return whose only flag is late_return is ready to settle (the fee is automatic);
-- it no longer waits in Disputes.
CREATE OR REPLACE FUNCTION public.admin_list_cases(p_queue TEXT)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    IF p_queue IS NULL OR p_queue NOT IN ('handover', 'settle', 'disputes', 'closed') THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    RETURN coalesce((SELECT jsonb_agg(x.r ORDER BY x.sort_at) FROM (
        SELECT r, CASE WHEN p_queue = 'closed' THEN -extract(epoch FROM b.updated_at) ELSE extract(epoch FROM b.end_date::TIMESTAMP) END AS sort_at
        FROM public.bookings b, LATERAL (SELECT rental_private.case_row(b) AS r) cr
        WHERE b.snapshot_recorded_at IS NOT NULL AND (
            (p_queue = 'handover' AND b.status IN ('payment_verified', 'handed_over'))
            OR (p_queue = 'settle' AND b.status = 'returned' AND jsonb_array_length((cr.r->'flags') - 'late_return') = 0)
            OR (p_queue = 'disputes' AND (b.status = 'disputed'
                OR (b.status = 'returned' AND jsonb_array_length((cr.r->'flags') - 'late_return') > 0)
                OR (b.status = 'handed_over' AND coalesce(rental_private.is_past_grace(b.end_date), FALSE))))
            OR (p_queue = 'closed' AND b.status = 'completed'))
        ORDER BY sort_at LIMIT 200) x), '[]'::JSONB);
END;
$$;
REVOKE ALL ON FUNCTION public.admin_list_cases(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_cases(TEXT) TO authenticated;

-- Admins and parties can see the late rule of a booking before settlement (preview only, nothing changes).
CREATE FUNCTION public.get_late_fee_preview(p_booking_id UUID)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings;
BEGIN
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id;
    IF NOT FOUND OR (auth.uid() NOT IN (b.borrower_id, b.lender_id) AND NOT public.is_admin())
        THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    RETURN rental_private.late_fee(b);
END;
$$;
REVOKE ALL ON FUNCTION public.get_late_fee_preview(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_late_fee_preview(UUID) TO authenticated;

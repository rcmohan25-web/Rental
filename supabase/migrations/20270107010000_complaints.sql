-- Complaints to Sapati: a number, a status and a deadline.
-- 1. Anyone signed in, also while suspended, can complain, with or without one of their own bookings. The number and the
--    deadline exist at once. An admin takes it in review and closes it with an answer the user reads. Closed is final.
-- 2. Different from reports: a report points at a listing or a person and gets no answer; a complaint always gets one.
-- 3. The deadline is a setting (complaint_response_days). 15 days is a starting value: summaries of the E-Commerce Act
--    name it, a lawyer has to confirm it. A change applies to new complaints.
-- 4. Notifications to the user and the admins; the daily operations check counts open and late complaints.

-- ---------------------------------------------------------------- setting
CREATE OR REPLACE FUNCTION public.validate_setting()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_number NUMERIC; v_text TEXT;
BEGIN
    IF NEW.key NOT IN ('commission_rate', 'deposit_rate', 'min_deposit_amount', 'late_fee_multiplier',
        'return_grace_hours', 'legal_action_period_days', 'request_expiry_hours',
        'min_declared_value', 'auto_approve_orders', 'id_photo_retention_days',
        'min_app_version', 'service_notice', 'phone_required', 'gateway_payments', 'payment_hold_minutes',
        'delivery_address_required', 'admin_two_step_required', 'complaint_response_days')
        AND NEW.key <> ALL (rental_private.company_setting_keys()) THEN RAISE EXCEPTION 'INVALID_KEY'; END IF;
    IF NEW.key = ANY (rental_private.company_setting_keys()) THEN
        IF jsonb_typeof(NEW.value) <> 'string' THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
        v_text := NEW.value #>> '{}';
        -- One line, trimmed. An empty text removes the detail.
        IF length(v_text) > 200 OR v_text <> btrim(v_text) OR v_text ~ '[[:cntrl:]]'
            THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
        IF NEW.key = 'support_email' AND v_text <> '' AND v_text !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$'
            THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
        IF NEW.key = 'support_phone' AND v_text <> '' AND v_text !~ '^\+?[0-9][0-9 ()-]{5,19}$'
            THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    ELSIF NEW.key IN ('min_app_version', 'service_notice') THEN
        IF jsonb_typeof(NEW.value) <> 'string' THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
        v_text := NEW.value #>> '{}';
        IF NEW.key = 'min_app_version' AND v_text !~ '^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$'
            THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
        IF NEW.key = 'service_notice' AND (length(v_text) > 280 OR v_text <> btrim(v_text))
            THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    ELSIF NEW.key IN ('auto_approve_orders', 'phone_required', 'gateway_payments', 'delivery_address_required',
        'admin_two_step_required') THEN
        IF jsonb_typeof(NEW.value) <> 'boolean' THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
        -- Only someone who used the second step may require it, or the last admin could lock everyone out.
        IF NEW.key = 'admin_two_step_required' AND NEW.value = 'true'::JSONB AND auth.uid() IS NOT NULL
            AND NOT rental_private.session_has_second_step() THEN RAISE EXCEPTION 'TWO_STEP_REQUIRED'; END IF;
    ELSE
        IF jsonb_typeof(NEW.value) <> 'number' THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
        v_number := (NEW.value #>> '{}')::NUMERIC;
        IF v_number < 0 OR (NEW.key IN ('commission_rate', 'deposit_rate') AND v_number > 1)
            OR (NEW.key IN ('request_expiry_hours', 'legal_action_period_days', 'id_photo_retention_days')
                AND v_number <= 0)
            OR (NEW.key = 'complaint_response_days' AND (v_number < 1 OR v_number > 90))
            OR (NEW.key = 'payment_hold_minutes' AND (v_number < 5 OR v_number > 1440))
            THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
        IF NEW.key IN ('commission_rate', 'deposit_rate') AND v_number <> round(v_number, 4)
            THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
        IF NEW.key IN ('min_deposit_amount', 'min_declared_value', 'id_photo_retention_days', 'payment_hold_minutes',
            'complaint_response_days')
            AND v_number <> trunc(v_number) THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    END IF;
    RETURN NEW;
END;
$$;

INSERT INTO public.app_settings(key, value) VALUES ('complaint_response_days', '15') ON CONFLICT (key) DO NOTHING;

-- ---------------------------------------------------------------- table
CREATE SEQUENCE rental_private.complaint_number;

CREATE TABLE public.complaints (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    number TEXT NOT NULL UNIQUE,
    user_id UUID NOT NULL REFERENCES public.profiles(id),
    booking_id UUID REFERENCES public.bookings(id),
    category TEXT NOT NULL CHECK (category IN ('payment', 'item', 'person', 'account', 'privacy', 'other')),
    description TEXT NOT NULL CHECK (length(description) BETWEEN 10 AND 2000),
    status TEXT NOT NULL DEFAULT 'received' CHECK (status IN ('received', 'in_review', 'resolved', 'rejected')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    due_at TIMESTAMPTZ NOT NULL,
    answer TEXT CHECK (length(answer) BETWEEN 5 AND 2000),
    closed_at TIMESTAMPTZ,
    closed_by UUID REFERENCES public.profiles(id),
    CONSTRAINT complaint_closed_with_answer CHECK ((status IN ('resolved', 'rejected'))
        = (answer IS NOT NULL AND closed_at IS NOT NULL AND closed_by IS NOT NULL)),
    CONSTRAINT complaint_open_without_answer CHECK (status IN ('resolved', 'rejected')
        OR (answer IS NULL AND closed_at IS NULL AND closed_by IS NULL))
);
CREATE INDEX complaints_user ON public.complaints(user_id, created_at DESC);
CREATE INDEX complaints_open ON public.complaints(due_at) WHERE status IN ('received', 'in_review');
CREATE INDEX complaints_booking ON public.complaints(booking_id) WHERE booking_id IS NOT NULL;
-- No client reads or writes the table: the functions below decide who sees what (closed_by is not for the user).
ALTER TABLE public.complaints ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.complaints FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------- events
CREATE OR REPLACE FUNCTION rental_private.notification_events()
RETURNS TEXT[] LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
    SELECT ARRAY['welcome', 'booking_requested', 'booking_declined', 'booking_expired', 'booking_cancelled',
        'booking_renter_accepted', 'booking_awaiting_payment', 'booking_payment_submitted', 'booking_payment_verified',
        'booking_handed_over', 'booking_returned', 'booking_completed', 'booking_disputed', 'payout_paid', 'refund_paid',
        'reminder_return_tomorrow', 'reminder_return_today', 'reminder_pickup_today', 'reminder_pay_now',
        'reminder_request_expiring', 'review_received', 'report_reviewed', 'receipt_disagreement', 'return_issue',
        'damage_report', 'case_escalation_due', 'booking_overdue', 'report_submitted', 'gateway_refund_due',
        'chat_message', 'message_reported', 'review_hidden', 'complaint_received', 'complaint_in_review',
        'complaint_answered', 'complaint_submitted'];
$$;
CREATE OR REPLACE FUNCTION rental_private.email_events()
RETURNS TEXT[] LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
    SELECT ARRAY['booking_renter_accepted', 'booking_payment_verified', 'booking_completed', 'complaint_received',
        'complaint_answered'];
$$;

-- ---------------------------------------------------------------- the user
CREATE FUNCTION rental_private.complaint_json(c public.complaints)
RETURNS JSONB LANGUAGE sql STABLE SET search_path = '' AS $$
    SELECT jsonb_build_object('id', c.id, 'number', c.number, 'booking_id', c.booking_id,
        'item_title', (SELECT i.title FROM public.bookings b JOIN public.items i ON i.id = b.item_id WHERE b.id = c.booking_id),
        'category', c.category, 'description', c.description, 'status', c.status, 'created_at', c.created_at,
        'due_at', c.due_at, 'answer', c.answer, 'closed_at', c.closed_at);
$$;
REVOKE ALL ON FUNCTION rental_private.complaint_json(public.complaints) FROM PUBLIC, anon, authenticated;

-- Sending the same open complaint again returns the first one, so a retry after a lost connection makes no second one.
CREATE FUNCTION public.submit_complaint(p_category TEXT, p_description TEXT, p_booking_id UUID DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_uid UUID := auth.uid(); v_text TEXT := btrim(coalesce(p_description, '')); v_days INTEGER;
    c public.complaints;
BEGIN
    IF v_uid IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    -- A suspended user may complain, for example about the suspension.
    PERFORM 1 FROM public.profiles WHERE id = v_uid AND status <> 'deleted' FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    IF p_category IS NULL OR p_category NOT IN ('payment', 'item', 'person', 'account', 'privacy', 'other')
        OR length(v_text) NOT BETWEEN 10 AND 2000 THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    IF p_booking_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.bookings
        WHERE id = p_booking_id AND v_uid IN (borrower_id, lender_id)) THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    SELECT * INTO c FROM public.complaints WHERE user_id = v_uid AND status IN ('received', 'in_review')
        AND category = p_category AND description = v_text AND booking_id IS NOT DISTINCT FROM p_booking_id;
    IF FOUND THEN RETURN rental_private.complaint_json(c); END IF;
    IF (SELECT count(*) FROM public.complaints WHERE user_id = v_uid AND status IN ('received', 'in_review')) >= 5
        THEN RAISE EXCEPTION 'RATE_LIMITED'; END IF;
    SELECT (value #>> '{}')::INTEGER INTO v_days FROM public.app_settings WHERE key = 'complaint_response_days';
    IF v_days IS NULL THEN RAISE EXCEPTION 'SETTING_UNAVAILABLE'; END IF;
    INSERT INTO public.complaints(number, user_id, booking_id, category, description, due_at)
        VALUES ('C-' || to_char(NOW() AT TIME ZONE 'Asia/Kathmandu', 'YYYY') || '-'
                || lpad(nextval('rental_private.complaint_number')::TEXT, 5, '0'),
            v_uid, p_booking_id, p_category, v_text, NOW() + make_interval(days => v_days))
        RETURNING * INTO c;
    INSERT INTO public.notifications(user_id, booking_id, event) VALUES (v_uid, p_booking_id, 'complaint_received');
    INSERT INTO public.notifications(user_id, booking_id, event)
        SELECT id, p_booking_id, 'complaint_submitted' FROM public.profiles WHERE role = 'admin' AND status = 'active';
    RETURN rental_private.complaint_json(c);
END;
$$;

CREATE FUNCTION public.list_my_complaints()
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    RETURN coalesce((SELECT jsonb_agg(rental_private.complaint_json(c) ORDER BY c.created_at DESC)
        FROM public.complaints c WHERE c.user_id = auth.uid()), '[]'::JSONB);
END;
$$;

-- ---------------------------------------------------------------- the admin
-- p_open TRUE: what still needs an answer, nearest deadline first. FALSE: closed ones, newest first.
CREATE FUNCTION public.admin_list_complaints(p_open BOOLEAN DEFAULT TRUE)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    RETURN coalesce((SELECT jsonb_agg(rental_private.complaint_json(x.c) || jsonb_build_object('user_id', (x.c).user_id,
            'user_name', p.display_name, 'user_status', p.status, 'closed_by_name', a.display_name) ORDER BY x.place)
        FROM (SELECT c, row_number() OVER (ORDER BY CASE WHEN p_open THEN c.due_at END, c.closed_at DESC, c.id) AS place
            FROM public.complaints c WHERE (c.status IN ('received', 'in_review')) = coalesce(p_open, TRUE)
            ORDER BY place LIMIT 200) x
        JOIN public.profiles p ON p.id = (x.c).user_id
        LEFT JOIN public.profiles a ON a.id = (x.c).closed_by), '[]'::JSONB);
END;
$$;

-- in_review: no answer yet. resolved or rejected: the answer is needed and the user reads it.
CREATE FUNCTION public.admin_update_complaint(p_complaint_id UUID, p_status TEXT, p_answer TEXT DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE c public.complaints; v_before TEXT; v_answer TEXT := nullif(btrim(coalesce(p_answer, '')), '');
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    IF p_status IS NULL OR p_status NOT IN ('in_review', 'resolved', 'rejected') THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    IF p_status = 'in_review' THEN
        IF v_answer IS NOT NULL THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    ELSIF v_answer IS NULL THEN RAISE EXCEPTION 'NOTE_REQUIRED';
    ELSIF length(v_answer) NOT BETWEEN 5 AND 2000 THEN RAISE EXCEPTION 'INVALID_VALUE';
    END IF;
    SELECT * INTO c FROM public.complaints WHERE id = p_complaint_id FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'NOT_FOUND'; END IF;
    IF c.status IN ('resolved', 'rejected') OR c.status = p_status THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    v_before := c.status;
    UPDATE public.complaints SET status = p_status, answer = v_answer,
        closed_at = CASE WHEN p_status <> 'in_review' THEN NOW() END,
        closed_by = CASE WHEN p_status <> 'in_review' THEN auth.uid() END
        WHERE id = c.id RETURNING * INTO c;
    INSERT INTO public.notifications(user_id, booking_id, event)
        SELECT c.user_id, c.booking_id, CASE p_status WHEN 'in_review' THEN 'complaint_in_review' ELSE 'complaint_answered' END
        FROM public.profiles WHERE id = c.user_id AND status <> 'deleted';
    INSERT INTO public.audit_log(actor_id, action, target_id, before_value, after_value)
        VALUES (auth.uid(), 'update_complaint', c.number, jsonb_build_object('status', v_before),
            jsonb_build_object('status', c.status, 'answer', c.answer));
    RETURN rental_private.complaint_json(c);
END;
$$;

REVOKE ALL ON FUNCTION public.submit_complaint(TEXT, TEXT, UUID), public.list_my_complaints(),
    public.admin_list_complaints(BOOLEAN), public.admin_update_complaint(UUID, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_complaint(TEXT, TEXT, UUID), public.list_my_complaints(),
    public.admin_list_complaints(BOOLEAN), public.admin_update_complaint(UUID, TEXT, TEXT) TO authenticated;

-- ---------------------------------------------------------------- daily operations check
CREATE OR REPLACE FUNCTION rental_private.ops_alerts()
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_alerts JSONB := '[]'::JSONB; v_n INTEGER; v_late INTEGER; v_list TEXT;
BEGIN
    -- Scheduled jobs that failed in the last 24 hours (job-failure alert).
    SELECT count(*), string_agg(DISTINCT job, ', ') INTO v_n, v_list FROM rental_private.job_runs
        WHERE error IS NOT NULL AND started_at > NOW() - INTERVAL '24 hours';
    IF v_n > 0 THEN
        v_alerts := v_alerts || jsonb_build_object('key', 'job_failures', 'level', 'fail',
            'detail', v_n || ' failed run(s) in 24 hours: ' || v_list || '. See Admin > Overview.');
    END IF;
    -- Jobs that ran before but not in the last 3 hours (pg_cron stopped or the project was paused).
    SELECT string_agg(job, ', ' ORDER BY job) INTO v_list FROM (
        SELECT job, max(started_at) AS last FROM rental_private.job_runs
        WHERE job IN ('expire_requests', 'flag_overdue', 'send_reminders') GROUP BY job) j
        WHERE j.last < NOW() - INTERVAL '3 hours';
    IF v_list IS NOT NULL THEN
        v_alerts := v_alerts || jsonb_build_object('key', 'jobs_stalled', 'level', 'warn',
            'detail', 'No run in 3 hours: ' || v_list || '. Check pg_cron or use "Run checks now".');
    END IF;
    SELECT count(*) INTO v_n FROM public.notification_deliveries
        WHERE status = 'failed' AND attempts >= 3 AND created_at > NOW() - INTERVAL '24 hours';
    IF v_n >= 5 THEN
        v_alerts := v_alerts || jsonb_build_object('key', 'delivery_failures', 'level', 'warn',
            'detail', v_n || ' push or e-mail deliveries failed for good in 24 hours. See the delivery card.');
    END IF;
    SELECT count(*) INTO v_n FROM public.payment_intents WHERE status = 'refund_due';
    IF v_n > 0 THEN
        v_alerts := v_alerts || jsonb_build_object('key', 'gateway_refunds', 'level', 'warn',
            'detail', v_n || ' eSewa payment(s) to refund by hand. See Admin > Payments.');
    END IF;
    SELECT count(*) INTO v_n FROM public.bookings WHERE status = 'payment_submitted'
        AND updated_at < NOW() - INTERVAL '24 hours';
    IF v_n > 0 THEN
        v_alerts := v_alerts || jsonb_build_object('key', 'payments_waiting', 'level', 'warn',
            'detail', v_n || ' payment proof(s) waiting more than 24 hours for an admin.');
    END IF;
    SELECT (SELECT count(*) FROM public.reports WHERE status = 'open')
         + (SELECT count(*) FROM public.message_reports WHERE status = 'open') INTO v_n;
    IF v_n > 0 THEN
        v_alerts := v_alerts || jsonb_build_object('key', 'open_reports', 'level', 'warn',
            'detail', v_n || ' open report(s) for listings, users or chat messages.');
    END IF;
    SELECT count(*), count(*) FILTER (WHERE due_at < NOW()) INTO v_n, v_late FROM public.complaints
        WHERE status IN ('received', 'in_review');
    IF v_n > 0 THEN
        v_alerts := v_alerts || jsonb_build_object('key', 'complaints_open', 'level', CASE WHEN v_late > 0 THEN 'fail' ELSE 'warn' END,
            'detail', v_n || ' complaint(s) without an answer, ' || v_late || ' past the deadline. See Admin > Complaints.');
    END IF;
    RETURN v_alerts;
END;
$$;
REVOKE ALL ON FUNCTION rental_private.ops_alerts() FROM PUBLIC, anon, authenticated;

-- Build 0.7 (Phase 4), part 1: scheduled jobs and the notification centre. Additive: earlier
-- migrations are not edited. Written by Mohan (Srijan's backend role for Phase 3 and 4).
-- 1. New admin setting id_photo_retention_days (whole days > 0), used by the retention job.
-- 2. rental_private.job_runs: one row per job run (admin overview shows the last runs).
-- 3. Job bodies: send_reminders (return tomorrow/today, pickup today, pay now, request expiring),
--    flag_escalation_due (tells admins a non-return case may be escalated), and flag_overdue_bookings
--    now also tells admins. All of them are idempotent: a reminder is sent once per user, booking, event.
-- 4. rental_private.run_job / run_all_jobs and public.admin_run_jobs ("Run checks now" in the admin).
-- 5. pg_cron schedules when the extension is available and this is its database (Supabase: postgres); otherwise a
--    NOTICE and the admin button or SELECT rental_private.run_all_jobs() do the same work.
-- 6. Notification RPCs: list_my_notifications, mark_notifications_read, count_unread_notifications.

-- ---------------------------------------------------------------- setting
CREATE OR REPLACE FUNCTION public.validate_setting()
RETURNS TRIGGER LANGUAGE plpgsql SET search_path = '' AS $$
DECLARE v_number NUMERIC;
BEGIN
    IF NEW.key NOT IN ('commission_rate', 'deposit_rate', 'min_deposit_amount', 'late_fee_multiplier',
        'return_grace_hours', 'legal_action_period_days', 'request_expiry_hours',
        'min_declared_value', 'auto_approve_orders', 'id_photo_retention_days') THEN RAISE EXCEPTION 'INVALID_KEY'; END IF;
    IF NEW.key = 'auto_approve_orders' THEN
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

-- ---------------------------------------------------------------- job log
CREATE TABLE rental_private.job_runs (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    job TEXT NOT NULL,
    started_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    finished_at TIMESTAMPTZ,
    changed INTEGER,
    error TEXT,
    triggered_by UUID
);
CREATE INDEX job_runs_job_started ON rental_private.job_runs(job, started_at DESC);
REVOKE ALL ON rental_private.job_runs FROM PUBLIC, anon, authenticated;

CREATE INDEX IF NOT EXISTS notifications_unread ON public.notifications(user_id) WHERE read_at IS NULL;
CREATE INDEX IF NOT EXISTS notifications_booking_event ON public.notifications(booking_id, event);

-- Today in Kathmandu (dates are date-only and read in Asia/Kathmandu).
CREATE FUNCTION rental_private.kathmandu_today()
RETURNS DATE LANGUAGE sql STABLE SET search_path = '' AS $$
    SELECT (NOW() AT TIME ZONE 'Asia/Kathmandu')::DATE;
$$;
REVOKE ALL ON FUNCTION rental_private.kathmandu_today() FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------- reminders
-- One notification per (user, booking, event): running the job again sends nothing new.
CREATE FUNCTION rental_private.send_reminders()
RETURNS INTEGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_today DATE := rental_private.kathmandu_today(); v_count INTEGER;
BEGIN
    INSERT INTO public.notifications(user_id, booking_id, event)
    SELECT x.user_id, x.booking_id, x.event FROM (
        -- The item goes back tomorrow (both parties).
        SELECT b.borrower_id AS user_id, b.id AS booking_id, 'reminder_return_tomorrow' AS event
            FROM public.bookings b WHERE b.status = 'handed_over' AND b.end_date = v_today + 1
        UNION ALL
        SELECT b.lender_id, b.id, 'reminder_return_tomorrow'
            FROM public.bookings b WHERE b.status = 'handed_over' AND b.end_date = v_today + 1
        -- The item goes back today (both parties).
        UNION ALL
        SELECT b.borrower_id, b.id, 'reminder_return_today'
            FROM public.bookings b WHERE b.status = 'handed_over' AND b.end_date = v_today
        UNION ALL
        SELECT b.lender_id, b.id, 'reminder_return_today'
            FROM public.bookings b WHERE b.status = 'handed_over' AND b.end_date = v_today
        -- Pickup day (payment verified, handover not recorded yet).
        UNION ALL
        SELECT b.borrower_id, b.id, 'reminder_pickup_today'
            FROM public.bookings b WHERE b.status = 'payment_verified' AND b.start_date <= v_today
        UNION ALL
        SELECT b.lender_id, b.id, 'reminder_pickup_today'
            FROM public.bookings b WHERE b.status = 'payment_verified' AND b.start_date <= v_today
        -- Approved for 12 hours and still not paid.
        UNION ALL
        SELECT b.borrower_id, b.id, 'reminder_pay_now'
            FROM public.bookings b WHERE b.status = 'awaiting_payment' AND b.updated_at < NOW() - INTERVAL '12 hours'
        -- A request expires within 6 hours and the Renter has not answered.
        UNION ALL
        SELECT b.lender_id, b.id, 'reminder_request_expiring'
            FROM public.bookings b WHERE b.status = 'requested' AND b.expires_at IS NOT NULL
                AND b.expires_at > NOW() AND b.expires_at <= NOW() + INTERVAL '6 hours'
    ) x
    JOIN public.profiles p ON p.id = x.user_id AND p.status <> 'deleted'
    WHERE NOT EXISTS (SELECT 1 FROM public.notifications n
        WHERE n.user_id = x.user_id AND n.booking_id = x.booking_id AND n.event = x.event);
    GET DIAGNOSTICS v_count = ROW_COUNT;
    RETURN v_count;
END;
$$;
REVOKE ALL ON FUNCTION rental_private.send_reminders() FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------- overdue (replaces the Phase 3 body)
-- Same rule as 20261203010000 plus a notification to every active admin for each booking moved.
CREATE OR REPLACE FUNCTION rental_private.flag_overdue_bookings()
RETURNS INTEGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_count INTEGER;
BEGIN
    IF rental_private.setting_number('return_grace_hours') IS NULL THEN RETURN 0; END IF;
    WITH moved AS (
        UPDATE public.bookings SET is_overdue = TRUE, status = 'disputed'
            WHERE status = 'handed_over' AND rental_private.is_past_grace(end_date)
            RETURNING id
    ), told AS (
        INSERT INTO public.notifications(user_id, booking_id, event)
        SELECT p.id, m.id, 'booking_overdue' FROM moved m
            CROSS JOIN public.profiles p WHERE p.role = 'admin' AND p.status = 'active'
        RETURNING 1
    )
    SELECT count(*) INTO v_count FROM moved;
    RETURN v_count;
END;
$$;
REVOKE ALL ON FUNCTION rental_private.flag_overdue_bookings() FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------- escalation due
-- A disputed, overdue booking whose legal action period has passed and that is not escalated yet:
-- tell each active admin once. Escalating stays an admin decision with a note (admin_resolve_case).
CREATE FUNCTION rental_private.flag_escalation_due()
RETURNS INTEGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_period NUMERIC := rental_private.setting_number('legal_action_period_days'); v_count INTEGER;
BEGIN
    IF v_period IS NULL THEN RETURN 0; END IF;
    INSERT INTO public.notifications(user_id, booking_id, event)
    SELECT p.id, b.id, 'case_escalation_due'
    FROM public.bookings b CROSS JOIN public.profiles p
    WHERE p.role = 'admin' AND p.status = 'active'
        AND b.status = 'disputed' AND b.is_overdue
        AND NOW() >= rental_private.booking_due_at(b.end_date) + make_interval(days => v_period::INTEGER)
        AND NOT EXISTS (SELECT 1 FROM public.booking_cases k WHERE k.booking_id = b.id AND k.escalated_at IS NOT NULL)
        AND NOT EXISTS (SELECT 1 FROM public.notifications n
            WHERE n.user_id = p.id AND n.booking_id = b.id AND n.event = 'case_escalation_due');
    GET DIAGNOSTICS v_count = ROW_COUNT;
    RETURN v_count;
END;
$$;
REVOKE ALL ON FUNCTION rental_private.flag_escalation_due() FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------- runner
-- Runs one job and logs it. A failing job is logged with its error and returns -1; its own changes
-- are rolled back (inner block), the log row stays. Log rows older than 30 days are pruned.
CREATE FUNCTION rental_private.run_job(p_job TEXT, p_actor UUID DEFAULT NULL)
RETURNS INTEGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_id BIGINT; v_n INTEGER;
BEGIN
    IF p_job IS NULL OR p_job NOT IN ('expire_requests', 'flag_overdue', 'send_reminders', 'escalation_due')
        THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    DELETE FROM rental_private.job_runs WHERE started_at < NOW() - INTERVAL '30 days';
    INSERT INTO rental_private.job_runs(job, triggered_by) VALUES (p_job, p_actor) RETURNING id INTO v_id;
    BEGIN
        v_n := CASE p_job
            WHEN 'expire_requests' THEN rental_private.expire_requests()
            WHEN 'flag_overdue' THEN rental_private.flag_overdue_bookings()
            WHEN 'send_reminders' THEN rental_private.send_reminders()
            WHEN 'escalation_due' THEN rental_private.flag_escalation_due()
        END;
        UPDATE rental_private.job_runs SET finished_at = NOW(), changed = v_n WHERE id = v_id;
    EXCEPTION WHEN OTHERS THEN
        UPDATE rental_private.job_runs SET finished_at = NOW(), error = SQLERRM WHERE id = v_id;
        v_n := -1;
    END;
    RETURN v_n;
END;
$$;

-- Order matters: expire first, then overdue (which may open cases), then reminders and escalation.
CREATE FUNCTION rental_private.run_all_jobs(p_actor UUID DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    RETURN jsonb_build_object(
        'expire_requests', rental_private.run_job('expire_requests', p_actor),
        'flag_overdue', rental_private.run_job('flag_overdue', p_actor),
        'send_reminders', rental_private.run_job('send_reminders', p_actor),
        'escalation_due', rental_private.run_job('escalation_due', p_actor));
END;
$$;
REVOKE ALL ON FUNCTION rental_private.run_job(TEXT, UUID), rental_private.run_all_jobs(UUID)
    FROM PUBLIC, anon, authenticated;

-- "Run checks now" in the admin overview (also the fallback when pg_cron is not available).
CREATE FUNCTION public.admin_run_jobs()
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_result JSONB;
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    v_result := rental_private.run_all_jobs(auth.uid());
    INSERT INTO public.audit_log(actor_id, action, target_id, before_value, after_value)
        VALUES (auth.uid(), 'run_jobs', 'scheduled_jobs', NULL, v_result);
    RETURN v_result;
END;
$$;
REVOKE ALL ON FUNCTION public.admin_run_jobs() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_run_jobs() TO authenticated;

-- ---------------------------------------------------------------- pg_cron
-- pg_cron can only be created in the database named by cron.database_name (on Supabase: postgres, where migrations run).
-- Anywhere else (the isolated databases of run_local_regression.py, a machine without pg_cron) the schedule is skipped with
-- a NOTICE, and admin_run_jobs() or SELECT rental_private.run_all_jobs() do the same work.
DO $do$
DECLARE v_cron_db TEXT := current_setting('cron.database_name', true);
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_available_extensions WHERE name = 'pg_cron') THEN
        RAISE NOTICE 'pg_cron is not available here. Jobs run only through admin_run_jobs() or rental_private.run_all_jobs().';
    ELSIF v_cron_db IS NULL OR v_cron_db <> current_database() THEN
        RAISE NOTICE 'pg_cron serves database % (not %): schedules not created here. Jobs run through admin_run_jobs().',
            coalesce(v_cron_db, '(pg_cron not loaded)'), current_database();
    ELSE
        CREATE EXTENSION IF NOT EXISTS pg_cron WITH SCHEMA pg_catalog;
        -- Named jobs: scheduling again with the same name updates the job (safe to re-run).
        PERFORM cron.schedule('rental-expire-requests', '*/15 * * * *',
            $job$SELECT rental_private.run_job('expire_requests')$job$);
        PERFORM cron.schedule('rental-flag-overdue', '5 * * * *',
            $job$SELECT rental_private.run_job('flag_overdue')$job$);
        PERFORM cron.schedule('rental-send-reminders', '20 * * * *',
            $job$SELECT rental_private.run_job('send_reminders')$job$);
        -- 03:15 UTC is 09:00 in Kathmandu.
        PERFORM cron.schedule('rental-escalation-due', '15 3 * * *',
            $job$SELECT rental_private.run_job('escalation_due')$job$);
    END IF;
END
$do$;

-- ---------------------------------------------------------------- notification centre
-- Newest first, at most 100. role tells the app which screen to open: borrower, renter or admin.
CREATE FUNCTION public.list_my_notifications(p_limit INTEGER DEFAULT 50, p_before TIMESTAMPTZ DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_uid UUID := auth.uid(); v_limit INTEGER := least(greatest(coalesce(p_limit, 50), 1), 100);
    v_result JSONB;
BEGIN
    IF v_uid IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.created_at DESC, x.id), '[]'::JSONB) INTO v_result FROM (
        SELECT n.id, n.event, n.booking_id, n.created_at, n.read_at, i.title AS item_title,
            CASE WHEN b.borrower_id = v_uid THEN 'borrower'
                 WHEN b.lender_id = v_uid THEN 'renter'
                 WHEN b.id IS NOT NULL THEN 'admin' END AS role
        FROM public.notifications n
        LEFT JOIN public.bookings b ON b.id = n.booking_id
        LEFT JOIN public.items i ON i.id = b.item_id
        WHERE n.user_id = v_uid AND (p_before IS NULL OR n.created_at < p_before)
        ORDER BY n.created_at DESC, n.id
        LIMIT v_limit
    ) x;
    RETURN v_result;
END;
$$;

-- Null p_ids marks every unread notification of the caller. Returns how many changed.
CREATE FUNCTION public.mark_notifications_read(p_ids UUID[] DEFAULT NULL)
RETURNS INTEGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_count INTEGER;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    UPDATE public.notifications SET read_at = NOW()
        WHERE user_id = auth.uid() AND read_at IS NULL AND (p_ids IS NULL OR id = ANY(p_ids));
    GET DIAGNOSTICS v_count = ROW_COUNT;
    RETURN v_count;
END;
$$;

CREATE FUNCTION public.count_unread_notifications()
RETURNS INTEGER LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    RETURN (SELECT count(*)::INTEGER FROM public.notifications WHERE user_id = auth.uid() AND read_at IS NULL);
END;
$$;

REVOKE ALL ON FUNCTION public.list_my_notifications(INTEGER, TIMESTAMPTZ), public.mark_notifications_read(UUID[]),
    public.count_unread_notifications() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.list_my_notifications(INTEGER, TIMESTAMPTZ), public.mark_notifications_read(UUID[]),
    public.count_unread_notifications() TO authenticated;

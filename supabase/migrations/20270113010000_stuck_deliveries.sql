-- Notice when push and e-mail are not sent, and never send old ones.
--
-- On rental-dev and rental-demo every call to deliver-notifications was refused for weeks (wrong values in Vault). The
-- rows waited, nothing failed "for good", so no check noticed. And after a repair people would have got all of them.

-- Messages that should have gone out more than an hour ago, and those given up in the last two days because of their age.
CREATE FUNCTION rental_private.stuck_deliveries()
RETURNS INTEGER LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
    SELECT count(*)::INTEGER FROM public.notification_deliveries
    WHERE (created_at < NOW() - INTERVAL '1 hour'
            AND (status IN ('pending', 'sending') OR (status = 'failed' AND attempts < 3)))
       OR (created_at > NOW() - INTERVAL '2 days' AND status = 'skipped' AND last_error = 'too old to send');
$$;
REVOKE ALL ON FUNCTION rental_private.stuck_deliveries() FROM PUBLIC, anon, authenticated;

-- Runs every minute before anything is sent. A message older than a day is not sent any more; the bell in the app has it.
CREATE OR REPLACE FUNCTION rental_private.run_notification_delivery()
RETURNS TEXT LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    DELETE FROM public.notification_deliveries WHERE created_at < NOW() - INTERVAL '30 days'
        AND status IN ('sent', 'skipped', 'failed');
    UPDATE public.notification_deliveries SET status = 'skipped', last_error = 'too old to send'
        WHERE created_at < NOW() - INTERVAL '1 day'
        AND (status IN ('pending', 'sending') OR (status = 'failed' AND attempts < 3));
    RETURN rental_private.kick_notification_delivery();
END;
$$;

-- As before, plus the number of stuck messages.
CREATE OR REPLACE FUNCTION public.admin_delivery_status()
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    RETURN jsonb_build_object(
        'pg_net', to_regprocedure('net.http_post(text,jsonb,jsonb,jsonb,integer)') IS NOT NULL,
        'vault_configured', rental_private.vault_secret('rental_functions_url') IS NOT NULL
            AND rental_private.vault_secret('rental_cron_secret') IS NOT NULL,
        'stuck', rental_private.stuck_deliveries(),
        'devices', (SELECT count(*) FROM public.device_tokens),
        'last_24h', (SELECT coalesce(jsonb_object_agg(k, c), '{}'::JSONB) FROM (
            SELECT channel || '_' || status AS k, count(*) AS c FROM public.notification_deliveries
            WHERE created_at > NOW() - INTERVAL '24 hours' GROUP BY channel, status) x),
        'last_errors', (SELECT coalesce(jsonb_agg(jsonb_build_object('channel', channel, 'error', last_error,
            'at', claimed_at) ORDER BY claimed_at DESC), '[]'::JSONB) FROM (
            SELECT channel, last_error, claimed_at FROM public.notification_deliveries
            WHERE status = 'failed' AND last_error IS NOT NULL ORDER BY claimed_at DESC LIMIT 5) e));
END;
$$;

-- As before, plus the alert delivery_stuck.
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
    -- Messages nobody could send: the address or the secret in Vault is wrong, or the Edge Function does not answer.
    v_n := rental_private.stuck_deliveries();
    IF v_n > 0 THEN
        v_alerts := v_alerts || jsonb_build_object('key', 'delivery_stuck', 'level', 'fail',
            'detail', v_n || ' push or e-mail message(s) not sent for more than an hour. See docs/operations/push-and-email.md, part 7.');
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

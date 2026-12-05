-- Build 1.2 (Phase 7): push notifications and e-mail.
--   1. device_tokens: one Firebase Cloud Messaging token per device, owned by the signed-in user.
--   2. notification_preferences: push on/off, e-mail on/off, muted events. Reminders stay in the app when push is off.
--   3. notification_deliveries: an outbox. Every new notification row queues a push (when the user has a device) and,
--      for the three agreed events, an e-mail. The Edge Function deliver-notifications claims and sends them.
--   4. Dispatcher: pg_cron every minute calls the Edge Function through pg_net when work is waiting. The function URL
--      and the cron secret live in Vault (rental_functions_url, rental_cron_secret); without them nothing is sent and
--      admin_delivery_status says so.
-- Owner: Srijan (built by Mohan, Build 1.2).

-- ---------------------------------------------------------------- events
-- Every event code the database writes into notifications (the app turns them into text).
CREATE FUNCTION rental_private.notification_events()
RETURNS TEXT[] LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
    SELECT ARRAY['welcome', 'booking_requested', 'booking_declined', 'booking_expired', 'booking_cancelled',
        'booking_renter_accepted', 'booking_awaiting_payment', 'booking_payment_submitted', 'booking_payment_verified',
        'booking_handed_over', 'booking_returned', 'booking_completed', 'booking_disputed', 'payout_paid', 'refund_paid',
        'reminder_return_tomorrow', 'reminder_return_today', 'reminder_pickup_today', 'reminder_pay_now',
        'reminder_request_expiring', 'review_received', 'report_reviewed', 'receipt_disagreement', 'return_issue',
        'damage_report', 'case_escalation_due', 'booking_overdue', 'report_submitted'];
$$;
-- The e-mails agreed for Build 1.2: request accepted, payment verified, booking settled.
CREATE FUNCTION rental_private.email_events()
RETURNS TEXT[] LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
    SELECT ARRAY['booking_renter_accepted', 'booking_payment_verified', 'booking_completed'];
$$;
REVOKE ALL ON FUNCTION rental_private.notification_events(), rental_private.email_events() FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------- 1. device tokens
CREATE TABLE public.device_tokens (
    token TEXT PRIMARY KEY CHECK (length(token) BETWEEN 20 AND 4096),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    platform TEXT NOT NULL CHECK (platform IN ('android', 'ios', 'web')),
    app_version TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX device_tokens_user ON public.device_tokens(user_id);
ALTER TABLE public.device_tokens ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.device_tokens FROM PUBLIC, anon, authenticated;
-- Clients never read or write tokens directly; the two RPCs below do it.

-- A token belongs to the device, so a new sign-in on the same phone moves it to the new user.
CREATE FUNCTION public.register_device_token(p_token TEXT, p_platform TEXT DEFAULT 'android', p_app_version TEXT DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_uid UUID := auth.uid();
BEGIN
    IF v_uid IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    IF NOT public.is_active_user() THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    IF p_token IS NULL OR length(btrim(p_token)) NOT BETWEEN 20 AND 4096
        OR p_platform IS NULL OR p_platform NOT IN ('android', 'ios', 'web') THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    INSERT INTO public.device_tokens(token, user_id, platform, app_version)
        VALUES (btrim(p_token), v_uid, p_platform, left(p_app_version, 40))
        ON CONFLICT (token) DO UPDATE SET user_id = v_uid, platform = EXCLUDED.platform,
            app_version = EXCLUDED.app_version, updated_at = NOW();
    -- At most 10 devices per user: the oldest go.
    DELETE FROM public.device_tokens WHERE user_id = v_uid AND token IN (
        SELECT token FROM public.device_tokens WHERE user_id = v_uid ORDER BY updated_at DESC OFFSET 10);
    RETURN jsonb_build_object('registered', TRUE);
END;
$$;

-- Called on sign-out. Removing someone else's token does nothing.
CREATE FUNCTION public.remove_device_token(p_token TEXT)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_count INTEGER;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    DELETE FROM public.device_tokens WHERE token = btrim(coalesce(p_token, '')) AND user_id = auth.uid();
    GET DIAGNOSTICS v_count = ROW_COUNT;
    RETURN jsonb_build_object('removed', v_count > 0);
END;
$$;
REVOKE ALL ON FUNCTION public.register_device_token(TEXT, TEXT, TEXT), public.remove_device_token(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.register_device_token(TEXT, TEXT, TEXT), public.remove_device_token(TEXT) TO authenticated;

-- ---------------------------------------------------------------- 2. preferences
CREATE TABLE public.notification_preferences (
    user_id UUID PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
    push_enabled BOOLEAN NOT NULL DEFAULT TRUE,
    email_enabled BOOLEAN NOT NULL DEFAULT TRUE,
    muted_events TEXT[] NOT NULL DEFAULT '{}',
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
ALTER TABLE public.notification_preferences ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.notification_preferences FROM PUBLIC, anon, authenticated;

CREATE FUNCTION public.get_my_notification_preferences()
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE p public.notification_preferences;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    SELECT * INTO p FROM public.notification_preferences WHERE user_id = auth.uid();
    RETURN jsonb_build_object('push_enabled', coalesce(p.push_enabled, TRUE),
        'email_enabled', coalesce(p.email_enabled, TRUE), 'muted_events', to_jsonb(coalesce(p.muted_events, '{}')),
        'events', to_jsonb(rental_private.notification_events()), 'email_events', to_jsonb(rental_private.email_events()));
END;
$$;

-- Null keeps the saved value. Muted events must be known codes (INVALID_VALUE otherwise).
CREATE FUNCTION public.set_my_notification_preferences(p_push_enabled BOOLEAN DEFAULT NULL,
    p_email_enabled BOOLEAN DEFAULT NULL, p_muted_events TEXT[] DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_uid UUID := auth.uid();
BEGIN
    IF v_uid IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    IF p_muted_events IS NOT NULL AND (cardinality(p_muted_events) > 50
        OR NOT p_muted_events <@ rental_private.notification_events()) THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    INSERT INTO public.notification_preferences(user_id) VALUES (v_uid) ON CONFLICT (user_id) DO NOTHING;
    UPDATE public.notification_preferences SET
        push_enabled = coalesce(p_push_enabled, push_enabled),
        email_enabled = coalesce(p_email_enabled, email_enabled),
        muted_events = coalesce((SELECT array_agg(DISTINCT e ORDER BY e) FROM unnest(p_muted_events) e), CASE
            WHEN p_muted_events IS NULL THEN muted_events ELSE '{}' END),
        updated_at = NOW()
    WHERE user_id = v_uid;
    RETURN public.get_my_notification_preferences();
END;
$$;
REVOKE ALL ON FUNCTION public.get_my_notification_preferences(),
    public.set_my_notification_preferences(BOOLEAN, BOOLEAN, TEXT[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_my_notification_preferences(),
    public.set_my_notification_preferences(BOOLEAN, BOOLEAN, TEXT[]) TO authenticated;

-- ---------------------------------------------------------------- 3. outbox
CREATE TABLE public.notification_deliveries (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    notification_id UUID NOT NULL REFERENCES public.notifications(id) ON DELETE CASCADE,
    channel TEXT NOT NULL CHECK (channel IN ('push', 'email')),
    status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'sending', 'sent', 'failed', 'skipped')),
    attempts INTEGER NOT NULL DEFAULT 0 CHECK (attempts >= 0),
    last_error TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    claimed_at TIMESTAMPTZ,
    sent_at TIMESTAMPTZ,
    UNIQUE (notification_id, channel)
);
CREATE INDEX notification_deliveries_open ON public.notification_deliveries(status, created_at)
    WHERE status IN ('pending', 'sending', 'failed');
ALTER TABLE public.notification_deliveries ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.notification_deliveries FROM PUBLIC, anon, authenticated;

CREATE FUNCTION rental_private.queue_notification_delivery()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE p public.notification_preferences;
BEGIN
    SELECT * INTO p FROM public.notification_preferences WHERE user_id = NEW.user_id;
    IF NEW.event = ANY (coalesce(p.muted_events, '{}')) THEN RETURN NEW; END IF;
    IF coalesce(p.push_enabled, TRUE) AND EXISTS (SELECT 1 FROM public.device_tokens WHERE user_id = NEW.user_id) THEN
        INSERT INTO public.notification_deliveries(notification_id, channel) VALUES (NEW.id, 'push')
            ON CONFLICT DO NOTHING;
    END IF;
    IF coalesce(p.email_enabled, TRUE) AND NEW.event = ANY (rental_private.email_events()) THEN
        INSERT INTO public.notification_deliveries(notification_id, channel) VALUES (NEW.id, 'email')
            ON CONFLICT DO NOTHING;
    END IF;
    RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION rental_private.queue_notification_delivery() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER notification_delivery_queue AFTER INSERT ON public.notifications
    FOR EACH ROW EXECUTE FUNCTION rental_private.queue_notification_delivery();

-- The Edge Function claims up to p_limit open deliveries: new ones, failed ones after a 2-minute pause (3 tries in
-- all), and ones stuck in 'sending' for 5 minutes. Each comes with what the sender needs and nothing else.
CREATE FUNCTION public.service_claim_deliveries(p_limit INTEGER DEFAULT 50)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_ids BIGINT[];
BEGIN
    PERFORM rental_private.require_service_role();
    SELECT array_agg(id) INTO v_ids FROM (
        SELECT id FROM public.notification_deliveries
        WHERE (status = 'pending')
           OR (status = 'failed' AND attempts < 3 AND claimed_at < NOW() - INTERVAL '2 minutes')
           OR (status = 'sending' AND claimed_at < NOW() - INTERVAL '5 minutes')
        ORDER BY created_at
        LIMIT least(greatest(coalesce(p_limit, 50), 1), 200)
        FOR UPDATE SKIP LOCKED) x;
    IF v_ids IS NULL THEN RETURN '[]'::JSONB; END IF;
    UPDATE public.notification_deliveries SET status = 'sending', attempts = attempts + 1, claimed_at = NOW()
        WHERE id = ANY (v_ids);
    RETURN (SELECT coalesce(jsonb_agg(jsonb_build_object(
            'id', d.id, 'channel', d.channel, 'notification_id', n.id, 'event', n.event, 'booking_id', n.booking_id,
            'role', CASE WHEN b.borrower_id = n.user_id THEN 'borrower' WHEN b.lender_id = n.user_id THEN 'renter'
                         WHEN b.id IS NOT NULL THEN 'admin' ELSE 'none' END,
            'item_title', i.title, 'display_name', pr.display_name,
            'tokens', CASE WHEN d.channel = 'push' THEN coalesce((SELECT jsonb_agg(t.token)
                FROM public.device_tokens t WHERE t.user_id = n.user_id), '[]'::JSONB) END,
            'email', CASE WHEN d.channel = 'email' THEN u.email END) ORDER BY d.id), '[]'::JSONB)
        FROM public.notification_deliveries d
        JOIN public.notifications n ON n.id = d.notification_id
        JOIN public.profiles pr ON pr.id = n.user_id
        LEFT JOIN auth.users u ON u.id = n.user_id
        LEFT JOIN public.bookings b ON b.id = n.booking_id
        LEFT JOIN public.items i ON i.id = b.item_id
        WHERE d.id = ANY (v_ids));
END;
$$;

-- Results: [{id, ok, error?, skipped?, invalid_tokens?}]. Invalid tokens are deleted. Returns rows changed.
CREATE FUNCTION public.service_finish_deliveries(p_results JSONB)
RETURNS INTEGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE r JSONB; v_count INTEGER := 0; v_n INTEGER;
BEGIN
    PERFORM rental_private.require_service_role();
    IF jsonb_typeof(p_results) IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    FOR r IN SELECT * FROM jsonb_array_elements(p_results) LOOP
        UPDATE public.notification_deliveries SET
            status = CASE WHEN (r ->> 'skipped')::BOOLEAN IS TRUE THEN 'skipped'
                          WHEN (r ->> 'ok')::BOOLEAN IS TRUE THEN 'sent' ELSE 'failed' END,
            sent_at = CASE WHEN (r ->> 'ok')::BOOLEAN IS TRUE THEN NOW() END,
            last_error = left(r ->> 'error', 500)
        WHERE id = (r ->> 'id')::BIGINT AND status = 'sending';
        GET DIAGNOSTICS v_n = ROW_COUNT;
        v_count := v_count + v_n;
        IF jsonb_typeof(r -> 'invalid_tokens') = 'array' THEN
            DELETE FROM public.device_tokens
                WHERE token IN (SELECT jsonb_array_elements_text(r -> 'invalid_tokens'));
        END IF;
    END LOOP;
    RETURN v_count;
END;
$$;
REVOKE ALL ON FUNCTION public.service_claim_deliveries(INTEGER), public.service_finish_deliveries(JSONB)
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.service_claim_deliveries(INTEGER), public.service_finish_deliveries(JSONB)
    TO service_role;

-- ---------------------------------------------------------------- 4. dispatcher
-- Reads a Vault secret by name; NULL when Vault or the secret is missing (standalone runner, unconfigured project).
CREATE FUNCTION rental_private.vault_secret(p_name TEXT)
RETURNS TEXT LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v TEXT;
BEGIN
    IF to_regclass('vault.decrypted_secrets') IS NULL THEN RETURN NULL; END IF;
    EXECUTE 'SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name = $1 LIMIT 1' INTO v USING p_name;
    RETURN nullif(btrim(v), '');
END;
$$;

-- Asks the Edge Function to send when work is waiting. Returns idle, no_pg_net, not_configured or requested.
CREATE FUNCTION rental_private.kick_notification_delivery()
RETURNS TEXT LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_url TEXT; v_secret TEXT;
BEGIN
    IF NOT EXISTS (SELECT 1 FROM public.notification_deliveries
        WHERE status = 'pending' OR (status = 'failed' AND attempts < 3)
           OR (status = 'sending' AND claimed_at < NOW() - INTERVAL '5 minutes')) THEN RETURN 'idle'; END IF;
    IF to_regprocedure('net.http_post(text,jsonb,jsonb,jsonb,integer)') IS NULL THEN RETURN 'no_pg_net'; END IF;
    v_url := rental_private.vault_secret('rental_functions_url');
    v_secret := rental_private.vault_secret('rental_cron_secret');
    IF v_url IS NULL OR v_secret IS NULL THEN RETURN 'not_configured'; END IF;
    EXECUTE 'SELECT net.http_post(url := $1, body := $2, headers := $3, timeout_milliseconds := 30000)'
        USING rtrim(v_url, '/') || '/deliver-notifications', '{}'::JSONB,
            jsonb_build_object('Content-Type', 'application/json', 'x-cron-secret', v_secret);
    RETURN 'requested';
END;
$$;
REVOKE ALL ON FUNCTION rental_private.vault_secret(TEXT), rental_private.kick_notification_delivery()
    FROM PUBLIC, anon, authenticated;

-- Admin view of the pipeline: counts for the last 24 hours, devices, and whether sending is set up.
CREATE FUNCTION public.admin_delivery_status()
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    RETURN jsonb_build_object(
        'pg_net', to_regprocedure('net.http_post(text,jsonb,jsonb,jsonb,integer)') IS NOT NULL,
        'vault_configured', rental_private.vault_secret('rental_functions_url') IS NOT NULL
            AND rental_private.vault_secret('rental_cron_secret') IS NOT NULL,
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
REVOKE ALL ON FUNCTION public.admin_delivery_status() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_delivery_status() TO authenticated;

-- Old delivery rows are removed after 30 days by the same job.
CREATE FUNCTION rental_private.run_notification_delivery()
RETURNS TEXT LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    DELETE FROM public.notification_deliveries WHERE created_at < NOW() - INTERVAL '30 days'
        AND status IN ('sent', 'skipped', 'failed');
    RETURN rental_private.kick_notification_delivery();
END;
$$;
REVOKE ALL ON FUNCTION rental_private.run_notification_delivery() FROM PUBLIC, anon, authenticated;

-- pg_cron every minute, with the same guard as the Phase 4 jobs; pg_net is enabled where it is available.
DO $do$
DECLARE v_cron_db TEXT := current_setting('cron.database_name', true);
BEGIN
    IF EXISTS (SELECT 1 FROM pg_catalog.pg_available_extensions WHERE name = 'pg_net') THEN
        CREATE EXTENSION IF NOT EXISTS pg_net WITH SCHEMA extensions;
    ELSE
        RAISE NOTICE 'pg_net is not available here: push and e-mail are queued but not sent.';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_available_extensions WHERE name = 'pg_cron') THEN
        RAISE NOTICE 'pg_cron is not available here: no delivery schedule.';
    ELSIF v_cron_db IS NULL OR v_cron_db <> current_database() THEN
        RAISE NOTICE 'pg_cron serves database %: delivery schedule not created here.', coalesce(v_cron_db, '(none)');
    ELSE
        CREATE EXTENSION IF NOT EXISTS pg_cron WITH SCHEMA pg_catalog;
        PERFORM cron.schedule('rental-deliver-notifications', '* * * * *',
            $job$SELECT rental_private.run_notification_delivery()$job$);
    END IF;
END
$do$;

-- ---------------------------------------------------------------- account deletion
-- A deleted account keeps no device or preference, and nothing more is sent to it.
CREATE FUNCTION rental_private.forget_devices_on_delete()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    DELETE FROM public.device_tokens WHERE user_id = NEW.id;
    DELETE FROM public.notification_preferences WHERE user_id = NEW.id;
    UPDATE public.notification_deliveries d SET status = 'skipped', last_error = 'account deleted'
        FROM public.notifications n
        WHERE n.id = d.notification_id AND n.user_id = NEW.id AND d.status IN ('pending', 'failed', 'sending');
    RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION rental_private.forget_devices_on_delete() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER profile_deleted_forget_devices AFTER UPDATE OF status ON public.profiles
    FOR EACH ROW WHEN (NEW.status = 'deleted' AND OLD.status IS DISTINCT FROM 'deleted')
    EXECUTE FUNCTION rental_private.forget_devices_on_delete();

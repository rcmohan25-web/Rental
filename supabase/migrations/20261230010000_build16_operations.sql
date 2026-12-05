-- Build 1.6 (Phase 9): operations on free tiers (no Supabase Pro).
--   1. The Release checks become a private function shared by the admin page (admin_release_status, unchanged
--      output) and a daily check without an admin: service_ops_status (service role only), called by the Edge
--      Function ops-check, which .github/workflows/ops-check.yml runs every morning. A "fail" makes the workflow
--      fail and open (or update) a GitHub issue: that is the alert.
--   2. Operational alerts in the same answer: failed scheduled jobs (job-failure alert), jobs that stopped running,
--      push and e-mail failures, eSewa payments to refund, payments waiting for an admin, open reports.
--   3. service_bucket_objects: lists the files of the private buckets for the encrypted bucket backup
--      (.github/workflows/backup-buckets.yml through the Edge Function backup-manifest).
-- Owner: Mohan (release and operations).

-- ---------------------------------------------------------------- 1. shared release checks
CREATE FUNCTION rental_private.release_checks()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
    v_checks JSONB := '[]'::JSONB;
    v_missing TEXT[]; v_list TEXT[]; v_count INTEGER; v_last TIMESTAMPTZ; v_jobs INTEGER;
    v_required CONSTANT TEXT[] := ARRAY['commission_rate', 'deposit_rate', 'min_deposit_amount', 'late_fee_multiplier',
        'return_grace_hours', 'legal_action_period_days', 'request_expiry_hours', 'min_declared_value',
        'auto_approve_orders', 'id_photo_retention_days'];
    v_vault BOOLEAN := FALSE; v_min TEXT;
BEGIN

    SELECT array_agg(k ORDER BY k) INTO v_missing FROM unnest(v_required) k
        WHERE NOT EXISTS (SELECT 1 FROM public.app_settings s WHERE s.key = k);
    v_checks := v_checks || jsonb_build_object('key', 'settings', 'label', 'Platform settings complete',
        'level', CASE WHEN v_missing IS NULL THEN 'ok' ELSE 'fail' END,
        'detail', CASE WHEN v_missing IS NULL THEN 'All ' || array_length(v_required, 1) || ' settings are set.'
            ELSE 'Missing: ' || array_to_string(v_missing, ', ') END);

    SELECT array_agg(a ORDER BY a) INTO v_missing FROM unnest(ARRAY['general', 'borrower', 'renter']) a
        WHERE NOT EXISTS (SELECT 1 FROM public.terms_documents t WHERE t.audience = a AND t.is_active);
    v_checks := v_checks || jsonb_build_object('key', 'terms_active', 'label', 'Active terms for all three audiences',
        'level', CASE WHEN v_missing IS NULL THEN 'ok' ELSE 'fail' END,
        'detail', CASE WHEN v_missing IS NULL THEN 'General, borrower and renter terms are published.'
            ELSE 'No active terms for: ' || array_to_string(v_missing, ', ') END);

    SELECT array_agg(t.audience ORDER BY t.audience) INTO v_list FROM public.terms_documents t
        WHERE t.is_active AND t.reviewed_at IS NULL;
    v_checks := v_checks || jsonb_build_object('key', 'terms_reviewed', 'label', 'Terms reviewed by Sapati legal',
        'level', CASE WHEN v_list IS NULL AND EXISTS (SELECT 1 FROM public.terms_documents WHERE is_active)
                      THEN 'ok' ELSE 'warn' END,
        'detail', CASE WHEN NOT EXISTS (SELECT 1 FROM public.terms_documents WHERE is_active) THEN 'No active terms yet.'
                       WHEN v_list IS NULL THEN 'Every active version has a recorded review.'
            ELSE 'Not reviewed yet: ' || array_to_string(v_list, ', ')
                || '. Fine for the prototype; required before real users.' END);

    SELECT count(*) INTO v_count FROM public.profiles WHERE role = 'admin' AND status = 'active';
    v_checks := v_checks || jsonb_build_object('key', 'admins', 'label', 'Admin accounts',
        'level', CASE WHEN v_count BETWEEN 1 AND 3 THEN 'ok' WHEN v_count = 0 THEN 'fail' ELSE 'warn' END,
        'detail', v_count || ' active admin account(s). The plan expects one or two.');

    SELECT array_agg(id ORDER BY id) INTO v_list FROM storage.buckets
        WHERE (id IN ('kyc', 'handover', 'payment-proof') AND public)
           OR (id = 'item-photos' AND NOT public);
    SELECT array_agg(b ORDER BY b) INTO v_missing FROM unnest(ARRAY['item-photos', 'kyc', 'handover', 'payment-proof']) b
        WHERE NOT EXISTS (SELECT 1 FROM storage.buckets s WHERE s.id = b);
    v_checks := v_checks || jsonb_build_object('key', 'buckets', 'label', 'Storage buckets',
        'level', CASE WHEN v_list IS NULL AND v_missing IS NULL THEN 'ok' ELSE 'fail' END,
        'detail', CASE WHEN v_list IS NULL AND v_missing IS NULL
            THEN 'Item photos are public; ID, handover and payment proof buckets are private.'
            ELSE concat_ws('. ', 'Wrong visibility: ' || array_to_string(v_list, ', '),
                'Missing: ' || array_to_string(v_missing, ', ')) END);

    SELECT array_agg(c.relname::TEXT ORDER BY c.relname) INTO v_list FROM pg_catalog.pg_class c
        JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
        WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p') AND NOT c.relrowsecurity;
    v_checks := v_checks || jsonb_build_object('key', 'rls', 'label', 'Row level security on every table',
        'level', CASE WHEN v_list IS NULL THEN 'ok' ELSE 'fail' END,
        'detail', CASE WHEN v_list IS NULL THEN 'Enabled on every table in public.'
            ELSE 'Disabled on: ' || array_to_string(v_list, ', ') END);

    SELECT array_agg(p.oid::regprocedure::TEXT ORDER BY p.oid::regprocedure::TEXT) INTO v_list FROM pg_catalog.pg_proc p
        JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname IN ('public', 'rental_private') AND p.prosecdef
          AND NOT EXISTS (SELECT 1 FROM unnest(coalesce(p.proconfig, '{}'::TEXT[])) c WHERE c LIKE 'search_path=%');
    v_checks := v_checks || jsonb_build_object('key', 'definer_path', 'label', 'Security-definer functions pin search_path',
        'level', CASE WHEN v_list IS NULL THEN 'ok' ELSE 'fail' END,
        'detail', CASE WHEN v_list IS NULL THEN 'Every security-definer function has a fixed search_path.'
            ELSE 'Missing on: ' || array_to_string(v_list, ', ') END);

    SELECT array_agg(p.oid::regprocedure::TEXT ORDER BY p.oid::regprocedure::TEXT) INTO v_list FROM pg_catalog.pg_proc p
        JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public' AND has_function_privilege('anon', p.oid, 'EXECUTE')
          AND NOT EXISTS (SELECT 1 FROM pg_catalog.pg_depend d WHERE d.classid = 'pg_catalog.pg_proc'::regclass
                          AND d.objid = p.oid AND d.deptype = 'e')
          AND p.oid::regprocedure::TEXT <> ALL (rental_private.anon_allowed_functions());
    v_checks := v_checks || jsonb_build_object('key', 'anon_surface', 'label', 'Signed-out access is minimal',
        'level', CASE WHEN v_list IS NULL THEN 'ok' ELSE 'fail' END,
        'detail', CASE WHEN v_list IS NULL THEN 'Signed-out users can call only item_is_public and get_app_status.'
            ELSE 'Also callable without signing in: ' || array_to_string(v_list, ', ') END);

    IF to_regclass('cron.job') IS NOT NULL THEN
        EXECUTE 'SELECT count(*) FROM cron.job WHERE jobname LIKE ''rental-%'' AND active' INTO v_jobs;
    END IF;
    SELECT max(finished_at) INTO v_last FROM rental_private.job_runs WHERE error IS NULL;
    v_checks := v_checks || jsonb_build_object('key', 'jobs', 'label', 'Scheduled jobs',
        'level', CASE WHEN coalesce(v_jobs, 0) >= 4 AND v_last > NOW() - INTERVAL '2 hours' THEN 'ok'
                      WHEN coalesce(v_jobs, 0) >= 4 THEN 'warn' ELSE 'warn' END,
        'detail', CASE WHEN v_jobs IS NULL THEN 'pg_cron is not available here: use "Run checks now".'
                       ELSE v_jobs || ' of 4 schedules active.' END
            || CASE WHEN v_last IS NULL THEN ' No successful run yet.'
                    ELSE ' Last successful run: ' || to_char(v_last AT TIME ZONE 'Asia/Kathmandu', 'YYYY-MM-DD HH24:MI')
                         || ' (Kathmandu).' END);

    IF to_regclass('vault.decrypted_secrets') IS NOT NULL THEN
        EXECUTE 'SELECT EXISTS (SELECT 1 FROM vault.decrypted_secrets WHERE name = $1)' INTO v_vault
            USING 'rental_handover_code_secret';
    END IF;
    v_checks := v_checks || jsonb_build_object('key', 'code_secret', 'label', 'Handover code secret in Vault',
        'level', CASE WHEN v_vault AND NOT EXISTS (SELECT 1 FROM rental_private.handover_code_secret) THEN 'ok'
                      ELSE 'warn' END,
        'detail', CASE WHEN v_vault AND NOT EXISTS (SELECT 1 FROM rental_private.handover_code_secret)
                       THEN 'Stored encrypted in Supabase Vault.'
                       WHEN v_vault THEN 'In Vault, but a plain copy is still in rental_private.'
                       ELSE 'Vault not available: the secret is in a private table (no client access).' END);

    SELECT value #>> '{}' INTO v_min FROM public.app_settings WHERE key = 'min_app_version';
    v_checks := v_checks || jsonb_build_object('key', 'app_version', 'label', 'Minimum app version',
        'level', CASE WHEN v_min IS NULL THEN 'warn' ELSE 'ok' END,
        'detail', CASE WHEN v_min IS NULL THEN 'Not set: old app versions are never asked to update.'
                       ELSE 'Apps older than ' || v_min || ' are asked to update.' END);

    RETURN jsonb_build_object(
        'generated_at', NOW(),
        'checks', v_checks,
        'terms', coalesce((SELECT jsonb_agg(jsonb_build_object('id', t.id, 'audience', t.audience, 'version', t.version,
                'published_at', t.published_at, 'reviewed_at', t.reviewed_at, 'review_note', t.review_note,
                'reviewed_by_name', p.display_name) ORDER BY t.audience)
            FROM public.terms_documents t LEFT JOIN public.profiles p ON p.id = t.reviewed_by
            WHERE t.is_active), '[]'::JSONB),
        'app', public.get_app_status());
END;
$function$;
REVOKE ALL ON FUNCTION rental_private.release_checks() FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.admin_release_status()
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    RETURN rental_private.release_checks();
END;
$$;

-- ---------------------------------------------------------------- 2. operations status (daily alert)
CREATE FUNCTION rental_private.ops_alerts()
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_alerts JSONB := '[]'::JSONB; v_n INTEGER; v_list TEXT;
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
    RETURN v_alerts;
END;
$$;
REVOKE ALL ON FUNCTION rental_private.ops_alerts() FROM PUBLIC, anon, authenticated;

-- No personal data: counts, check names and job names only.
CREATE FUNCTION public.service_ops_status()
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_release JSONB; v_alerts JSONB; v_level TEXT;
BEGIN
    PERFORM rental_private.require_service_role();
    v_release := rental_private.release_checks();
    v_alerts := rental_private.ops_alerts();
    v_level := CASE
        WHEN EXISTS (SELECT 1 FROM jsonb_array_elements(v_release -> 'checks') c WHERE c ->> 'level' = 'fail')
          OR EXISTS (SELECT 1 FROM jsonb_array_elements(v_alerts) a WHERE a ->> 'level' = 'fail') THEN 'fail'
        WHEN EXISTS (SELECT 1 FROM jsonb_array_elements(v_release -> 'checks') c WHERE c ->> 'level' = 'warn')
          OR jsonb_array_length(v_alerts) > 0 THEN 'warn'
        ELSE 'ok' END;
    RETURN jsonb_build_object('generated_at', NOW(), 'level', v_level,
        'checks', v_release -> 'checks',
        'alerts', v_alerts,
        'app', v_release -> 'app');
END;
$$;

-- ---------------------------------------------------------------- 3. bucket backup manifest
-- Files of one private bucket, oldest first, for the encrypted backup. Service role only.
CREATE FUNCTION public.service_bucket_objects(p_bucket TEXT, p_after TEXT DEFAULT NULL, p_limit INTEGER DEFAULT 500)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    PERFORM rental_private.require_service_role();
    IF p_bucket IS NULL OR p_bucket NOT IN ('kyc', 'handover', 'payment-proof') THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    RETURN (SELECT coalesce(jsonb_agg(jsonb_build_object('name', o.name) ORDER BY o.name), '[]'::JSONB) FROM (
        SELECT name FROM storage.objects WHERE bucket_id = p_bucket AND (p_after IS NULL OR name > p_after)
        ORDER BY name LIMIT least(greatest(coalesce(p_limit, 500), 1), 1000)) o);
END;
$$;
REVOKE ALL ON FUNCTION public.service_ops_status(), public.service_bucket_objects(TEXT, TEXT, INTEGER)
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.service_ops_status(), public.service_bucket_objects(TEXT, TEXT, INTEGER)
    TO service_role;

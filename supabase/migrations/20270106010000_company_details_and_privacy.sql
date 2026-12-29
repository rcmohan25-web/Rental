-- Company details, support contact and the privacy policy, readable by everyone.
-- 1. Company details are settings with a text value. None is filled in here: they come from the registration papers.
-- 2. The privacy policy is a fourth kind of terms document, so versions, the archive and the recorded legal review work as
--    for the terms. Nobody ticks it and it is never part of a booking (booking_terms keeps its three audiences).
-- 3. get_legal_info() returns both, also before sign-in, because the policy must be readable before someone signs up.
-- 4. Release checks reports what is still missing.

-- ---------------------------------------------------------------- 1. settings
CREATE FUNCTION rental_private.company_setting_keys()
RETURNS TEXT[] LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
    SELECT ARRAY['company_name', 'company_registration_number', 'company_pan', 'company_listing_number',
        'company_address', 'company_contact_person', 'support_email', 'support_phone'];
$$;
REVOKE ALL ON FUNCTION rental_private.company_setting_keys() FROM PUBLIC, anon, authenticated;

-- SECURITY DEFINER now, so that every role that may write settings can use the private helper.
CREATE OR REPLACE FUNCTION public.validate_setting()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_number NUMERIC; v_text TEXT;
BEGIN
    IF NEW.key NOT IN ('commission_rate', 'deposit_rate', 'min_deposit_amount', 'late_fee_multiplier',
        'return_grace_hours', 'legal_action_period_days', 'request_expiry_hours',
        'min_declared_value', 'auto_approve_orders', 'id_photo_retention_days',
        'min_app_version', 'service_notice', 'phone_required', 'gateway_payments', 'payment_hold_minutes',
        'delivery_address_required', 'admin_two_step_required')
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
            OR (NEW.key = 'payment_hold_minutes' AND (v_number < 5 OR v_number > 1440))
            THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
        IF NEW.key IN ('commission_rate', 'deposit_rate') AND v_number <> round(v_number, 4)
            THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
        IF NEW.key IN ('min_deposit_amount', 'min_declared_value', 'id_photo_retention_days', 'payment_hold_minutes')
            AND v_number <> trunc(v_number) THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    END IF;
    RETURN NEW;
END;
$$;

-- ---------------------------------------------------------------- 2. privacy policy
ALTER TABLE public.terms_documents DROP CONSTRAINT terms_documents_audience_check;
ALTER TABLE public.terms_documents ADD CONSTRAINT terms_documents_audience_check
    CHECK (audience IN ('general', 'borrower', 'renter', 'privacy'));

CREATE OR REPLACE FUNCTION public.admin_publish_terms(p_audience TEXT,p_body TEXT)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_id UUID; v_version TEXT; v_old UUID;
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    IF p_audience IS NULL OR p_audience NOT IN ('general','borrower','renter','privacy')
        OR coalesce(length(btrim(p_body)),0)=0 THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    PERFORM pg_catalog.pg_advisory_xact_lock(624002);
    SELECT (coalesce(max(version::NUMERIC),0)+1)::TEXT INTO v_version FROM public.terms_documents
        WHERE (audience=p_audience OR title=p_audience || ' terms') AND version ~ '^[0-9]+$';
    SELECT id INTO v_old FROM public.terms_documents WHERE audience=p_audience AND is_active FOR UPDATE;
    UPDATE public.terms_documents SET is_active=FALSE,status='archived',archived_at=NOW() WHERE id=v_old;
    INSERT INTO public.terms_documents(title,version,content,status,audience,is_active,published_at)
        VALUES(CASE p_audience WHEN 'privacy' THEN 'privacy policy' ELSE p_audience || ' terms' END,v_version,p_body,'published',p_audience,TRUE,NOW()) RETURNING id INTO v_id;
    INSERT INTO public.audit_log(actor_id,action,target_id,before_value,after_value)
        VALUES(auth.uid(),'publish_terms',p_audience,jsonb_build_object('id',v_old),jsonb_build_object('id',v_id));
    RETURN jsonb_build_object('id',v_id,'version',v_version,'audience',p_audience);
END;
$$;

-- ---------------------------------------------------------------- 3. public read
-- Public on purpose (also anon). Returns only what Sapati publishes: null for a detail that is not filled in, and
-- privacy = null while no policy is published. "reviewed" lets the app label a text no lawyer has approved.
CREATE FUNCTION public.get_legal_info()
RETURNS JSONB LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
    SELECT jsonb_build_object(
        'company', (SELECT jsonb_object_agg(k, (SELECT nullif(s.value #>> '{}', '')
                FROM public.app_settings s WHERE s.key = k))
            FROM unnest(rental_private.company_setting_keys()) k),
        'privacy', (SELECT jsonb_build_object('version', t.version, 'content', t.content,
                'published_at', t.published_at, 'reviewed', t.reviewed_at IS NOT NULL)
            FROM public.terms_documents t
            WHERE t.audience = 'privacy' AND t.is_active AND t.status = 'published'));
$$;
REVOKE ALL ON FUNCTION public.get_legal_info() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_legal_info() TO anon, authenticated;

CREATE OR REPLACE FUNCTION rental_private.anon_allowed_functions()
RETURNS TEXT[] LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
    SELECT ARRAY['public.item_is_public(uuid)', 'public.get_app_status()', 'public.get_legal_info()'];
$$;

-- ---------------------------------------------------------------- 4. release checks
CREATE OR REPLACE FUNCTION rental_private.release_checks()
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

    v_checks := v_checks || jsonb_build_object('key', 'privacy_policy', 'label', 'Privacy policy published',
        'level', CASE WHEN EXISTS (SELECT 1 FROM public.terms_documents WHERE audience = 'privacy' AND is_active)
                      THEN 'ok' ELSE 'warn' END,
        'detail', CASE WHEN EXISTS (SELECT 1 FROM public.terms_documents WHERE audience = 'privacy' AND is_active)
                       THEN 'Shown at sign-up and in Profile. The line above says whether it was reviewed.'
                       ELSE 'Not published: the app shows only a short summary. Publish it under Terms.' END);

    SELECT array_agg(k ORDER BY k) INTO v_missing FROM unnest(rental_private.company_setting_keys()) k
        WHERE NOT EXISTS (SELECT 1 FROM public.app_settings s WHERE s.key = k AND s.value <> '""'::JSONB);
    v_checks := v_checks || jsonb_build_object('key', 'company_details', 'label', 'Company details shown to users',
        'level', CASE WHEN v_missing IS NULL THEN 'ok' ELSE 'warn' END,
        'detail', CASE WHEN v_missing IS NULL THEN 'Every company detail is filled in.'
            ELSE 'Not filled in: ' || replace(array_to_string(v_missing, ', '), '_', ' ')
                || '. Required before real users.' END);

    SELECT count(*) INTO v_count FROM public.profiles WHERE role = 'admin' AND status = 'active';
    v_checks := v_checks || jsonb_build_object('key', 'admins', 'label', 'Admin accounts',
        'level', CASE WHEN v_count BETWEEN 1 AND 3 THEN 'ok' WHEN v_count = 0 THEN 'fail' ELSE 'warn' END,
        'detail', v_count || ' active admin account(s). The plan expects one or two.');

    -- A count, no names: the daily operations check prints these details in the workflow log.
    SELECT count(*) INTO v_count FROM public.profiles p
        WHERE p.role = 'admin' AND p.status = 'active'
          AND NOT EXISTS (SELECT 1 FROM auth.mfa_factors f WHERE f.user_id = p.id AND f.status::TEXT = 'verified');
    v_checks := v_checks || jsonb_build_object('key', 'admin_two_step', 'label', 'Two-step sign-in for admins',
        'level', CASE WHEN rental_private.admin_two_step_required() AND v_count = 0 THEN 'ok' ELSE 'warn' END,
        'detail', concat_ws(' ',
            CASE WHEN rental_private.admin_two_step_required() THEN 'Required for every admin.'
                 ELSE 'Not required yet: turn it on in Settings.' END,
            CASE WHEN v_count = 0 THEN 'Every admin has set it up.'
                 ELSE v_count || ' admin account(s) have not set it up.' END));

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
        'detail', CASE WHEN v_list IS NULL THEN 'Signed-out users can call only item_is_public, get_app_status and get_legal_info.'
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

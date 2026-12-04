-- Build 0.8 (Phase 5: release). Additive: earlier migrations are not edited.
-- 1. Handover code secret moved into Supabase Vault when Vault is available (the contract, section 8). The same
--    secret is copied, so codes already issued stay valid. Without Vault (plain PostgreSQL, the standalone test
--    runner) the secret stays in rental_private.handover_code_secret exactly as before.
-- 2. Two release settings: min_app_version (text "1.2.3") and service_notice (text, at most 280 characters, "" = none),
--    read by everyone (also before sign-in) through get_app_status().
-- 3. get_my_terms_acceptances: a user re-reads the exact terms versions they accepted (plan section 4.2), for the
--    "My accepted terms" screen and its PDF.
-- 4. Legal sign-off of terms: terms_documents.reviewed_by, reviewed_at, review_note and admin_record_terms_review.
--    Recording a review never changes the text (guard_terms_document still forbids that).
-- 5. admin_release_status: the go-live checklist shown in the admin panel (settings, terms, admins, buckets, RLS,
--    function hardening, anon surface, scheduled jobs, Vault, app version).

-- ---------------------------------------------------------------- 1. handover code secret in Vault
CREATE OR REPLACE FUNCTION rental_private.handover_secret()
RETURNS BYTEA LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_secret BYTEA;
BEGIN
    IF to_regclass('vault.decrypted_secrets') IS NOT NULL THEN
        EXECUTE 'SELECT decode(decrypted_secret, ''hex'') FROM vault.decrypted_secrets WHERE name = $1 LIMIT 1'
            INTO v_secret USING 'rental_handover_code_secret';
    END IF;
    IF v_secret IS NULL THEN
        SELECT s.secret INTO v_secret FROM rental_private.handover_code_secret s;
    END IF;
    IF v_secret IS NULL THEN RAISE EXCEPTION 'CODE_SECRET_MISSING'; END IF;
    RETURN v_secret;
END;
$$;
REVOKE ALL ON FUNCTION rental_private.handover_secret() FROM PUBLIC, anon, authenticated;

-- Same signatures and results as Build 0.5; only where the secret comes from changes. CREATE OR REPLACE keeps the
-- existing (absent) grants.
CREATE OR REPLACE FUNCTION rental_private.derive_handover_code(p_booking UUID, p_nonce TEXT)
RETURNS TEXT LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_mac BYTEA; v_num BIGINT;
BEGIN
    v_mac := extensions.hmac(convert_to(p_booking::TEXT || ':' || p_nonce, 'UTF8'),
        rental_private.handover_secret(), 'sha256');
    v_num := (get_byte(v_mac, 0)::BIGINT << 24) + (get_byte(v_mac, 1)::BIGINT << 16)
        + (get_byte(v_mac, 2)::BIGINT << 8) + get_byte(v_mac, 3)::BIGINT;
    RETURN lpad((v_num % 1000000)::TEXT, 6, '0');
END;
$$;

CREATE OR REPLACE FUNCTION rental_private.handover_code_hash(p_booking UUID, p_nonce TEXT, p_code TEXT)
RETURNS TEXT LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    RETURN encode(extensions.hmac(convert_to('verify:' || p_booking::TEXT || ':' || p_nonce || ':' || p_code, 'UTF8'),
        rental_private.handover_secret(), 'sha256'), 'hex');
END;
$$;

-- Copy the existing secret into Vault (Supabase), check it reads back identically, then remove the plain copy.
DO $vault$
DECLARE v_plain BYTEA; v_back BYTEA;
BEGIN
    IF to_regprocedure('vault.create_secret(text,text,text)') IS NULL
        OR to_regclass('vault.decrypted_secrets') IS NULL THEN
        RAISE NOTICE 'Supabase Vault is not available here: the handover code secret stays in rental_private.';
        RETURN;
    END IF;
    SELECT secret INTO v_plain FROM rental_private.handover_code_secret;
    EXECUTE 'SELECT decode(decrypted_secret, ''hex'') FROM vault.decrypted_secrets WHERE name = $1 LIMIT 1'
        INTO v_back USING 'rental_handover_code_secret';
    IF v_back IS NULL AND v_plain IS NOT NULL THEN
        EXECUTE 'SELECT vault.create_secret($1, $2, $3)' USING encode(v_plain, 'hex'),
            'rental_handover_code_secret', 'HMAC key of the Rental handover codes (moved from rental_private in Build 0.8)';
        EXECUTE 'SELECT decode(decrypted_secret, ''hex'') FROM vault.decrypted_secrets WHERE name = $1 LIMIT 1'
            INTO v_back USING 'rental_handover_code_secret';
    END IF;
    IF v_plain IS NOT NULL AND v_back = v_plain THEN
        DELETE FROM rental_private.handover_code_secret;
        RAISE NOTICE 'Handover code secret moved to Vault.';
    ELSIF v_plain IS NOT NULL THEN
        RAISE NOTICE 'Vault holds a different handover secret; the plain copy is kept and still used as fallback only.';
    END IF;
END;
$vault$;

-- ---------------------------------------------------------------- 2. release settings
-- Same rules as Build 0.7 plus the two text keys.
CREATE OR REPLACE FUNCTION public.validate_setting()
RETURNS TRIGGER LANGUAGE plpgsql SET search_path = '' AS $$
DECLARE v_number NUMERIC; v_text TEXT;
BEGIN
    IF NEW.key NOT IN ('commission_rate', 'deposit_rate', 'min_deposit_amount', 'late_fee_multiplier',
        'return_grace_hours', 'legal_action_period_days', 'request_expiry_hours',
        'min_declared_value', 'auto_approve_orders', 'id_photo_retention_days',
        'min_app_version', 'service_notice') THEN RAISE EXCEPTION 'INVALID_KEY'; END IF;
    IF NEW.key IN ('min_app_version', 'service_notice') THEN
        IF jsonb_typeof(NEW.value) <> 'string' THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
        v_text := NEW.value #>> '{}';
        IF NEW.key = 'min_app_version' AND v_text !~ '^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$'
            THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
        IF NEW.key = 'service_notice' AND (length(v_text) > 280 OR v_text <> btrim(v_text))
            THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    ELSIF NEW.key = 'auto_approve_orders' THEN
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

-- Public on purpose (also anon): the app checks it on the splash screen before anyone signs in. Returns only these
-- two values, null when unset.
CREATE FUNCTION public.get_app_status()
RETURNS JSONB LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
    SELECT jsonb_build_object(
        'min_app_version', (SELECT value #>> '{}' FROM public.app_settings WHERE key = 'min_app_version'),
        'service_notice', nullif((SELECT value #>> '{}' FROM public.app_settings WHERE key = 'service_notice'), ''));
$$;
REVOKE ALL ON FUNCTION public.get_app_status() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_app_status() TO anon, authenticated;

-- ---------------------------------------------------------------- 3. my accepted terms
CREATE FUNCTION public.get_my_terms_acceptances(p_booking_id UUID DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_uid UUID := auth.uid();
BEGIN
    IF v_uid IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    IF p_booking_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.bookings b WHERE b.id = p_booking_id
        AND (b.borrower_id = v_uid OR b.lender_id = v_uid)) THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    RETURN coalesce((
        SELECT jsonb_agg(s.entry ORDER BY (s.entry ->> 'accepted_at') DESC, s.entry ->> 'acceptance_id')
        FROM (
            SELECT jsonb_build_object(
                'acceptance_id', a.id,
                'booking_id', a.booking_id,
                'item_title', coalesce(i.title, 'Item'),
                'start_date', b.start_date,
                'end_date', b.end_date,
                'role', a.role,
                'accepted_at', a.accepted_at,
                'app_version', a.app_version,
                'terms', jsonb_build_object(
                    'id', t.id, 'audience', t.audience, 'title', t.title, 'version', a.accepted_version,
                    'content', t.content, 'status', t.status, 'created_at', t.created_at,
                    'published_at', t.published_at, 'archived', t.archived_at IS NOT NULL)) AS entry
            FROM public.terms_acceptances a
            JOIN public.bookings b ON b.id = a.booking_id
            JOIN public.terms_documents t ON t.id = a.terms_document_id
            LEFT JOIN public.items i ON i.id = b.item_id
            WHERE a.user_id = v_uid AND (p_booking_id IS NULL OR a.booking_id = p_booking_id)
        ) s), '[]'::JSONB);
END;
$$;
REVOKE ALL ON FUNCTION public.get_my_terms_acceptances(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_my_terms_acceptances(UUID) TO authenticated;

-- ---------------------------------------------------------------- 4. legal sign-off of terms
ALTER TABLE public.terms_documents
    ADD COLUMN reviewed_by UUID REFERENCES public.profiles(id),
    ADD COLUMN reviewed_at TIMESTAMPTZ,
    ADD COLUMN review_note TEXT CHECK (review_note IS NULL OR length(review_note) <= 500),
    ADD CONSTRAINT terms_review_complete CHECK ((reviewed_by IS NULL) = (reviewed_at IS NULL));

CREATE FUNCTION public.admin_record_terms_review(p_terms_id UUID, p_note TEXT)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE t public.terms_documents; v_note TEXT := btrim(coalesce(p_note, ''));
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    IF v_note = '' THEN RAISE EXCEPTION 'NOTE_REQUIRED'; END IF;
    IF length(v_note) > 500 THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    SELECT * INTO t FROM public.terms_documents WHERE id = p_terms_id FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'NOT_FOUND'; END IF;
    IF t.status <> 'published' OR NOT t.is_active THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    UPDATE public.terms_documents SET reviewed_by = auth.uid(), reviewed_at = NOW(), review_note = v_note
        WHERE id = t.id;
    INSERT INTO public.audit_log(actor_id, action, target_id, before_value, after_value)
        VALUES (auth.uid(), 'record_terms_review', t.id::TEXT,
            jsonb_build_object('reviewed_at', t.reviewed_at, 'review_note', t.review_note),
            jsonb_build_object('audience', t.audience, 'version', t.version, 'review_note', v_note));
    RETURN jsonb_build_object('id', t.id, 'audience', t.audience, 'version', t.version, 'reviewed', TRUE);
END;
$$;
REVOKE ALL ON FUNCTION public.admin_record_terms_review(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_record_terms_review(UUID, TEXT) TO authenticated;

-- ---------------------------------------------------------------- 5. go-live checklist
-- Functions anon may run on purpose. Anything else executable by anon in public is reported.
CREATE FUNCTION rental_private.anon_allowed_functions()
RETURNS TEXT[] LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
    SELECT ARRAY['public.item_is_public(uuid)', 'public.get_app_status()'];
$$;
REVOKE ALL ON FUNCTION rental_private.anon_allowed_functions() FROM PUBLIC, anon, authenticated;

CREATE FUNCTION public.admin_release_status()
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE
    v_checks JSONB := '[]'::JSONB;
    v_missing TEXT[]; v_list TEXT[]; v_count INTEGER; v_last TIMESTAMPTZ; v_jobs INTEGER;
    v_required CONSTANT TEXT[] := ARRAY['commission_rate', 'deposit_rate', 'min_deposit_amount', 'late_fee_multiplier',
        'return_grace_hours', 'legal_action_period_days', 'request_expiry_hours', 'min_declared_value',
        'auto_approve_orders', 'id_photo_retention_days'];
    v_vault BOOLEAN := FALSE; v_min TEXT;
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;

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
$$;
REVOKE ALL ON FUNCTION public.admin_release_status() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_release_status() TO authenticated;

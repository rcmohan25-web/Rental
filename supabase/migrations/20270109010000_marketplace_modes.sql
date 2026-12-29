-- Marketplace mode, contract v2.13. Two modes: Managed Rental (requests, payment, deposit, handover, settlement) and
-- Peer-to-Peer (two people talk about a listing). One mode is active for everyone. A switch changes new requests only:
-- every booking stores the mode and the configuration version it began with, and functions that act on an existing
-- booking never read the current mode. Decisions: docs/adr/ADR-001 to 003. Conversations follow in a later migration, so
-- Peer-to-Peer stays unreachable until its terms are published.
-- Owner = lends (`lender_id`, old stored word `renter`), Renter = takes (`borrower_id`): docs/adr/ADR-007.

-- ---------------------------------------------------------------- the configuration: exactly one row
CREATE TABLE public.marketplace_config (
    id SMALLINT PRIMARY KEY DEFAULT 1 CHECK (id = 1),
    active_mode TEXT NOT NULL CHECK (active_mode IN ('managed_rental', 'peer_to_peer')),
    version BIGINT NOT NULL CHECK (version >= 1),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by UUID REFERENCES public.profiles(id)
);
INSERT INTO public.marketplace_config(active_mode, version) VALUES ('managed_rental', 1);

-- An extra permission for a few admins. Given and taken in SQL only, like the admin role itself.
CREATE TABLE public.admin_permissions (
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    permission TEXT NOT NULL CHECK (permission IN ('marketplace_mode')),
    granted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (user_id, permission)
);
INSERT INTO public.admin_permissions(user_id, permission)
    SELECT id, 'marketplace_mode' FROM public.profiles WHERE role = 'admin' AND status = 'active';

-- No client reads or writes either table: the functions below do.
ALTER TABLE public.marketplace_config ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.admin_permissions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.marketplace_config, public.admin_permissions FROM PUBLIC, anon, authenticated;

-- The history of switches is part of the audit log.
CREATE INDEX audit_log_marketplace_mode ON public.audit_log(id) WHERE action = 'set_marketplace_mode';

-- ---------------------------------------------------------------- the mode of every booking
-- Bookings made before this migration were Managed Rental, version 1.
ALTER TABLE public.bookings
    ADD COLUMN marketplace_mode TEXT NOT NULL DEFAULT 'managed_rental'
        CHECK (marketplace_mode IN ('managed_rental', 'peer_to_peer')),
    ADD COLUMN marketplace_config_version BIGINT NOT NULL DEFAULT 1 CHECK (marketplace_config_version >= 1);

-- For everything new that belongs to one mode. The shared lock lasts to the end of the transaction. A switch takes the
-- same lock exclusively, so it waits for work in progress and nobody sees half a switch. The row is read in a statement
-- after the lock, so it shows what a finished switch wrote.
CREATE FUNCTION rental_private.require_marketplace_mode(p_mode TEXT)
RETURNS BIGINT LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE c public.marketplace_config;
BEGIN
    PERFORM pg_catalog.pg_advisory_xact_lock_shared(624003);
    SELECT * INTO c FROM public.marketplace_config WHERE id = 1;
    IF NOT FOUND THEN RAISE EXCEPTION 'SETTING_UNAVAILABLE'; END IF;
    IF c.active_mode <> p_mode THEN RAISE EXCEPTION 'MODE_NOT_ACTIVE'; END IF;
    RETURN c.version;
END;
$$;

-- A booking is always Managed Rental. The server writes both columns, whatever the insert says, and nothing changes them.
CREATE FUNCTION public.guard_booking_marketplace_mode()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        NEW.marketplace_config_version := rental_private.require_marketplace_mode('managed_rental');
        NEW.marketplace_mode := 'managed_rental';
    ELSIF NEW.marketplace_mode IS DISTINCT FROM OLD.marketplace_mode
        OR NEW.marketplace_config_version IS DISTINCT FROM OLD.marketplace_config_version THEN
        RAISE EXCEPTION 'SNAPSHOT_IMMUTABLE';
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER bookings_guard_marketplace_mode BEFORE INSERT OR UPDATE ON public.bookings
    FOR EACH ROW EXECUTE FUNCTION public.guard_booking_marketplace_mode();

-- Same signature. New: the mode is checked first, so the app gets MODE_NOT_ACTIVE and not a reason about the item. A repeated
-- call with the same key returns the first booking before any check, also after a switch.
CREATE OR REPLACE FUNCTION public.create_booking_request(p_item_id UUID, p_start_date DATE, p_end_date DATE,
    p_idempotency_key UUID DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_result JSONB;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    IF p_idempotency_key IS NOT NULL THEN
        PERFORM pg_catalog.pg_advisory_xact_lock(hashtextextended(auth.uid()::TEXT || p_idempotency_key::TEXT, 0));
        SELECT result INTO v_result FROM public.idempotency_keys
            WHERE user_id = auth.uid() AND operation = 'create_booking_request' AND key = p_idempotency_key;
        IF FOUND THEN RETURN v_result; END IF;
    END IF;
    PERFORM rental_private.require_marketplace_mode('managed_rental');
    -- Open-ended block: an overdue handed-over item or an item in dispute is not available.
    IF EXISTS (SELECT 1 FROM public.bookings WHERE item_id = p_item_id
        AND (status = 'disputed' OR (status = 'handed_over' AND is_overdue))) THEN
        RAISE EXCEPTION 'DATES_TAKEN';
    END IF;
    v_result := rental_private.create_booking_request(p_item_id, p_start_date, p_end_date);
    IF p_idempotency_key IS NOT NULL THEN
        INSERT INTO public.idempotency_keys(user_id, operation, key, result)
            VALUES (auth.uid(), 'create_booking_request', p_idempotency_key, v_result);
    END IF;
    RETURN v_result;
END;
$$;

-- ---------------------------------------------------------------- terms for Peer-to-Peer
-- Never part of a booking's terms: create_booking_request takes general, borrower and renter by name.
ALTER TABLE public.terms_documents DROP CONSTRAINT terms_documents_audience_check;
ALTER TABLE public.terms_documents ADD CONSTRAINT terms_documents_audience_check
    CHECK (audience IN ('general', 'borrower', 'renter', 'privacy', 'peer_to_peer'));

CREATE OR REPLACE FUNCTION public.admin_publish_terms(p_audience TEXT, p_body TEXT)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_id UUID; v_version TEXT; v_old UUID;
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    IF p_audience IS NULL OR p_audience NOT IN ('general','borrower','renter','privacy','peer_to_peer')
        OR coalesce(length(btrim(p_body)),0)=0 THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    PERFORM pg_catalog.pg_advisory_xact_lock(624002);
    SELECT (coalesce(max(version::NUMERIC),0)+1)::TEXT INTO v_version FROM public.terms_documents
        WHERE (audience=p_audience OR title=p_audience || ' terms') AND version ~ '^[0-9]+$';
    SELECT id INTO v_old FROM public.terms_documents WHERE audience=p_audience AND is_active FOR UPDATE;
    UPDATE public.terms_documents SET is_active=FALSE,status='archived',archived_at=NOW() WHERE id=v_old;
    INSERT INTO public.terms_documents(title,version,content,status,audience,is_active,published_at)
        VALUES(CASE p_audience WHEN 'privacy' THEN 'privacy policy' WHEN 'peer_to_peer' THEN 'Peer-to-Peer terms'
            ELSE p_audience || ' terms' END,v_version,p_body,'published',p_audience,TRUE,NOW()) RETURNING id INTO v_id;
    INSERT INTO public.audit_log(actor_id,action,target_id,before_value,after_value)
        VALUES(auth.uid(),'publish_terms',p_audience,jsonb_build_object('id',v_old),jsonb_build_object('id',v_id));
    RETURN jsonb_build_object('id',v_id,'version',v_version,'audience',p_audience);
END;
$$;

CREATE FUNCTION rental_private.peer_terms_published()
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
    SELECT EXISTS (SELECT 1 FROM public.terms_documents
        WHERE audience = 'peer_to_peer' AND is_active AND status = 'published');
$$;

-- ---------------------------------------------------------------- reading the mode
-- For showing the right screen only. The server checks again on everything new.
CREATE FUNCTION public.get_marketplace_config()
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    RETURN (SELECT jsonb_build_object('active_mode', active_mode, 'version', version)
        FROM public.marketplace_config WHERE id = 1);
END;
$$;

-- The caller is an admin (with the second step, when it is required) and holds the permission.
CREATE FUNCTION rental_private.has_admin_permission(p_permission TEXT)
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
    SELECT public.is_admin() AND EXISTS (SELECT 1 FROM public.admin_permissions
        WHERE user_id = auth.uid() AND permission = p_permission);
$$;

CREATE FUNCTION public.admin_get_marketplace_config()
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    RETURN (SELECT jsonb_build_object('active_mode', c.active_mode, 'version', c.version, 'updated_at', c.updated_at,
            'updated_by_name', p.display_name,
            'can_change', rental_private.has_admin_permission('marketplace_mode'),
            'peer_terms_published', rental_private.peer_terms_published(),
            'open_managed_bookings', (SELECT count(*) FROM public.bookings b WHERE b.marketplace_mode = 'managed_rental'
                AND b.status NOT IN ('declined', 'expired', 'cancelled', 'completed')),
            'history', coalesce((SELECT jsonb_agg(jsonb_build_object('at', h.created_at, 'by_name', h.display_name,
                    'from_mode', h.before_value->>'active_mode', 'to_mode', h.after_value->>'active_mode',
                    'version', h.after_value->'version', 'reason', h.after_value->>'reason') ORDER BY h.id DESC)
                FROM (SELECT a.id, a.created_at, a.before_value, a.after_value, q.display_name FROM public.audit_log a
                    LEFT JOIN public.profiles q ON q.id = a.actor_id
                    WHERE a.action = 'set_marketplace_mode' ORDER BY a.id DESC LIMIT 50) h), '[]'::JSONB))
        FROM public.marketplace_config c LEFT JOIN public.profiles p ON p.id = c.updated_by WHERE c.id = 1);
END;
$$;

-- ---------------------------------------------------------------- the switch
-- p_expected_version is the version the admin saw. Of two admins who switch at the same version, one gets STALE_VERSION.
CREATE FUNCTION public.admin_set_marketplace_mode(p_mode TEXT, p_expected_version BIGINT, p_reason TEXT)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE c public.marketplace_config; n public.marketplace_config; v_reason TEXT := btrim(coalesce(p_reason, ''));
BEGIN
    -- Before the lock, so that nobody else can make new requests wait.
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    IF NOT rental_private.has_admin_permission('marketplace_mode') THEN RAISE EXCEPTION 'PERMISSION_REQUIRED'; END IF;
    IF p_mode IS NULL OR p_mode NOT IN ('managed_rental', 'peer_to_peer') OR p_expected_version IS NULL
        OR length(v_reason) > 500 THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    IF v_reason = '' THEN RAISE EXCEPTION 'REASON_REQUIRED'; END IF;

    PERFORM pg_catalog.pg_advisory_xact_lock(624003);
    SELECT * INTO c FROM public.marketplace_config WHERE id = 1 FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'SETTING_UNAVAILABLE'; END IF;
    IF c.version <> p_expected_version THEN RAISE EXCEPTION 'STALE_VERSION'; END IF;
    IF c.active_mode = p_mode THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    IF p_mode = 'peer_to_peer' AND NOT rental_private.peer_terms_published() THEN
        RAISE EXCEPTION 'TERMS_UNAVAILABLE';
    END IF;
    UPDATE public.marketplace_config SET active_mode = p_mode, version = c.version + 1, updated_at = NOW(),
        updated_by = auth.uid() WHERE id = 1 RETURNING * INTO n;
    INSERT INTO public.audit_log(actor_id, action, target_id, before_value, after_value)
        VALUES (auth.uid(), 'set_marketplace_mode', 'marketplace',
            jsonb_build_object('active_mode', c.active_mode, 'version', c.version),
            jsonb_build_object('active_mode', n.active_mode, 'version', n.version, 'reason', v_reason));
    RETURN jsonb_build_object('active_mode', n.active_mode, 'version', n.version, 'updated_at', n.updated_at);
END;
$$;

REVOKE ALL ON FUNCTION rental_private.require_marketplace_mode(TEXT), rental_private.peer_terms_published(),
    rental_private.has_admin_permission(TEXT), public.guard_booking_marketplace_mode() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.get_marketplace_config(), public.admin_get_marketplace_config(),
    public.admin_set_marketplace_mode(TEXT, BIGINT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_marketplace_config(), public.admin_get_marketplace_config(),
    public.admin_set_marketplace_mode(TEXT, BIGINT, TEXT) TO authenticated;

-- ---------------------------------------------------------------- Release checks: the mode, who may switch it, its terms
CREATE FUNCTION rental_private.marketplace_checks()
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE c public.marketplace_config; v_count INTEGER; v_reviewed BOOLEAN;
BEGIN
    SELECT * INTO c FROM public.marketplace_config WHERE id = 1;
    SELECT count(*) INTO v_count FROM public.admin_permissions a JOIN public.profiles p ON p.id = a.user_id
        WHERE a.permission = 'marketplace_mode' AND p.role = 'admin' AND p.status = 'active';
    SELECT t.reviewed_at IS NOT NULL INTO v_reviewed FROM public.terms_documents t
        WHERE t.audience = 'peer_to_peer' AND t.is_active;
    RETURN jsonb_build_array(
        jsonb_build_object('key', 'marketplace_mode', 'label', 'Marketplace mode',
            'level', CASE WHEN c.id IS NULL THEN 'fail' WHEN v_count = 0 THEN 'warn' ELSE 'ok' END,
            'detail', CASE WHEN c.id IS NULL THEN 'The configuration row is missing: new requests fail.'
                ELSE CASE c.active_mode WHEN 'managed_rental' THEN 'Managed Rental' ELSE 'Peer-to-Peer' END
                    || ' is active (version ' || c.version || '). ' || v_count || ' admin(s) may switch it.' END),
        jsonb_build_object('key', 'peer_terms', 'label', 'Peer-to-Peer terms',
            'level', CASE WHEN v_reviewed THEN 'ok' ELSE 'warn' END,
            'detail', CASE WHEN v_reviewed IS NULL THEN 'Not published: Peer-to-Peer cannot be switched on.'
                WHEN v_reviewed THEN 'Published and reviewed.'
                ELSE 'Published, but no review is recorded.' END));
END;
$$;
REVOKE ALL ON FUNCTION rental_private.marketplace_checks() FROM PUBLIC, anon, authenticated;

-- Unchanged except for the line that adds marketplace_checks().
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

    -- Counts only: these details end up in the public workflow log.
    SELECT count(*) INTO v_count FROM public.items i WHERE i.status = 'active' AND rental_private.prohibited_match(i.title) IS NOT NULL;
    SELECT count(*) INTO v_jobs FROM public.prohibited_items WHERE active;
    v_checks := v_checks || jsonb_build_object('key', 'prohibited_items', 'label', 'Prohibited items list',
        'level', CASE WHEN v_jobs > 0 AND v_count = 0 AND rental_private.prohibited_items_approved() THEN 'ok' ELSE 'warn' END,
        'detail', concat_ws(' ', v_jobs || ' group(s) switched on.',
            CASE WHEN rental_private.prohibited_items_approved() THEN 'The list is approved.'
                 ELSE 'The list is a draft: approve it in Settings after a legal check.' END,
            CASE WHEN v_count > 0 THEN v_count || ' published listing(s) match it. See Prohibited items.' END));
    v_jobs := NULL;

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

    v_checks := v_checks || rental_private.marketplace_checks();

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

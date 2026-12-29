-- Prohibited items: a list an admin keeps, checked when a listing is published.
-- 1. One row per group ("Weapons and ammunition") with the words that stop a title and the phrases that are fine
--    ("toy pistol"). Whole words only, so "car" does not stop "card".
-- 2. A trigger on items enforces it: publishing, or renaming a published listing, raises PROHIBITED_ITEM. Drafts are
--    free. Listings that are already public stay public; the admin page and Release checks count them.
-- 3. The rows below are a DRAFT, not a legal text. Sapati and a lawyer decide the list. The setting
--    prohibited_items_approved says whether they did, and any change of the list switches it off again.
-- 4. Only the title is read. Someone who hides an item behind another name is found by reports, as before.

-- ---------------------------------------------------------------- setting
CREATE OR REPLACE FUNCTION public.validate_setting()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_number NUMERIC; v_text TEXT;
BEGIN
    IF NEW.key NOT IN ('commission_rate', 'deposit_rate', 'min_deposit_amount', 'late_fee_multiplier',
        'return_grace_hours', 'legal_action_period_days', 'request_expiry_hours',
        'min_declared_value', 'auto_approve_orders', 'id_photo_retention_days',
        'min_app_version', 'service_notice', 'phone_required', 'gateway_payments', 'payment_hold_minutes',
        'delivery_address_required', 'admin_two_step_required', 'complaint_response_days',
        'prohibited_items_approved')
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
        'admin_two_step_required', 'prohibited_items_approved') THEN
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

-- ---------------------------------------------------------------- table
CREATE TABLE public.prohibited_items (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL CHECK (length(name) BETWEEN 2 AND 80),
    examples TEXT NOT NULL DEFAULT '' CHECK (length(examples) <= 200),
    words TEXT[] NOT NULL CHECK (cardinality(words) BETWEEN 1 AND 60),
    allowed TEXT[] NOT NULL DEFAULT '{}' CHECK (cardinality(allowed) <= 60),
    active BOOLEAN NOT NULL DEFAULT TRUE,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by UUID REFERENCES public.profiles(id)
);
CREATE UNIQUE INDEX prohibited_items_name ON public.prohibited_items(lower(name));
-- No client reads or writes the table: the functions below do.
ALTER TABLE public.prohibited_items ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.prohibited_items FROM PUBLIC, anon, authenticated;

INSERT INTO public.prohibited_items(name, examples, active, words, allowed) VALUES
    ('Weapons and ammunition', 'Guns, airguns, ammunition, swords and daggers', TRUE,
        ARRAY['pistol', 'pistols', 'revolver', 'revolvers', 'rifle', 'rifles', 'shotgun', 'shotguns', 'airgun', 'airguns', 'air gun', 'air rifle', 'handgun', 'handguns', 'ammunition', 'ammo', 'grenade', 'grenades', 'sword', 'swords', 'dagger', 'daggers'],
        ARRAY['toy pistol', 'water pistol', 'toy sword', 'toy swords']),
    ('Explosives and fireworks', 'Explosives, fireworks and firecrackers', TRUE,
        ARRAY['explosive', 'explosives', 'dynamite', 'detonator', 'detonators', 'firework', 'fireworks', 'firecracker', 'firecrackers'],
        '{}'),
    ('Vehicles', 'Cars, motorbikes, scooters and other motor vehicles', TRUE,
        ARRAY['car', 'cars', 'jeep', 'jeeps', 'van', 'vans', 'truck', 'trucks', 'motorbike', 'motorbikes', 'motorcycle', 'motorcycles', 'scooter', 'scooters', 'scooty'],
        ARRAY['car seat', 'car charger', 'car vacuum', 'car jack', 'car cover', 'car holder', 'car phone holder', 'car roof', 'toy car', 'toy cars', 'rc car', 'remote control car', 'kick scooter', 'scooter helmet', 'motorbike helmet', 'motorcycle helmet', 'motorcycle jacket', 'hand truck', 'toy truck']),
    ('Medicine and drugs', 'Medicine, needles and narcotics', TRUE,
        ARRAY['medicine', 'medicines', 'antibiotic', 'antibiotics', 'painkiller', 'painkillers', 'syringe', 'syringes', 'narcotic', 'narcotics', 'cannabis', 'marijuana', 'ganja', 'hashish'],
        ARRAY['medicine box', 'medicine cabinet', 'medicine ball']),
    ('Alcohol and tobacco', 'Alcohol, cigarettes and vapes', TRUE,
        ARRAY['alcohol', 'whisky', 'whiskey', 'vodka', 'beer', 'beers', 'wine', 'wines', 'cigarette', 'cigarettes', 'tobacco', 'vape', 'vapes'],
        ARRAY['wine glass', 'wine glasses', 'wine rack', 'wine opener', 'wine cooler', 'whisky glass', 'whisky glasses', 'beer glass', 'beer glasses', 'beer mug', 'beer mugs', 'beer cooler', 'alcohol stove']),
    ('Protected wildlife', 'Parts of protected animals, such as horn, skin and ivory', TRUE,
        ARRAY['rhino horn', 'elephant ivory', 'ivory tusk', 'ivory tusks', 'tiger skin', 'tiger bone', 'leopard skin', 'pangolin'],
        '{}'),
    ('Identity papers and uniforms', 'Passports, citizenship papers, SIM cards, police and army uniforms', TRUE,
        ARRAY['passport', 'passports', 'citizenship certificate', 'driving licence', 'driving license', 'sim card', 'sim cards', 'police uniform', 'army uniform'],
        ARRAY['passport holder', 'passport cover', 'passport photo']),
    ('Fake goods and money', 'Counterfeit goods and fake money', TRUE,
        ARRAY['counterfeit', 'fake currency', 'fake money', 'fake notes'],
        '{}'),
    ('Drones', 'Drones of every size', FALSE,
        ARRAY['drone', 'drones', 'quadcopter', 'quadcopters'],
        ARRAY['drone bag', 'drone case', 'drone landing pad']);

-- ---------------------------------------------------------------- the check
-- Lower case, punctuation (ASCII) and spaces become one space. The app does the same (prohibited_items.dart).
CREATE FUNCTION rental_private.plain_words(p_text TEXT)
RETURNS TEXT LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
    SELECT btrim(regexp_replace(lower(coalesce(p_text, '')), '[\s!-/:-@\[-`{-~]+', ' ', 'g'));
$$;

-- The name of the first group that stops this title, or NULL.
CREATE FUNCTION rental_private.prohibited_match(p_title TEXT)
RETURNS TEXT LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE g RECORD; v_text TEXT; w TEXT;
BEGIN
    FOR g IN SELECT name, words, allowed FROM public.prohibited_items WHERE active ORDER BY name LOOP
        v_text := ' ' || rental_private.plain_words(p_title) || ' ';
        FOREACH w IN ARRAY g.allowed LOOP v_text := replace(v_text, ' ' || w || ' ', ' | '); END LOOP;
        FOREACH w IN ARRAY g.words LOOP
            IF strpos(v_text, ' ' || w || ' ') > 0 THEN RETURN g.name; END IF;
        END LOOP;
    END LOOP;
    RETURN NULL;
END;
$$;

CREATE FUNCTION rental_private.prohibited_items_approved()
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
    SELECT coalesce((SELECT value = 'true'::JSONB FROM public.app_settings WHERE key = 'prohibited_items_approved'), FALSE);
$$;

CREATE FUNCTION public.check_prohibited_item()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF NEW.status = 'active' AND (TG_OP = 'INSERT' OR OLD.status <> 'active' OR NEW.title IS DISTINCT FROM OLD.title)
        AND rental_private.prohibited_match(NEW.title) IS NOT NULL THEN RAISE EXCEPTION 'PROHIBITED_ITEM'; END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER items_check_prohibited BEFORE INSERT OR UPDATE ON public.items
    FOR EACH ROW EXECUTE FUNCTION public.check_prohibited_item();
REVOKE ALL ON FUNCTION rental_private.plain_words(TEXT), rental_private.prohibited_match(TEXT),
    rental_private.prohibited_items_approved(), public.check_prohibited_item() FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------- the Renter reads it
CREATE FUNCTION public.get_prohibited_items()
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    RETURN jsonb_build_object('approved', rental_private.prohibited_items_approved(),
        'items', coalesce((SELECT jsonb_agg(jsonb_build_object('id', id, 'name', name, 'examples', examples, 'words', words,
            'allowed', allowed, 'active', active) ORDER BY name) FROM public.prohibited_items WHERE active), '[]'::JSONB));
END;
$$;

-- ---------------------------------------------------------------- the admin
-- Every group, also switched off ones, and the published listings the list would stop today.
CREATE FUNCTION public.admin_list_prohibited_items()
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    RETURN jsonb_build_object('approved', rental_private.prohibited_items_approved(),
        'items', coalesce((SELECT jsonb_agg(jsonb_build_object('id', id, 'name', name, 'examples', examples, 'words', words,
            'allowed', allowed, 'active', active) ORDER BY name) FROM public.prohibited_items), '[]'::JSONB),
        'listings', coalesce((SELECT jsonb_agg(jsonb_build_object('id', x.id, 'title', x.title, 'group', x.grp) ORDER BY x.title)
            FROM (SELECT i.id, i.title, rental_private.prohibited_match(i.title) AS grp FROM public.items i
                WHERE i.status = 'active') x WHERE x.grp IS NOT NULL), '[]'::JSONB));
END;
$$;

-- p_id NULL adds a group. Nothing is deleted: a group is switched off. Any change takes the approval back.
CREATE FUNCTION public.admin_save_prohibited_item(p_id UUID, p_name TEXT, p_examples TEXT, p_words TEXT[], p_allowed TEXT[],
    p_active BOOLEAN)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_name TEXT := btrim(coalesce(p_name, '')); v_examples TEXT := btrim(coalesce(p_examples, ''));
    v_words TEXT[]; v_allowed TEXT[]; v_before public.prohibited_items; r public.prohibited_items;
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    SELECT coalesce(array_agg(DISTINCT w ORDER BY w), '{}') INTO v_words
        FROM (SELECT rental_private.plain_words(x) AS w FROM unnest(p_words) x) s WHERE w <> '';
    SELECT coalesce(array_agg(DISTINCT w ORDER BY w), '{}') INTO v_allowed
        FROM (SELECT rental_private.plain_words(x) AS w FROM unnest(p_allowed) x) s WHERE w <> '';
    IF length(v_name) NOT BETWEEN 2 AND 80 OR length(v_examples) > 200 OR p_active IS NULL
        OR cardinality(v_words) NOT BETWEEN 1 AND 60 OR cardinality(v_allowed) > 60
        OR EXISTS (SELECT 1 FROM unnest(v_words || v_allowed) w WHERE length(w) NOT BETWEEN 2 AND 40)
        OR EXISTS (SELECT 1 FROM public.prohibited_items WHERE lower(name) = lower(v_name) AND id IS DISTINCT FROM p_id)
        THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    IF p_id IS NULL THEN
        INSERT INTO public.prohibited_items(name, examples, words, allowed, active, updated_by)
            VALUES (v_name, v_examples, v_words, v_allowed, p_active, auth.uid()) RETURNING * INTO r;
    ELSE
        SELECT * INTO v_before FROM public.prohibited_items WHERE id = p_id FOR UPDATE;
        IF NOT FOUND THEN RAISE EXCEPTION 'NOT_FOUND'; END IF;
        UPDATE public.prohibited_items SET name = v_name, examples = v_examples, words = v_words, allowed = v_allowed,
            active = p_active, updated_at = NOW(), updated_by = auth.uid() WHERE id = p_id RETURNING * INTO r;
    END IF;
    UPDATE public.app_settings SET value = 'false' WHERE key = 'prohibited_items_approved' AND value <> 'false'::JSONB;
    INSERT INTO public.audit_log(actor_id, action, target_id, before_value, after_value)
        VALUES (auth.uid(), 'save_prohibited_item', r.id::TEXT, CASE WHEN p_id IS NOT NULL THEN to_jsonb(v_before) END, to_jsonb(r));
    RETURN jsonb_build_object('id', r.id, 'name', r.name, 'examples', r.examples, 'words', r.words, 'allowed', r.allowed,
        'active', r.active);
END;
$$;

REVOKE ALL ON FUNCTION public.get_prohibited_items(), public.admin_list_prohibited_items(),
    public.admin_save_prohibited_item(UUID, TEXT, TEXT, TEXT[], TEXT[], BOOLEAN) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_prohibited_items(), public.admin_list_prohibited_items(),
    public.admin_save_prohibited_item(UUID, TEXT, TEXT, TEXT[], TEXT[], BOOLEAN) TO authenticated;

-- ---------------------------------------------------------------- Release checks: the list and its approval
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

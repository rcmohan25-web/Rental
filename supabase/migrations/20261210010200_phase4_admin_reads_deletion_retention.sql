-- Build 0.7 (Phase 4), part 3: admin overview, analytics and audit log reads; account deletion
-- (soft delete and anonymisation); retention of the handover ID and face photos. Additive.
-- Written by Mohan.
-- Account deletion follows docs/api-contract.md section 9: the profiles -> auth.users cascade is dropped,
-- request_account_deletion anonymises the profile and returns the caller's own KYC file paths, and the
-- delete-user Edge Function removes those files and the auth user with the service-role key.
-- Retention: the purge-identity-photos Edge Function (service role) lists handover ID and face photos of
-- undisputed bookings completed more than id_photo_retention_days ago, deletes the files through the
-- Storage API (direct deletes from storage.objects are not allowed on Supabase) and marks the rows.

-- ---------------------------------------------------------------- admin overview
CREATE FUNCTION public.admin_overview()
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_period NUMERIC := rental_private.setting_number('legal_action_period_days'); v_counts JSONB; v_jobs JSONB;
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    SELECT jsonb_build_object(
        'kyc_pending', (SELECT count(*) FROM public.kyc_submissions WHERE status = 'pending'),
        'orders_to_approve', (SELECT count(*) FROM public.bookings WHERE status = 'renter_accepted'),
        'payments_to_verify', (SELECT count(*) FROM public.bookings WHERE status = 'payment_submitted'),
        'handovers_waiting', (SELECT count(*) FROM public.bookings WHERE status = 'payment_verified'),
        'returned_to_settle', (SELECT count(*) FROM public.bookings WHERE status = 'returned'),
        'open_disputes', (SELECT count(*) FROM public.bookings WHERE status = 'disputed'),
        'overdue', (SELECT count(*) FROM public.bookings WHERE is_overdue AND status IN ('handed_over', 'disputed')),
        'escalation_due', CASE WHEN v_period IS NULL THEN 0 ELSE (SELECT count(*) FROM public.bookings b
            WHERE b.status = 'disputed' AND b.is_overdue
            AND NOW() >= rental_private.booking_due_at(b.end_date) + make_interval(days => v_period::INTEGER)
            AND NOT EXISTS (SELECT 1 FROM public.booking_cases k WHERE k.booking_id = b.id AND k.escalated_at IS NOT NULL)) END,
        'codes_locked', (SELECT count(*) FROM public.booking_handover_codes c JOIN public.bookings b ON b.id = c.booking_id
            WHERE c.locked_at IS NOT NULL AND c.used_at IS NULL AND b.status = 'payment_verified'),
        'payouts_due', (SELECT count(*) FROM public.ledger_entries WHERE status = 'due'),
        'payouts_due_amount', (SELECT coalesce(sum(amount), 0)::BIGINT FROM public.ledger_entries WHERE status = 'due'),
        'open_reports', (SELECT count(*) FROM public.reports WHERE status = 'open'),
        'users_total', (SELECT count(*) FROM public.profiles WHERE role = 'user' AND status <> 'deleted'),
        'users_suspended', (SELECT count(*) FROM public.profiles WHERE status = 'suspended'),
        'listings_active', (SELECT count(*) FROM public.items WHERE status = 'active' AND deleted_at IS NULL)
    ) INTO v_counts;
    SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.job), '[]'::JSONB) INTO v_jobs FROM (
        SELECT DISTINCT ON (job) job, started_at, finished_at, changed, error
        FROM rental_private.job_runs ORDER BY job, started_at DESC
    ) x;
    RETURN jsonb_build_object('counts', v_counts, 'jobs', v_jobs,
        'scheduler', CASE WHEN EXISTS (SELECT 1 FROM pg_catalog.pg_extension WHERE extname = 'pg_cron')
            THEN 'pg_cron' ELSE 'manual' END,
        'generated_at', NOW());
END;
$$;

-- ---------------------------------------------------------------- analytics
-- p_days: 7 to 365 (default 30), counted in Kathmandu days ending today. Money is whole NPR.
CREATE FUNCTION public.admin_analytics(p_days INTEGER DEFAULT 30)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_days INTEGER := least(greatest(coalesce(p_days, 30), 7), 365);
    v_today DATE := rental_private.kathmandu_today(); v_from DATE; v_since TIMESTAMPTZ;
    v_totals JSONB; v_daily JSONB; v_status JSONB; v_category JSONB; v_area JSONB; v_users JSONB;
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    v_from := v_today - (v_days - 1);
    v_since := (v_from::TIMESTAMP AT TIME ZONE 'Asia/Kathmandu');

    SELECT jsonb_build_object(
        'requests', (SELECT count(*) FROM public.bookings WHERE created_at >= v_since AND snapshot_recorded_at IS NOT NULL),
        'paid_bookings', (SELECT count(*) FROM public.booking_payments WHERE status = 'verified' AND reviewed_at >= v_since),
        'completed', (SELECT count(DISTINCT booking_id) FROM public.ledger_entries WHERE created_at >= v_since),
        'rental_value', (SELECT coalesce(sum(b.rental_fee), 0)::BIGINT FROM public.booking_payments p
            JOIN public.bookings b ON b.id = p.booking_id WHERE p.status = 'verified' AND p.reviewed_at >= v_since),
        'commission', (SELECT coalesce(sum(b.commission_amount), 0)::BIGINT FROM public.bookings b
            WHERE b.id IN (SELECT booking_id FROM public.ledger_entries WHERE kind = 'lender_earning' AND created_at >= v_since)),
        'deductions', (SELECT coalesce(sum(deduction_amount), 0)::BIGINT FROM public.booking_cases WHERE resolved_at >= v_since),
        'paid_out', (SELECT coalesce(sum(amount), 0)::BIGINT FROM public.ledger_entries WHERE status = 'paid' AND paid_at >= v_since
            AND reference <> 'NOTHING_DUE'),
        'conversion_percent', (SELECT CASE WHEN count(*) = 0 THEN NULL ELSE round(100.0 * count(*) FILTER (WHERE status IN
            ('payment_verified', 'handed_over', 'returned', 'completed', 'disputed')) / count(*), 1) END
            FROM public.bookings WHERE created_at >= v_since AND snapshot_recorded_at IS NOT NULL)
    ) INTO v_totals;

    SELECT coalesce(jsonb_agg(jsonb_build_object('day', d.day, 'requests', coalesce(r.n, 0),
        'paid', coalesce(p.n, 0), 'rental_value', coalesce(p.value, 0)::BIGINT) ORDER BY d.day), '[]'::JSONB) INTO v_daily
    FROM (SELECT generate_series(v_from, v_today, INTERVAL '1 day')::DATE AS day) d
    LEFT JOIN (SELECT (created_at AT TIME ZONE 'Asia/Kathmandu')::DATE AS day, count(*) AS n
        FROM public.bookings WHERE created_at >= v_since AND snapshot_recorded_at IS NOT NULL GROUP BY 1) r ON r.day = d.day
    LEFT JOIN (SELECT (p.reviewed_at AT TIME ZONE 'Asia/Kathmandu')::DATE AS day, count(*) AS n, sum(b.rental_fee) AS value
        FROM public.booking_payments p JOIN public.bookings b ON b.id = p.booking_id
        WHERE p.status = 'verified' AND p.reviewed_at >= v_since GROUP BY 1) p ON p.day = d.day;

    SELECT coalesce(jsonb_object_agg(status, n), '{}'::JSONB) INTO v_status
        FROM (SELECT status, count(*) AS n FROM public.bookings WHERE snapshot_recorded_at IS NOT NULL GROUP BY status) s;

    SELECT coalesce(jsonb_agg(jsonb_build_object('category', category, 'bookings', n, 'rental_value', value)
        ORDER BY n DESC, category), '[]'::JSONB) INTO v_category FROM (
        SELECT coalesce(i.category, 'other') AS category, count(*) AS n, coalesce(sum(b.rental_fee), 0)::BIGINT AS value
        FROM public.bookings b JOIN public.items i ON i.id = b.item_id
        WHERE b.created_at >= v_since AND b.snapshot_recorded_at IS NOT NULL GROUP BY 1) c;

    SELECT coalesce(jsonb_agg(jsonb_build_object('area', area, 'bookings', n) ORDER BY n DESC, area), '[]'::JSONB)
        INTO v_area FROM (
        SELECT CASE WHEN lower(i.pickup_area) LIKE '%lalitpur%' THEN 'lalitpur'
                    WHEN lower(i.pickup_area) LIKE '%bhaktapur%' THEN 'bhaktapur'
                    WHEN lower(i.pickup_area) LIKE '%kathmandu%' THEN 'kathmandu' ELSE 'other' END AS area,
            count(*) AS n
        FROM public.bookings b JOIN public.items i ON i.id = b.item_id
        WHERE b.created_at >= v_since AND b.snapshot_recorded_at IS NOT NULL GROUP BY 1) a;

    SELECT jsonb_build_object(
        'new_users', (SELECT count(*) FROM public.profiles WHERE role = 'user' AND created_at >= v_since),
        'verified_users', (SELECT count(*) FROM public.profiles WHERE role = 'user' AND kyc_status = 'verified'
            AND status <> 'deleted'),
        'active_listings', (SELECT count(*) FROM public.items WHERE status = 'active' AND deleted_at IS NULL),
        'average_rating', (SELECT round(avg(rating)::NUMERIC, 1) FROM public.reviews WHERE rating IS NOT NULL))
        INTO v_users;

    RETURN jsonb_build_object('days', v_days, 'from', v_from, 'to', v_today, 'totals', v_totals,
        'daily', v_daily, 'status_counts', v_status, 'by_category', v_category, 'by_area', v_area, 'people', v_users);
END;
$$;

-- ---------------------------------------------------------------- audit log
-- Newest first. p_action filters one action; p_before_id pages (rows with a smaller id). At most 200.
CREATE FUNCTION public.admin_list_audit_log(p_action TEXT DEFAULT NULL, p_limit INTEGER DEFAULT 100,
    p_before_id BIGINT DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_limit INTEGER := least(greatest(coalesce(p_limit, 100), 1), 200); v_entries JSONB; v_actions JSONB;
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.id DESC), '[]'::JSONB) INTO v_entries FROM (
        SELECT a.id, a.created_at, a.action, a.target_id, a.actor_id, p.display_name AS actor_name,
            p.role AS actor_role, a.before_value, a.after_value
        FROM public.audit_log a LEFT JOIN public.profiles p ON p.id = a.actor_id
        WHERE (p_action IS NULL OR a.action = p_action) AND (p_before_id IS NULL OR a.id < p_before_id)
        ORDER BY a.id DESC LIMIT v_limit
    ) x;
    SELECT coalesce(jsonb_agg(action ORDER BY action), '[]'::JSONB) INTO v_actions
        FROM (SELECT DISTINCT action FROM public.audit_log) d;
    RETURN jsonb_build_object('entries', v_entries, 'actions', v_actions);
END;
$$;

REVOKE ALL ON FUNCTION public.admin_overview(), public.admin_analytics(INTEGER),
    public.admin_list_audit_log(TEXT, INTEGER, BIGINT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_overview(), public.admin_analytics(INTEGER),
    public.admin_list_audit_log(TEXT, INTEGER, BIGINT) TO authenticated;

-- ---------------------------------------------------------------- account deletion
-- Deleting the auth user must never delete the profile that bookings, ledger and audit rows point at.
ALTER TABLE public.profiles DROP CONSTRAINT IF EXISTS profiles_id_fkey;
ALTER TABLE public.profiles ADD COLUMN deleted_at TIMESTAMPTZ;

CREATE FUNCTION public.request_account_deletion()
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_uid UUID := auth.uid(); p public.profiles; v_paths JSONB;
BEGIN
    IF v_uid IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    SELECT * INTO p FROM public.profiles WHERE id = v_uid FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    IF p.status = 'deleted' THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    IF p.role = 'admin' THEN RAISE EXCEPTION 'CANNOT_TARGET_ADMIN'; END IF;
    IF EXISTS (SELECT 1 FROM public.bookings WHERE v_uid IN (borrower_id, lender_id) AND status = 'disputed')
        THEN RAISE EXCEPTION 'OPEN_CASE_EXISTS'; END IF;
    IF EXISTS (SELECT 1 FROM public.bookings WHERE v_uid IN (borrower_id, lender_id) AND status IN
        ('renter_accepted', 'awaiting_payment', 'payment_submitted', 'payment_verified', 'handed_over', 'returned'))
        THEN RAISE EXCEPTION 'ACTIVE_BOOKINGS_EXIST'; END IF;
    -- Sapati still owes this person money: pay it first (the payout details are about to be erased).
    IF EXISTS (SELECT 1 FROM public.ledger_entries WHERE user_id = v_uid AND status IN ('due', 'on_hold'))
        THEN RAISE EXCEPTION 'PAYOUT_PENDING'; END IF;

    -- Pending requests end now: as Borrower they are cancelled, as Renter declined.
    UPDATE public.bookings SET status = 'cancelled', decline_reason = 'account_deleted'
        WHERE borrower_id = v_uid AND status = 'requested';
    UPDATE public.bookings SET status = 'declined', decline_reason = 'account_deleted'
        WHERE lender_id = v_uid AND status = 'requested';

    SELECT coalesce(jsonb_agg(path), '[]'::JSONB) INTO v_paths FROM (
        SELECT id_path AS path FROM public.kyc_submissions WHERE user_id = v_uid
        UNION SELECT face_path FROM public.kyc_submissions WHERE user_id = v_uid) k;
    DELETE FROM public.kyc_submissions WHERE user_id = v_uid;
    UPDATE public.profile_private SET phone = NULL, area = NULL, payout_details = '{}'::JSONB WHERE user_id = v_uid;
    DELETE FROM public.item_pickup_details WHERE item_id IN (SELECT id FROM public.items WHERE lender_id = v_uid);
    UPDATE public.items SET deleted_at = NOW(), status = 'paused' WHERE lender_id = v_uid AND deleted_at IS NULL;
    DELETE FROM public.favourites WHERE user_id = v_uid;
    DELETE FROM public.notifications WHERE user_id = v_uid;
    UPDATE public.profiles SET display_name = 'Deleted user', status = 'deleted', kyc_status = 'none',
        deleted_at = NOW() WHERE id = v_uid;
    INSERT INTO public.audit_log(actor_id, action, target_id, before_value, after_value)
        VALUES (v_uid, 'delete_account', v_uid::TEXT, jsonb_build_object('status', p.status),
            jsonb_build_object('status', 'deleted', 'kyc_files', jsonb_array_length(v_paths)));
    RETURN jsonb_build_object('ok', TRUE, 'user_id', v_uid, 'kyc_paths', v_paths);
END;
$$;
REVOKE ALL ON FUNCTION public.request_account_deletion() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.request_account_deletion() TO authenticated;

-- ---------------------------------------------------------------- retention (service role only)
ALTER TABLE public.handover_records ADD COLUMN identity_purged_at TIMESTAMPTZ;

CREATE FUNCTION rental_private.require_service_role()
RETURNS VOID LANGUAGE plpgsql STABLE SET search_path = '' AS $$
BEGIN
    IF coalesce(auth.jwt() ->> 'role', '') <> 'service_role' THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
END;
$$;
REVOKE ALL ON FUNCTION rental_private.require_service_role() FROM PUBLIC, anon, authenticated;

-- Pickup records of bookings completed (settled) more than id_photo_retention_days ago with no dispute,
-- damage report, receipt concern or overdue flag, whose ID and face photos are still stored.
CREATE FUNCTION rental_private.identity_photos_due(p_limit INTEGER)
RETURNS TABLE (handover_id UUID, booking_id UUID, paths TEXT[]) LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = '' AS $$
    SELECT h.id, h.booking_id, ARRAY[h.borrower_face_path, h.borrower_id_photo_path]
    FROM public.handover_records h JOIN public.bookings b ON b.id = h.booking_id
    WHERE h.stage = 'pickup' AND h.identity_purged_at IS NULL AND b.status = 'completed' AND NOT b.is_overdue
        AND rental_private.setting_number('id_photo_retention_days') IS NOT NULL
        AND (SELECT min(l.created_at) FROM public.ledger_entries l WHERE l.booking_id = b.id)
            <= NOW() - make_interval(days => rental_private.setting_number('id_photo_retention_days')::INTEGER)
        AND NOT EXISTS (SELECT 1 FROM public.booking_cases k WHERE k.booking_id = b.id
            AND (k.opened_at IS NOT NULL OR k.escalated_at IS NOT NULL))
        AND NOT EXISTS (SELECT 1 FROM public.damage_reports d WHERE d.booking_id = b.id)
        AND NOT EXISTS (SELECT 1 FROM public.receipt_confirmations r WHERE r.booking_id = b.id AND NOT r.condition_ok)
    ORDER BY h.recorded_at LIMIT least(greatest(coalesce(p_limit, 100), 1), 500);
$$;
REVOKE ALL ON FUNCTION rental_private.identity_photos_due(INTEGER) FROM PUBLIC, anon, authenticated;

CREATE FUNCTION public.service_identity_photos_due(p_limit INTEGER DEFAULT 100)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    PERFORM rental_private.require_service_role();
    RETURN (SELECT coalesce(jsonb_agg(jsonb_build_object('handover_id', handover_id, 'booking_id', booking_id,
        'paths', to_jsonb(paths))), '[]'::JSONB) FROM rental_private.identity_photos_due(p_limit));
END;
$$;

-- Marks rows whose files the Edge Function has deleted. Only rows that are still due are marked.
CREATE FUNCTION public.service_mark_identity_purged(p_handover_ids UUID[])
RETURNS INTEGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_count INTEGER;
BEGIN
    PERFORM rental_private.require_service_role();
    UPDATE public.handover_records SET identity_purged_at = NOW()
        WHERE id = ANY(coalesce(p_handover_ids, '{}'))
        AND id IN (SELECT handover_id FROM rental_private.identity_photos_due(500));
    GET DIAGNOSTICS v_count = ROW_COUNT;
    INSERT INTO rental_private.job_runs(job, finished_at, changed) VALUES ('purge_identity_photos', NOW(), v_count);
    RETURN v_count;
END;
$$;
REVOKE ALL ON FUNCTION public.service_identity_photos_due(INTEGER), public.service_mark_identity_purged(UUID[])
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.service_identity_photos_due(INTEGER), public.service_mark_identity_purged(UUID[])
    TO service_role;

-- Build 0.7 (Phase 4), part 2: ratings and reviews, reports of listings or users, favourites.
-- Additive. Written by Mohan.
-- Reviews: 1 to 5 stars and an optional comment (500 characters), one per party per completed
--   booking, about the other party. Read through RPCs (item reviews show only the first name).
-- Reports: submit_report validates; a trigger refuses a second open report on the same target and
--   tells the admins. Admins dismiss or action a report with a note (optionally pausing the listing).
-- Favourites: own rows only; toggle through an RPC.

-- ---------------------------------------------------------------- reviews
ALTER TABLE public.reviews
    ADD COLUMN rating SMALLINT CHECK (rating BETWEEN 1 AND 5),
    ADD COLUMN reviewer_role TEXT CHECK (reviewer_role IN ('borrower', 'renter')),
    ALTER COLUMN comment DROP NOT NULL,
    ADD CONSTRAINT reviews_comment_length CHECK (comment IS NULL OR length(comment) BETWEEN 1 AND 500);
CREATE INDEX reviews_target ON public.reviews(target_user_id);

CREATE FUNCTION public.submit_review(p_booking_id UUID, p_rating INTEGER, p_comment TEXT DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings; v_uid UUID := auth.uid(); v_comment TEXT := nullif(btrim(p_comment), '');
    v_target UUID; v_role TEXT; v_id UUID;
BEGIN
    IF v_uid IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    IF NOT public.is_active_user() THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    IF p_rating IS NULL OR p_rating NOT BETWEEN 1 AND 5 THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    IF v_comment IS NOT NULL AND length(v_comment) > 500 THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id FOR SHARE;
    IF NOT FOUND OR v_uid NOT IN (b.borrower_id, b.lender_id) THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    IF b.status <> 'completed' THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    IF v_uid = b.borrower_id THEN v_target := b.lender_id; v_role := 'borrower';
    ELSE v_target := b.borrower_id; v_role := 'renter'; END IF;
    IF EXISTS (SELECT 1 FROM public.reviews WHERE booking_id = b.id AND reviewer_id = v_uid)
        THEN RAISE EXCEPTION 'ALREADY_REVIEWED'; END IF;
    INSERT INTO public.reviews(booking_id, reviewer_id, target_user_id, rating, comment, reviewer_role)
        VALUES (b.id, v_uid, v_target, p_rating, v_comment, v_role) RETURNING id INTO v_id;
    INSERT INTO public.notifications(user_id, booking_id, event) VALUES (v_target, b.id, 'review_received');
    RETURN jsonb_build_object('id', v_id, 'booking_id', b.id, 'rating', p_rating, 'reviewer_role', v_role);
END;
$$;

-- What the booking screen needs: may the caller still review, their own review and the other one.
CREATE FUNCTION public.get_booking_reviews(p_booking_id UUID)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings; v_uid UUID := auth.uid(); v_mine JSONB; v_theirs JSONB;
BEGIN
    IF v_uid IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id;
    IF NOT FOUND OR (v_uid NOT IN (b.borrower_id, b.lender_id) AND NOT public.is_admin())
        THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    SELECT jsonb_build_object('rating', rating, 'comment', comment, 'created_at', created_at,
        'reviewer_role', reviewer_role) INTO v_mine
        FROM public.reviews WHERE booking_id = b.id AND reviewer_id = v_uid;
    SELECT jsonb_build_object('rating', rating, 'comment', comment, 'created_at', created_at,
        'reviewer_role', reviewer_role) INTO v_theirs
        FROM public.reviews WHERE booking_id = b.id AND reviewer_id <> v_uid
            AND reviewer_id IN (b.borrower_id, b.lender_id);
    RETURN jsonb_build_object('booking_id', b.id, 'status', b.status,
        'can_review', b.status = 'completed' AND v_mine IS NULL AND v_uid IN (b.borrower_id, b.lender_id)
            AND public.is_active_user(),
        'mine', v_mine, 'theirs', v_theirs);
END;
$$;

-- Item details: average and count of what Borrowers said about the Renter on this item's bookings,
-- newest 20 with the reviewer's first name only.
CREATE FUNCTION public.get_item_reviews(p_item_id UUID)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_avg NUMERIC; v_count INTEGER; v_list JSONB;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    SELECT round(avg(r.rating)::NUMERIC, 1), count(*) INTO v_avg, v_count
        FROM public.reviews r JOIN public.bookings b ON b.id = r.booking_id
        WHERE b.item_id = p_item_id AND r.reviewer_role = 'borrower' AND r.rating IS NOT NULL;
    SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.created_at DESC), '[]'::JSONB) INTO v_list FROM (
        SELECT r.rating, r.comment, r.created_at,
            CASE WHEN p.status = 'deleted' THEN 'Deleted user'
                 ELSE coalesce(nullif(split_part(btrim(coalesce(p.display_name, '')), ' ', 1), ''), 'Borrower') END
                AS reviewer_first_name
        FROM public.reviews r JOIN public.bookings b ON b.id = r.booking_id
        JOIN public.profiles p ON p.id = r.reviewer_id
        WHERE b.item_id = p_item_id AND r.reviewer_role = 'borrower' AND r.rating IS NOT NULL
        ORDER BY r.created_at DESC LIMIT 20
    ) x;
    RETURN jsonb_build_object('item_id', p_item_id, 'average', v_avg, 'count', v_count, 'reviews', v_list);
END;
$$;

-- Any signed-in user: a person's average rating and count (no comments).
CREATE FUNCTION public.get_user_rating(p_user_id UUID)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_avg NUMERIC; v_count INTEGER;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    SELECT round(avg(rating)::NUMERIC, 1), count(*) INTO v_avg, v_count
        FROM public.reviews WHERE target_user_id = p_user_id AND rating IS NOT NULL;
    RETURN jsonb_build_object('user_id', p_user_id, 'average', v_avg, 'count', v_count);
END;
$$;

REVOKE ALL ON FUNCTION public.submit_review(UUID, INTEGER, TEXT), public.get_booking_reviews(UUID),
    public.get_item_reviews(UUID), public.get_user_rating(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_review(UUID, INTEGER, TEXT), public.get_booking_reviews(UUID),
    public.get_item_reviews(UUID), public.get_user_rating(UUID) TO authenticated;

-- ---------------------------------------------------------------- reports
ALTER TABLE public.reports
    ADD COLUMN status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'dismissed', 'actioned')),
    ADD COLUMN resolution_note TEXT,
    ADD COLUMN resolved_by UUID REFERENCES public.profiles(id),
    ADD COLUMN resolved_at TIMESTAMPTZ,
    ADD CONSTRAINT reports_resolution CHECK ((status = 'open') = (resolved_at IS NULL)
        AND (status = 'open' OR (resolved_by IS NOT NULL AND length(btrim(resolution_note)) > 0))),
    ADD CONSTRAINT reports_reason_length CHECK (length(reason) <= 500);
CREATE INDEX reports_open ON public.reports(created_at) WHERE status = 'open';

-- Every insert path (RPC or the older direct insert): no second open report from the same person on the
-- same target, and every active admin gets a notification.
CREATE FUNCTION rental_private.before_report()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF EXISTS (SELECT 1 FROM public.reports r WHERE r.reporter_id = NEW.reporter_id AND r.status = 'open'
        AND r.item_id IS NOT DISTINCT FROM NEW.item_id
        AND r.reported_user_id IS NOT DISTINCT FROM NEW.reported_user_id) THEN
        RAISE EXCEPTION 'ALREADY_REPORTED';
    END IF;
    RETURN NEW;
END;
$$;
CREATE FUNCTION rental_private.after_report()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    INSERT INTO public.notifications(user_id, booking_id, event)
        SELECT id, NULL, 'report_submitted' FROM public.profiles WHERE role = 'admin' AND status = 'active';
    RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION rental_private.before_report(), rental_private.after_report() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER reports_no_duplicate BEFORE INSERT ON public.reports
    FOR EACH ROW EXECUTE FUNCTION rental_private.before_report();
CREATE TRIGGER reports_tell_admins AFTER INSERT ON public.reports
    FOR EACH ROW EXECUTE FUNCTION rental_private.after_report();

-- Exactly one of p_item_id and p_user_id. Reason 5 to 500 characters. Not your own item or yourself,
-- not an admin, not a deleted listing or account.
CREATE FUNCTION public.submit_report(p_item_id UUID, p_user_id UUID, p_reason TEXT)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_uid UUID := auth.uid(); v_reason TEXT := btrim(p_reason); v_id UUID; i public.items; p public.profiles;
BEGIN
    IF v_uid IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    IF NOT public.is_active_user() THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    IF num_nonnulls(p_item_id, p_user_id) <> 1 THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    IF coalesce(length(v_reason), 0) = 0 THEN RAISE EXCEPTION 'REASON_REQUIRED'; END IF;
    IF length(v_reason) < 5 OR length(v_reason) > 500 THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    IF p_item_id IS NOT NULL THEN
        SELECT * INTO i FROM public.items WHERE id = p_item_id;
        IF NOT FOUND OR i.deleted_at IS NOT NULL THEN RAISE EXCEPTION 'ITEM_UNAVAILABLE'; END IF;
        IF i.lender_id = v_uid THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    ELSE
        SELECT * INTO p FROM public.profiles WHERE id = p_user_id;
        IF NOT FOUND OR p.status = 'deleted' OR p.id = v_uid THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
        IF p.role = 'admin' THEN RAISE EXCEPTION 'CANNOT_TARGET_ADMIN'; END IF;
    END IF;
    INSERT INTO public.reports(reporter_id, item_id, reported_user_id, reason)
        VALUES (v_uid, p_item_id, p_user_id, v_reason) RETURNING id INTO v_id;
    RETURN jsonb_build_object('id', v_id, 'status', 'open');
END;
$$;

-- Admin list. p_status: open (default), dismissed, actioned or all.
CREATE FUNCTION public.admin_list_reports(p_status TEXT DEFAULT 'open')
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_result JSONB;
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    IF coalesce(p_status, 'open') NOT IN ('open', 'dismissed', 'actioned', 'all') THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.created_at DESC), '[]'::JSONB) INTO v_result FROM (
        SELECT r.id, r.created_at, r.reason, r.status, r.resolution_note, r.resolved_at,
            r.reporter_id, rp.display_name AS reporter_name,
            r.item_id, i.title AS item_title, i.status AS item_status, (i.deleted_at IS NOT NULL) AS item_deleted,
            coalesce(r.reported_user_id, i.lender_id) AS target_user_id,
            tp.display_name AS target_user_name, tp.status AS target_user_status,
            rv.display_name AS resolver_name,
            (SELECT count(*) FROM public.reports o WHERE o.status = 'open' AND o.id <> r.id
                AND (o.item_id = r.item_id OR o.reported_user_id = r.reported_user_id))::INTEGER AS other_open_reports
        FROM public.reports r
        JOIN public.profiles rp ON rp.id = r.reporter_id
        LEFT JOIN public.items i ON i.id = r.item_id
        LEFT JOIN public.profiles tp ON tp.id = coalesce(r.reported_user_id, i.lender_id)
        LEFT JOIN public.profiles rv ON rv.id = r.resolved_by
        WHERE coalesce(p_status, 'open') = 'all' OR r.status = coalesce(p_status, 'open')
    ) x;
    RETURN v_result;
END;
$$;

-- p_outcome: dismissed (nothing wrong) or actioned (the admin did something). p_pause_item pauses the
-- reported listing (item reports only). Suspending a user stays in the Users screen (audited there).
CREATE FUNCTION public.admin_resolve_report(p_report_id UUID, p_outcome TEXT, p_note TEXT,
    p_pause_item BOOLEAN DEFAULT FALSE)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE r public.reports; v_note TEXT := btrim(p_note); v_paused BOOLEAN := FALSE;
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    IF p_outcome IS NULL OR p_outcome NOT IN ('dismissed', 'actioned') THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    IF coalesce(length(v_note), 0) = 0 THEN RAISE EXCEPTION 'NOTE_REQUIRED'; END IF;
    SELECT * INTO r FROM public.reports WHERE id = p_report_id FOR UPDATE;
    IF NOT FOUND OR r.status <> 'open' THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    IF coalesce(p_pause_item, FALSE) THEN
        IF r.item_id IS NULL OR p_outcome <> 'actioned' THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
        UPDATE public.items SET status = 'paused' WHERE id = r.item_id AND deleted_at IS NULL AND status = 'active';
        v_paused := FOUND;
    END IF;
    UPDATE public.reports SET status = p_outcome, resolution_note = v_note, resolved_by = auth.uid(),
        resolved_at = NOW() WHERE id = r.id;
    INSERT INTO public.notifications(user_id, booking_id, event) VALUES (r.reporter_id, NULL, 'report_reviewed');
    INSERT INTO public.audit_log(actor_id, action, target_id, before_value, after_value)
        VALUES (auth.uid(), 'resolve_report', r.id::TEXT, jsonb_build_object('status', r.status),
            jsonb_build_object('status', p_outcome, 'note', v_note, 'item_paused', v_paused,
                'item_id', r.item_id, 'reported_user_id', r.reported_user_id));
    RETURN jsonb_build_object('id', r.id, 'status', p_outcome, 'item_paused', v_paused);
END;
$$;

REVOKE ALL ON FUNCTION public.submit_report(UUID, UUID, TEXT), public.admin_list_reports(TEXT),
    public.admin_resolve_report(UUID, TEXT, TEXT, BOOLEAN) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_report(UUID, UUID, TEXT), public.admin_list_reports(TEXT),
    public.admin_resolve_report(UUID, TEXT, TEXT, BOOLEAN) TO authenticated;

-- ---------------------------------------------------------------- favourites
CREATE TABLE public.favourites (
    user_id UUID NOT NULL REFERENCES public.profiles(id),
    item_id UUID NOT NULL REFERENCES public.items(id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (user_id, item_id)
);
ALTER TABLE public.favourites ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.favourites FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.favourites TO authenticated;
CREATE POLICY favourites_own_read ON public.favourites FOR SELECT TO authenticated USING (user_id = auth.uid());

-- Adds or removes one favourite. Adding needs a public (bookable) item; removing always works.
CREATE FUNCTION public.toggle_favourite(p_item_id UUID)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_uid UUID := auth.uid();
BEGIN
    IF v_uid IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    DELETE FROM public.favourites WHERE user_id = v_uid AND item_id = p_item_id;
    IF FOUND THEN RETURN jsonb_build_object('item_id', p_item_id, 'favourite', FALSE); END IF;
    IF NOT public.is_active_user() THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    IF NOT public.item_is_public(p_item_id) THEN RAISE EXCEPTION 'ITEM_UNAVAILABLE'; END IF;
    INSERT INTO public.favourites(user_id, item_id) VALUES (v_uid, p_item_id);
    RETURN jsonb_build_object('item_id', p_item_id, 'favourite', TRUE);
END;
$$;
REVOKE ALL ON FUNCTION public.toggle_favourite(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.toggle_favourite(UUID) TO authenticated;

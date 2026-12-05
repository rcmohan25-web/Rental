-- Build 1.5 (Phase 10): trust and chat.
--   1. Profile photos: public bucket avatars (<user_id>/<file>), profiles.avatar_path set through set_my_avatar.
--   2. Verified legal name: profile_private.legal_name, set only by an admin (the name on the checked ID);
--      shown to the owner, to admins and to the other party of a booking from payment_verified.
--   3. Trust summary: get_user_trust (ID verified, phone added, rating, completed rentals, badges). Explore shows the
--      Renter's photo and ID badge (public_items).
--   4. Review moderation: an admin hides a review (with a reason, audited); hidden reviews leave every average.
--   5. Booking chat: booking_messages in the realtime publication, parties and admins only (RLS). Written only
--      through send_booking_message. Until payment_verified, phone numbers, e-mail addresses and links are masked
--      in the stored text; the original is kept for admins only (booking_message_originals). One push per unread
--      conversation (event chat_message). Report a message; admins hide it.
-- Owner: Srijan (built by Mohan, Build 1.5).

-- ---------------------------------------------------------------- events
CREATE OR REPLACE FUNCTION rental_private.notification_events()
RETURNS TEXT[] LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
    SELECT ARRAY['welcome', 'booking_requested', 'booking_declined', 'booking_expired', 'booking_cancelled',
        'booking_renter_accepted', 'booking_awaiting_payment', 'booking_payment_submitted', 'booking_payment_verified',
        'booking_handed_over', 'booking_returned', 'booking_completed', 'booking_disputed', 'payout_paid', 'refund_paid',
        'reminder_return_tomorrow', 'reminder_return_today', 'reminder_pickup_today', 'reminder_pay_now',
        'reminder_request_expiring', 'review_received', 'report_reviewed', 'receipt_disagreement', 'return_issue',
        'damage_report', 'case_escalation_due', 'booking_overdue', 'report_submitted', 'gateway_refund_due',
        'chat_message', 'message_reported', 'review_hidden'];
$$;
REVOKE ALL ON FUNCTION rental_private.notification_events() FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------- 1. avatars
INSERT INTO storage.buckets(id, name, public) VALUES ('avatars', 'avatars', TRUE) ON CONFLICT (id) DO NOTHING;
UPDATE storage.buckets SET file_size_limit = 2097152, allowed_mime_types = ARRAY['image/jpeg', 'image/png', 'image/webp']
    WHERE id = 'avatars';
CREATE POLICY avatars_public_read ON storage.objects FOR SELECT TO anon, authenticated USING (bucket_id = 'avatars');
CREATE POLICY avatars_insert_own ON storage.objects FOR INSERT TO authenticated
    WITH CHECK (bucket_id = 'avatars' AND (storage.foldername(name))[1] = (SELECT auth.uid())::TEXT
        AND public.is_active_user());
CREATE POLICY avatars_delete_own ON storage.objects FOR DELETE TO authenticated
    USING (bucket_id = 'avatars' AND (storage.foldername(name))[1] = (SELECT auth.uid())::TEXT);

ALTER TABLE public.profiles ADD COLUMN avatar_path TEXT
    CHECK (avatar_path IS NULL OR (length(avatar_path) <= 300 AND avatar_path !~ '\.\.'));

-- p_path NULL removes the photo. The file must be the caller's own upload in avatars.
CREATE FUNCTION public.set_my_avatar(p_path TEXT)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    IF NOT public.is_active_user() THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    IF p_path IS NOT NULL AND (split_part(p_path, '/', 1) <> auth.uid()::TEXT OR p_path ~ '\.\.'
        OR NOT EXISTS (SELECT 1 FROM storage.objects WHERE bucket_id = 'avatars' AND name = p_path))
        THEN RAISE EXCEPTION 'EVIDENCE_MISSING'; END IF;
    UPDATE public.profiles SET avatar_path = p_path WHERE id = auth.uid();
    RETURN jsonb_build_object('avatar_path', p_path);
END;
$$;
REVOKE ALL ON FUNCTION public.set_my_avatar(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_my_avatar(TEXT) TO authenticated;

-- ---------------------------------------------------------------- 2. verified legal name
ALTER TABLE public.profile_private ADD COLUMN legal_name TEXT
    CHECK (legal_name IS NULL OR length(btrim(legal_name)) BETWEEN 2 AND 120);
-- No column grant: written only by admin_set_legal_name.

CREATE FUNCTION public.admin_set_legal_name(p_user_id UUID, p_legal_name TEXT)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_before TEXT; v_name TEXT := nullif(regexp_replace(btrim(coalesce(p_legal_name, '')), '\s+', ' ', 'g'), '');
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    IF v_name IS NOT NULL AND length(v_name) NOT BETWEEN 2 AND 120 THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    IF NOT EXISTS (SELECT 1 FROM public.profiles WHERE id = p_user_id AND status <> 'deleted') THEN
        RAISE EXCEPTION 'NOT_FOUND';
    END IF;
    SELECT legal_name INTO v_before FROM public.profile_private WHERE user_id = p_user_id;
    INSERT INTO public.profile_private(user_id) VALUES (p_user_id) ON CONFLICT (user_id) DO NOTHING;
    UPDATE public.profile_private SET legal_name = v_name WHERE user_id = p_user_id;
    INSERT INTO public.audit_log(actor_id, action, target_id, before_value, after_value)
        VALUES (auth.uid(), 'set_legal_name', p_user_id::TEXT, jsonb_build_object('legal_name', v_before),
            jsonb_build_object('legal_name', v_name));
    RETURN jsonb_build_object('user_id', p_user_id, 'legal_name', v_name);
END;
$$;
REVOKE ALL ON FUNCTION public.admin_set_legal_name(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_set_legal_name(UUID, TEXT) TO authenticated;

-- The contact card: the verified legal name of the other party joins the phone from payment_verified.
CREATE OR REPLACE FUNCTION public.get_booking_contact(p_booking_id UUID)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings; v_other UUID; v_unlocked BOOLEAN; v_name TEXT; v_phone TEXT; v_legal TEXT;
    v_area TEXT; v_lender_side BOOLEAN; d public.booking_delivery; v_addr TEXT;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id;
    IF NOT FOUND OR NOT (b.borrower_id = auth.uid() OR b.lender_id = auth.uid() OR public.is_admin()) THEN
        RAISE EXCEPTION 'NOT_ALLOWED';
    END IF;
    v_lender_side := b.lender_id = auth.uid();
    v_other := CASE WHEN v_lender_side THEN b.borrower_id ELSE b.lender_id END;
    v_unlocked := b.status IN ('payment_verified', 'handed_over', 'returned', 'completed', 'disputed');
    SELECT split_part(btrim(coalesce(display_name, '')), ' ', 1) INTO v_name FROM public.profiles WHERE id = v_other;
    IF v_lender_side THEN
        SELECT coalesce(area, '') INTO v_area FROM public.profile_private WHERE user_id = v_other;
    ELSE
        SELECT pickup_area INTO v_area FROM public.items WHERE id = b.item_id;
    END IF;
    IF v_unlocked THEN
        SELECT phone, legal_name INTO v_phone, v_legal FROM public.profile_private WHERE user_id = v_other;
        IF v_lender_side THEN
            SELECT * INTO d FROM public.booking_delivery WHERE booking_id = b.id;
            v_addr := d.address_text;
        ELSE
            SELECT exact_address INTO v_addr FROM public.item_pickup_details WHERE item_id = b.item_id;
        END IF;
    END IF;
    RETURN jsonb_build_object('first_name', v_name, 'area', coalesce(v_area, ''), 'unlocked', v_unlocked,
        'phone', v_phone, 'exact_address', v_addr, 'latitude', d.latitude, 'longitude', d.longitude,
        'delivery_note', d.note, 'legal_name', v_legal);
END;
$$;

-- ---------------------------------------------------------------- 3. review moderation
ALTER TABLE public.reviews
    ADD COLUMN hidden_at TIMESTAMPTZ,
    ADD COLUMN hidden_by UUID REFERENCES public.profiles(id),
    ADD COLUMN hidden_reason TEXT CHECK (hidden_reason IS NULL OR length(hidden_reason) <= 500);

CREATE FUNCTION public.admin_hide_review(p_review_id UUID, p_hidden BOOLEAN, p_reason TEXT DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE r public.reviews;
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    IF p_hidden IS NULL THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    SELECT * INTO r FROM public.reviews WHERE id = p_review_id FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'NOT_FOUND'; END IF;
    IF p_hidden AND coalesce(length(btrim(p_reason)), 0) = 0 THEN RAISE EXCEPTION 'REASON_REQUIRED'; END IF;
    IF p_hidden = (r.hidden_at IS NOT NULL) THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    UPDATE public.reviews SET hidden_at = CASE WHEN p_hidden THEN NOW() END,
        hidden_by = CASE WHEN p_hidden THEN auth.uid() END,
        hidden_reason = CASE WHEN p_hidden THEN left(btrim(p_reason), 500) END WHERE id = r.id;
    IF p_hidden THEN
        INSERT INTO public.notifications(user_id, booking_id, event) VALUES (r.reviewer_id, r.booking_id, 'review_hidden');
    END IF;
    INSERT INTO public.audit_log(actor_id, action, target_id, before_value, after_value)
        VALUES (auth.uid(), CASE WHEN p_hidden THEN 'hide_review' ELSE 'show_review' END, r.id::TEXT,
            jsonb_build_object('hidden', r.hidden_at IS NOT NULL),
            jsonb_build_object('hidden', p_hidden, 'reason', btrim(p_reason)));
    RETURN jsonb_build_object('id', r.id, 'hidden', p_hidden);
END;
$$;

CREATE FUNCTION public.admin_list_reviews(p_hidden_only BOOLEAN DEFAULT FALSE, p_limit INTEGER DEFAULT 100)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    RETURN (SELECT coalesce(jsonb_agg(x ORDER BY x.created_at DESC), '[]'::JSONB) FROM (
        SELECT r.id, r.booking_id, r.rating, r.comment, r.reviewer_role, r.created_at, r.hidden_at, r.hidden_reason,
            rp.display_name AS reviewer_name, tp.display_name AS target_name, i.title AS item_title
        FROM public.reviews r
        JOIN public.profiles rp ON rp.id = r.reviewer_id
        JOIN public.profiles tp ON tp.id = r.target_user_id
        JOIN public.bookings b ON b.id = r.booking_id
        LEFT JOIN public.items i ON i.id = b.item_id
        WHERE r.rating IS NOT NULL AND (NOT coalesce(p_hidden_only, FALSE) OR r.hidden_at IS NOT NULL)
        ORDER BY r.created_at DESC
        LIMIT least(greatest(coalesce(p_limit, 100), 1), 500)) x);
END;
$$;
REVOKE ALL ON FUNCTION public.admin_hide_review(UUID, BOOLEAN, TEXT), public.admin_list_reviews(BOOLEAN, INTEGER)
    FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_hide_review(UUID, BOOLEAN, TEXT), public.admin_list_reviews(BOOLEAN, INTEGER)
    TO authenticated;

-- Hidden reviews count nowhere.
CREATE OR REPLACE FUNCTION public.get_item_reviews(p_item_id UUID)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_avg NUMERIC; v_count INTEGER; v_list JSONB;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    SELECT round(avg(r.rating)::NUMERIC, 1), count(*) INTO v_avg, v_count
        FROM public.reviews r JOIN public.bookings b ON b.id = r.booking_id
        WHERE b.item_id = p_item_id AND r.reviewer_role = 'borrower' AND r.rating IS NOT NULL AND r.hidden_at IS NULL;
    SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.created_at DESC), '[]'::JSONB) INTO v_list FROM (
        SELECT r.rating, r.comment, r.created_at,
            CASE WHEN p.status = 'deleted' THEN 'Deleted user'
                 ELSE coalesce(nullif(split_part(btrim(coalesce(p.display_name, '')), ' ', 1), ''), 'Borrower') END
                AS reviewer_first_name
        FROM public.reviews r JOIN public.bookings b ON b.id = r.booking_id
        JOIN public.profiles p ON p.id = r.reviewer_id
        WHERE b.item_id = p_item_id AND r.reviewer_role = 'borrower' AND r.rating IS NOT NULL AND r.hidden_at IS NULL
        ORDER BY r.created_at DESC LIMIT 20
    ) x;
    RETURN jsonb_build_object('item_id', p_item_id, 'average', v_avg, 'count', v_count, 'reviews', v_list);
END;
$$;

CREATE OR REPLACE FUNCTION public.get_user_rating(p_user_id UUID)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_avg NUMERIC; v_count INTEGER;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    SELECT round(avg(rating)::NUMERIC, 1), count(*) INTO v_avg, v_count
        FROM public.reviews WHERE target_user_id = p_user_id AND rating IS NOT NULL AND hidden_at IS NULL;
    RETURN jsonb_build_object('user_id', p_user_id, 'average', v_avg, 'count', v_count);
END;
$$;

CREATE OR REPLACE FUNCTION public.get_booking_reviews(p_booking_id UUID)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings; v_uid UUID := auth.uid(); v_mine JSONB; v_theirs JSONB;
BEGIN
    IF v_uid IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id;
    IF NOT FOUND OR (v_uid NOT IN (b.borrower_id, b.lender_id) AND NOT public.is_admin())
        THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    SELECT jsonb_build_object('rating', rating, 'comment', comment, 'created_at', created_at,
        'reviewer_role', reviewer_role, 'hidden', hidden_at IS NOT NULL) INTO v_mine
        FROM public.reviews WHERE booking_id = b.id AND reviewer_id = v_uid;
    SELECT jsonb_build_object('rating', rating, 'comment', CASE WHEN hidden_at IS NULL THEN comment END,
        'created_at', created_at, 'reviewer_role', reviewer_role, 'hidden', hidden_at IS NOT NULL) INTO v_theirs
        FROM public.reviews WHERE booking_id = b.id AND reviewer_id <> v_uid
            AND reviewer_id IN (b.borrower_id, b.lender_id);
    RETURN jsonb_build_object('booking_id', b.id, 'status', b.status,
        'can_review', b.status = 'completed' AND v_mine IS NULL AND v_uid IN (b.borrower_id, b.lender_id)
            AND public.is_active_user(),
        'mine', v_mine, 'theirs', v_theirs);
END;
$$;

-- ---------------------------------------------------------------- 4. trust summary
CREATE FUNCTION public.get_user_trust(p_user_id UUID)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE p public.profiles; v_avg NUMERIC; v_count INTEGER; v_done INTEGER; v_phone BOOLEAN; v_badges TEXT[] := '{}';
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    SELECT * INTO p FROM public.profiles WHERE id = p_user_id;
    IF NOT FOUND THEN RAISE EXCEPTION 'NOT_FOUND'; END IF;
    IF p.status = 'deleted' THEN
        RETURN jsonb_build_object('user_id', p.id, 'first_name', 'Deleted user', 'deleted', TRUE, 'badges', '[]'::JSONB);
    END IF;
    SELECT round(avg(rating)::NUMERIC, 1), count(*) INTO v_avg, v_count FROM public.reviews
        WHERE target_user_id = p.id AND rating IS NOT NULL AND hidden_at IS NULL;
    SELECT count(*) INTO v_done FROM public.bookings WHERE status = 'completed' AND p.id IN (lender_id, borrower_id);
    v_phone := rental_private.has_phone(p.id);
    IF p.kyc_status = 'verified' THEN v_badges := array_append(v_badges, 'id_verified'); END IF;
    IF v_phone THEN v_badges := array_append(v_badges, 'phone_added'); END IF;
    IF v_done >= 5 THEN v_badges := array_append(v_badges, 'experienced'); END IF;
    IF v_count >= 3 AND v_avg >= 4.5 THEN v_badges := array_append(v_badges, 'top_rated'); END IF;
    RETURN jsonb_build_object('user_id', p.id,
        'first_name', coalesce(nullif(split_part(btrim(coalesce(p.display_name, '')), ' ', 1), ''), 'User'),
        'avatar_path', p.avatar_path, 'id_verified', p.kyc_status = 'verified', 'phone_added', v_phone,
        'rating', v_avg, 'rating_count', v_count, 'completed_rentals', v_done,
        'member_since', to_char(p.created_at AT TIME ZONE 'Asia/Kathmandu', 'YYYY-MM'), 'deleted', FALSE,
        'badges', to_jsonb(v_badges),
        -- Only for the person themself and admins: the verified legal name.
        'legal_name', CASE WHEN p.id = auth.uid() OR public.is_admin()
            THEN (SELECT legal_name FROM public.profile_private WHERE user_id = p.id) END);
END;
$$;
REVOKE ALL ON FUNCTION public.get_user_trust(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_user_trust(UUID) TO authenticated;

-- Explore cards: the Renter's photo and the ID badge (columns added at the end of the view).
CREATE OR REPLACE VIEW public.public_items AS
    SELECT i.id, i.lender_id, i.title, i.description, i.daily_rate, i.declared_value, i.pickup_area, i.status,
        i.category, i.condition, i.rules, i.photo_paths, i.created_at,
        split_part(btrim(coalesce(p.display_name, '')), ' ', 1) AS lender_first_name,
        i.delivery_fee, i.auto_accept, p.avatar_path AS lender_avatar_path,
        p.kyc_status = 'verified' AS lender_id_verified
    FROM public.items i JOIN public.profiles p ON p.id = i.lender_id
    WHERE i.status = 'active' AND i.deleted_at IS NULL AND p.status = 'active'
      AND p.kyc_status IN ('pending', 'verified');

-- ---------------------------------------------------------------- 5. chat
-- Masks phone numbers (9 or more digits, any separators), e-mail addresses and links. Dates and prices stay.
CREATE FUNCTION rental_private.mask_contact(p_text TEXT)
RETURNS TEXT LANGUAGE plpgsql IMMUTABLE SET search_path = '' AS $$
DECLARE v TEXT := coalesce(p_text, ''); m TEXT;
BEGIN
    v := regexp_replace(v, '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}', '[email hidden]', 'g');
    v := regexp_replace(v, '(https?://|www\.)[^\s]+', '[link hidden]', 'gi');
    v := regexp_replace(v, '\m[A-Za-z0-9-]+\.(com|np|net|org|io|me|app|co|info|link|ly|gl)(/[^\s]*)?\M', '[link hidden]', 'gi');
    FOR m IN SELECT (regexp_matches(v, '\+?[0-9][0-9 ().\-]{6,}[0-9]', 'g'))[1] LOOP
        IF length(regexp_replace(m, '[^0-9]', '', 'g')) >= 9 THEN
            v := replace(v, m, '[number hidden]');
        END IF;
    END LOOP;
    RETURN v;
END;
$$;
REVOKE ALL ON FUNCTION rental_private.mask_contact(TEXT) FROM PUBLIC, anon, authenticated;

CREATE TABLE public.booking_messages (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    booking_id UUID NOT NULL REFERENCES public.bookings(id),
    sender_id UUID NOT NULL REFERENCES public.profiles(id),
    body TEXT NOT NULL CHECK (length(body) BETWEEN 1 AND 1200),
    masked BOOLEAN NOT NULL DEFAULT FALSE,
    client_id UUID,
    created_at TIMESTAMPTZ NOT NULL DEFAULT clock_timestamp(),
    read_at TIMESTAMPTZ,
    hidden_at TIMESTAMPTZ,
    UNIQUE (sender_id, client_id)
);
CREATE INDEX booking_messages_booking ON public.booking_messages(booking_id, created_at);
CREATE INDEX booking_messages_unread ON public.booking_messages(booking_id) WHERE read_at IS NULL;
ALTER TABLE public.booking_messages ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.booking_messages FROM PUBLIC, anon, authenticated;
-- Read (and realtime) for the two parties and admins; no direct writes.
GRANT SELECT ON public.booking_messages TO authenticated;
CREATE POLICY booking_messages_parties ON public.booking_messages FOR SELECT TO authenticated
    USING (EXISTS (SELECT 1 FROM public.bookings b WHERE b.id = booking_id
        AND (b.borrower_id = (SELECT auth.uid()) OR b.lender_id = (SELECT auth.uid()))) OR public.is_admin());
DO $do$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_catalog.pg_publication WHERE pubname = 'supabase_realtime') THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.booking_messages;
    END IF;
END
$do$;

-- What masking removed, for admins handling a report. Nobody else can read it.
CREATE TABLE public.booking_message_originals (
    message_id UUID PRIMARY KEY REFERENCES public.booking_messages(id),
    body TEXT NOT NULL
);
ALTER TABLE public.booking_message_originals ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.booking_message_originals FROM PUBLIC, anon, authenticated;

-- Chat is open from the request on, and closed (read-only) once a request is declined, expired or cancelled.
CREATE FUNCTION rental_private.chat_open(p_status TEXT)
RETURNS BOOLEAN LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
    SELECT p_status NOT IN ('declined', 'expired', 'cancelled');
$$;
CREATE FUNCTION rental_private.contact_unlocked(p_status TEXT)
RETURNS BOOLEAN LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
    SELECT p_status IN ('payment_verified', 'handed_over', 'returned', 'completed', 'disputed');
$$;
REVOKE ALL ON FUNCTION rental_private.chat_open(TEXT), rental_private.contact_unlocked(TEXT)
    FROM PUBLIC, anon, authenticated;

CREATE FUNCTION rental_private.message_json(m public.booking_messages, p_viewer UUID)
RETURNS JSONB LANGUAGE sql STABLE SET search_path = '' AS $$
    SELECT jsonb_build_object('id', m.id, 'booking_id', m.booking_id, 'sender_id', m.sender_id,
        'mine', m.sender_id = p_viewer, 'body', CASE WHEN m.hidden_at IS NULL THEN m.body ELSE 'Removed by Sapati' END,
        'masked', m.masked, 'hidden', m.hidden_at IS NOT NULL, 'created_at', m.created_at, 'read_at', m.read_at);
$$;
REVOKE ALL ON FUNCTION rental_private.message_json(public.booking_messages, UUID) FROM PUBLIC, anon, authenticated;

CREATE FUNCTION public.send_booking_message(p_booking_id UUID, p_body TEXT, p_client_id UUID DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings; m public.booking_messages; v_body TEXT := btrim(coalesce(p_body, '')); v_masked TEXT;
    v_other UUID;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    IF NOT public.is_active_user() THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id;
    IF NOT FOUND OR auth.uid() NOT IN (b.borrower_id, b.lender_id) THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    -- A retry with the same client id returns the first message (no double send).
    IF p_client_id IS NOT NULL THEN
        SELECT * INTO m FROM public.booking_messages WHERE sender_id = auth.uid() AND client_id = p_client_id;
        IF FOUND THEN
            IF m.booking_id <> b.id THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
            RETURN rental_private.message_json(m, auth.uid());
        END IF;
    END IF;
    IF NOT rental_private.chat_open(b.status) THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    IF length(v_body) NOT BETWEEN 1 AND 1000 THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    -- At most 20 messages a minute per person and booking.
    IF (SELECT count(*) FROM public.booking_messages WHERE booking_id = b.id AND sender_id = auth.uid()
        AND created_at > clock_timestamp() - INTERVAL '1 minute') >= 20 THEN RAISE EXCEPTION 'RATE_LIMITED'; END IF;
    v_masked := CASE WHEN rental_private.contact_unlocked(b.status) THEN v_body
        ELSE rental_private.mask_contact(v_body) END;
    INSERT INTO public.booking_messages(booking_id, sender_id, body, masked, client_id)
        VALUES (b.id, auth.uid(), v_masked, v_masked <> v_body, p_client_id) RETURNING * INTO m;
    IF v_masked <> v_body THEN
        INSERT INTO public.booking_message_originals(message_id, body) VALUES (m.id, v_body);
    END IF;
    -- One push per conversation until the other person reads it.
    v_other := CASE WHEN auth.uid() = b.borrower_id THEN b.lender_id ELSE b.borrower_id END;
    IF NOT EXISTS (SELECT 1 FROM public.notifications WHERE user_id = v_other AND booking_id = b.id
        AND event = 'chat_message' AND read_at IS NULL) THEN
        INSERT INTO public.notifications(user_id, booking_id, event) VALUES (v_other, b.id, 'chat_message');
    END IF;
    RETURN rental_private.message_json(m, auth.uid());
END;
$$;

CREATE FUNCTION public.list_booking_messages(p_booking_id UUID, p_before TIMESTAMPTZ DEFAULT NULL,
    p_limit INTEGER DEFAULT 50)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings; v_list JSONB;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id;
    IF NOT FOUND OR NOT (auth.uid() IN (b.borrower_id, b.lender_id) OR public.is_admin()) THEN
        RAISE EXCEPTION 'NOT_ALLOWED';
    END IF;
    SELECT coalesce(jsonb_agg(rental_private.message_json(x, auth.uid()) ORDER BY x.created_at), '[]'::JSONB)
        INTO v_list FROM (
            SELECT * FROM public.booking_messages WHERE booking_id = b.id
                AND (p_before IS NULL OR created_at < p_before)
            ORDER BY created_at DESC LIMIT least(greatest(coalesce(p_limit, 50), 1), 200)) x;
    RETURN jsonb_build_object('booking_id', b.id, 'status', b.status, 'messages', v_list,
        'can_send', rental_private.chat_open(b.status) AND auth.uid() IN (b.borrower_id, b.lender_id),
        'masking', NOT rental_private.contact_unlocked(b.status));
END;
$$;

-- Marks the other person's messages read and clears the chat notification of this booking.
CREATE FUNCTION public.mark_booking_messages_read(p_booking_id UUID)
RETURNS INTEGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.bookings; v_n INTEGER;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = p_booking_id;
    IF NOT FOUND OR auth.uid() NOT IN (b.borrower_id, b.lender_id) THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    UPDATE public.booking_messages SET read_at = clock_timestamp()
        WHERE booking_id = b.id AND sender_id <> auth.uid() AND read_at IS NULL;
    GET DIAGNOSTICS v_n = ROW_COUNT;
    UPDATE public.notifications SET read_at = NOW()
        WHERE user_id = auth.uid() AND booking_id = b.id AND event = 'chat_message' AND read_at IS NULL;
    RETURN v_n;
END;
$$;

-- Unread messages for the signed-in user, in total and per booking.
CREATE FUNCTION public.count_unread_messages()
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    RETURN (SELECT jsonb_build_object('total', coalesce(sum(c), 0), 'by_booking', coalesce(jsonb_object_agg(booking_id, c),
        '{}'::JSONB)) FROM (
        SELECT m.booking_id, count(*) AS c FROM public.booking_messages m JOIN public.bookings b ON b.id = m.booking_id
        WHERE auth.uid() IN (b.borrower_id, b.lender_id) AND m.sender_id <> auth.uid() AND m.read_at IS NULL
        GROUP BY m.booking_id) x);
END;
$$;

CREATE TABLE public.message_reports (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    message_id UUID NOT NULL REFERENCES public.booking_messages(id),
    reporter_id UUID NOT NULL REFERENCES public.profiles(id),
    reason TEXT NOT NULL CHECK (length(btrim(reason)) BETWEEN 3 AND 500),
    status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'dismissed', 'actioned')),
    resolution_note TEXT,
    resolved_by UUID REFERENCES public.profiles(id),
    resolved_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE UNIQUE INDEX message_reports_one_open ON public.message_reports(message_id, reporter_id) WHERE status = 'open';
ALTER TABLE public.message_reports ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.message_reports FROM PUBLIC, anon, authenticated;

CREATE FUNCTION public.report_booking_message(p_message_id UUID, p_reason TEXT)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE m public.booking_messages; b public.bookings; v_id UUID;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    IF NOT public.is_active_user() THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    SELECT * INTO m FROM public.booking_messages WHERE id = p_message_id;
    IF NOT FOUND THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    SELECT * INTO b FROM public.bookings WHERE id = m.booking_id;
    IF auth.uid() NOT IN (b.borrower_id, b.lender_id) OR m.sender_id = auth.uid() THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    IF coalesce(length(btrim(p_reason)), 0) < 3 THEN RAISE EXCEPTION 'REASON_REQUIRED'; END IF;
    IF EXISTS (SELECT 1 FROM public.message_reports WHERE message_id = m.id AND reporter_id = auth.uid()
        AND status = 'open') THEN RAISE EXCEPTION 'ALREADY_REPORTED'; END IF;
    INSERT INTO public.message_reports(message_id, reporter_id, reason) VALUES (m.id, auth.uid(), left(btrim(p_reason), 500))
        RETURNING id INTO v_id;
    INSERT INTO public.notifications(user_id, booking_id, event)
        SELECT id, b.id, 'message_reported' FROM public.profiles WHERE role = 'admin' AND status = 'active';
    RETURN jsonb_build_object('id', v_id, 'status', 'open');
END;
$$;

CREATE FUNCTION public.admin_list_message_reports(p_status TEXT DEFAULT 'open')
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    IF p_status IS NOT NULL AND p_status NOT IN ('open', 'dismissed', 'actioned') THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    RETURN (SELECT coalesce(jsonb_agg(x ORDER BY x.created_at DESC), '[]'::JSONB) FROM (
        SELECT r.id, r.message_id, r.reason, r.status, r.resolution_note, r.created_at, r.resolved_at,
            m.booking_id, m.body, o.body AS original_body, m.masked, m.hidden_at IS NOT NULL AS hidden,
            m.created_at AS sent_at, sp.display_name AS sender_name, rp.display_name AS reporter_name,
            m.sender_id, i.title AS item_title
        FROM public.message_reports r
        JOIN public.booking_messages m ON m.id = r.message_id
        LEFT JOIN public.booking_message_originals o ON o.message_id = m.id
        JOIN public.profiles sp ON sp.id = m.sender_id
        JOIN public.profiles rp ON rp.id = r.reporter_id
        JOIN public.bookings b ON b.id = m.booking_id
        LEFT JOIN public.items i ON i.id = b.item_id
        WHERE p_status IS NULL OR r.status = p_status
        ORDER BY r.created_at DESC LIMIT 200) x);
END;
$$;

CREATE FUNCTION public.admin_resolve_message_report(p_report_id UUID, p_outcome TEXT, p_note TEXT,
    p_hide_message BOOLEAN DEFAULT FALSE)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE r public.message_reports;
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    IF p_outcome IS NULL OR p_outcome NOT IN ('dismissed', 'actioned') THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    IF coalesce(length(btrim(p_note)), 0) = 0 THEN RAISE EXCEPTION 'NOTE_REQUIRED'; END IF;
    SELECT * INTO r FROM public.message_reports WHERE id = p_report_id FOR UPDATE;
    IF NOT FOUND OR r.status <> 'open' THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    UPDATE public.message_reports SET status = p_outcome, resolution_note = btrim(p_note), resolved_by = auth.uid(),
        resolved_at = NOW() WHERE id = r.id;
    IF coalesce(p_hide_message, FALSE) THEN
        UPDATE public.booking_messages SET hidden_at = NOW() WHERE id = r.message_id AND hidden_at IS NULL;
    END IF;
    INSERT INTO public.audit_log(actor_id, action, target_id, before_value, after_value)
        VALUES (auth.uid(), 'resolve_message_report', r.id::TEXT, jsonb_build_object('status', r.status),
            jsonb_build_object('status', p_outcome, 'note', btrim(p_note), 'hidden', coalesce(p_hide_message, FALSE)));
    RETURN jsonb_build_object('id', r.id, 'status', p_outcome, 'message_hidden', coalesce(p_hide_message, FALSE));
END;
$$;
REVOKE ALL ON FUNCTION public.send_booking_message(UUID, TEXT, UUID),
    public.list_booking_messages(UUID, TIMESTAMPTZ, INTEGER), public.mark_booking_messages_read(UUID),
    public.count_unread_messages(), public.report_booking_message(UUID, TEXT),
    public.admin_list_message_reports(TEXT), public.admin_resolve_message_report(UUID, TEXT, TEXT, BOOLEAN)
    FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.send_booking_message(UUID, TEXT, UUID),
    public.list_booking_messages(UUID, TIMESTAMPTZ, INTEGER), public.mark_booking_messages_read(UUID),
    public.count_unread_messages(), public.report_booking_message(UUID, TEXT),
    public.admin_list_message_reports(TEXT), public.admin_resolve_message_report(UUID, TEXT, TEXT, BOOLEAN)
    TO authenticated;

-- ---------------------------------------------------------------- account deletion
CREATE FUNCTION rental_private.forget_trust_on_delete()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    UPDATE public.profiles SET avatar_path = NULL WHERE id = NEW.id AND avatar_path IS NOT NULL;
    UPDATE public.profile_private SET legal_name = NULL WHERE user_id = NEW.id;
    RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION rental_private.forget_trust_on_delete() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER profile_deleted_forget_trust AFTER UPDATE OF status ON public.profiles
    FOR EACH ROW WHEN (NEW.status = 'deleted' AND OLD.status IS DISTINCT FROM 'deleted')
    EXECUTE FUNCTION rental_private.forget_trust_on_delete();

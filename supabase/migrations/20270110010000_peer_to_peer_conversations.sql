-- Peer-to-Peer conversations, contract v2.14. A Renter writes to the Owner of a listing; the two arrange everything
-- themselves. A conversation never creates a booking, a payment or a ledger entry. Messages share the table, reports,
-- moderation and push of the booking chat (docs/adr/ADR-006). Nothing is masked here.
-- Owner = lends (`items.lender_id`, old stored word `renter`), Renter = takes: docs/adr/ADR-007.
-- Only a NEW conversation needs the active mode. Open ones continue after a switch back.

-- ---------------------------------------------------------------- tables
CREATE TABLE public.conversations (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    item_id UUID NOT NULL,
    owner_id UUID NOT NULL REFERENCES public.profiles(id),
    renter_id UUID NOT NULL REFERENCES public.profiles(id),
    marketplace_mode TEXT NOT NULL DEFAULT 'peer_to_peer' CHECK (marketplace_mode = 'peer_to_peer'),
    marketplace_config_version BIGINT NOT NULL CHECK (marketplace_config_version >= 1),
    created_at TIMESTAMPTZ NOT NULL DEFAULT clock_timestamp(),
    last_message_at TIMESTAMPTZ NOT NULL DEFAULT clock_timestamp(),
    closed_at TIMESTAMPTZ,
    closed_reason TEXT CHECK (closed_reason IN ('account_deleted')),
    UNIQUE (item_id, renter_id),
    CHECK (owner_id <> renter_id),
    CHECK ((closed_at IS NULL) = (closed_reason IS NULL)),
    CONSTRAINT conversation_item_owner_fk FOREIGN KEY (item_id, owner_id) REFERENCES public.items(id, lender_id)
);
CREATE INDEX conversations_owner ON public.conversations(owner_id, last_message_at DESC);
CREATE INDEX conversations_renter ON public.conversations(renter_id, last_message_at DESC);

CREATE TABLE public.user_blocks (
    blocker_id UUID NOT NULL REFERENCES public.profiles(id),
    blocked_id UUID NOT NULL REFERENCES public.profiles(id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (blocker_id, blocked_id),
    CHECK (blocker_id <> blocked_id)
);
CREATE INDEX user_blocks_blocked ON public.user_blocks(blocked_id);

CREATE TABLE public.peer_terms_acceptances (
    user_id UUID NOT NULL REFERENCES public.profiles(id),
    terms_document_id UUID NOT NULL REFERENCES public.terms_documents(id),
    accepted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    app_version TEXT NOT NULL CHECK (length(btrim(app_version)) BETWEEN 1 AND 50),
    PRIMARY KEY (user_id, terms_document_id)
);

-- A message belongs to a booking or to a conversation, never to both. The table keeps its name: installed apps listen to it.
ALTER TABLE public.booking_messages
    ALTER COLUMN booking_id DROP NOT NULL,
    ADD COLUMN conversation_id UUID REFERENCES public.conversations(id),
    ADD CONSTRAINT booking_messages_one_place CHECK (num_nonnulls(booking_id, conversation_id) = 1);
CREATE INDEX booking_messages_conversation ON public.booking_messages(conversation_id, created_at)
    WHERE conversation_id IS NOT NULL;
CREATE INDEX booking_messages_conversation_unread ON public.booking_messages(conversation_id)
    WHERE conversation_id IS NOT NULL AND read_at IS NULL;
-- For the limit of messages a minute.
CREATE INDEX booking_messages_conversation_sender ON public.booking_messages(sender_id, created_at)
    WHERE conversation_id IS NOT NULL;

ALTER TABLE public.notifications ADD COLUMN conversation_id UUID REFERENCES public.conversations(id);
CREATE INDEX notifications_conversation ON public.notifications(conversation_id, user_id)
    WHERE conversation_id IS NOT NULL;

-- ---------------------------------------------------------------- what may never change
CREATE FUNCTION public.guard_conversation()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF (NEW.id, NEW.item_id, NEW.owner_id, NEW.renter_id, NEW.marketplace_mode, NEW.marketplace_config_version, NEW.created_at)
        IS DISTINCT FROM (OLD.id, OLD.item_id, OLD.owner_id, OLD.renter_id, OLD.marketplace_mode,
            OLD.marketplace_config_version, OLD.created_at) THEN RAISE EXCEPTION 'SNAPSHOT_IMMUTABLE'; END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER conversations_guard BEFORE UPDATE ON public.conversations
    FOR EACH ROW EXECUTE FUNCTION public.guard_conversation();

CREATE FUNCTION public.guard_peer_terms_acceptance()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    RAISE EXCEPTION 'TERMS_IMMUTABLE';
END;
$$;
CREATE TRIGGER peer_terms_acceptances_guard BEFORE UPDATE OR DELETE ON public.peer_terms_acceptances
    FOR EACH ROW EXECUTE FUNCTION public.guard_peer_terms_acceptance();

-- ---------------------------------------------------------------- who reads what
-- Live updates need SELECT on the messages, and their policy needs it on the conversations. Everything else goes
-- through functions.
ALTER TABLE public.conversations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_blocks ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.peer_terms_acceptances ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.conversations, public.user_blocks, public.peer_terms_acceptances FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.conversations TO authenticated;
CREATE POLICY conversations_parties ON public.conversations FOR SELECT TO authenticated
    USING ((SELECT auth.uid()) IN (owner_id, renter_id) OR (SELECT public.is_admin()));
CREATE POLICY booking_messages_conversation_parties ON public.booking_messages FOR SELECT TO authenticated
    USING (conversation_id IS NOT NULL AND EXISTS (SELECT 1 FROM public.conversations c
        WHERE c.id = conversation_id AND (SELECT auth.uid()) IN (c.owner_id, c.renter_id)));

-- ---------------------------------------------------------------- helpers
CREATE FUNCTION rental_private.is_blocked(p_a UUID, p_b UUID)
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
    SELECT EXISTS (SELECT 1 FROM public.user_blocks
        WHERE (blocker_id = p_a AND blocked_id = p_b) OR (blocker_id = p_b AND blocked_id = p_a));
$$;

CREATE FUNCTION rental_private.first_name(p_user UUID)
RETURNS TEXT LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
    SELECT split_part(btrim(coalesce(display_name, '')), ' ', 1) FROM public.profiles WHERE id = p_user;
$$;

-- True when the caller still has to accept the published Peer-to-Peer terms.
CREATE FUNCTION rental_private.peer_terms_needed(p_user UUID)
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
    SELECT NOT EXISTS (SELECT 1 FROM public.peer_terms_acceptances a JOIN public.terms_documents t
        ON t.id = a.terms_document_id WHERE a.user_id = p_user AND t.audience = 'peer_to_peer' AND t.is_active);
$$;

-- Once per person and version. p_terms_id is the version on the person's screen, null when they ticked nothing.
CREATE FUNCTION rental_private.accept_peer_terms(p_terms_id UUID, p_app_version TEXT)
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_active UUID;
BEGIN
    IF NOT rental_private.peer_terms_needed(auth.uid()) THEN RETURN; END IF;
    SELECT id INTO v_active FROM public.terms_documents
        WHERE audience = 'peer_to_peer' AND is_active AND status = 'published';
    IF v_active IS NULL THEN RAISE EXCEPTION 'TERMS_UNAVAILABLE'; END IF;
    IF p_terms_id IS NULL THEN RAISE EXCEPTION 'TERMS_NOT_ACCEPTED'; END IF;
    IF p_terms_id <> v_active THEN RAISE EXCEPTION 'TERMS_VERSION_MISMATCH'; END IF;
    IF length(btrim(coalesce(p_app_version, ''))) NOT BETWEEN 1 AND 50 THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    INSERT INTO public.peer_terms_acceptances(user_id, terms_document_id, app_version)
        VALUES (auth.uid(), v_active, btrim(p_app_version)) ON CONFLICT DO NOTHING;
END;
$$;

-- Same as before plus conversation_id.
CREATE OR REPLACE FUNCTION rental_private.message_json(m public.booking_messages, p_viewer UUID)
RETURNS JSONB LANGUAGE sql STABLE SET search_path = '' AS $$
    SELECT jsonb_build_object('id', m.id, 'booking_id', m.booking_id, 'conversation_id', m.conversation_id,
        'sender_id', m.sender_id, 'mine', m.sender_id = p_viewer,
        'body', CASE WHEN m.hidden_at IS NULL THEN m.body ELSE 'Removed by Sapati' END,
        'masked', m.masked, 'hidden', m.hidden_at IS NOT NULL, 'created_at', m.created_at, 'read_at', m.read_at);
$$;

-- One person's calls run one after the other, so that parallel calls cannot get past a limit or send twice.
CREATE FUNCTION rental_private.lock_peer_sender()
RETURNS VOID LANGUAGE sql SECURITY DEFINER SET search_path = '' AS $$
    SELECT pg_catalog.pg_advisory_xact_lock(hashtextextended('peer_sender' || auth.uid()::TEXT, 0));
$$;

-- The first message of a retry with the same client id, or null. Refuses an id that was used elsewhere.
CREATE FUNCTION rental_private.sent_peer_message(p_client_id UUID, p_conversation_id UUID, p_item_id UUID)
RETURNS public.booking_messages LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE m public.booking_messages;
BEGIN
    IF p_client_id IS NULL THEN RETURN NULL; END IF;
    SELECT * INTO m FROM public.booking_messages WHERE sender_id = auth.uid() AND client_id = p_client_id;
    IF NOT FOUND THEN RETURN NULL; END IF;
    IF NOT EXISTS (SELECT 1 FROM public.conversations c WHERE c.id = m.conversation_id
        AND (c.id = p_conversation_id OR (c.item_id = p_item_id AND c.renter_id = auth.uid()))) THEN
        RAISE EXCEPTION 'INVALID_VALUE';
    END IF;
    RETURN m;
END;
$$;

-- Writes one message. The caller has checked who may write, and holds lock_peer_sender().
CREATE FUNCTION rental_private.add_peer_message(p_conversation_id UUID, p_body TEXT, p_client_id UUID)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE c public.conversations; m public.booking_messages; v_other UUID; v_body TEXT := btrim(coalesce(p_body, ''));
BEGIN
    IF length(v_body) NOT BETWEEN 1 AND 1000 THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    -- At most 20 messages a minute per person, over all conversations.
    IF (SELECT count(*) FROM public.booking_messages WHERE conversation_id IS NOT NULL AND sender_id = auth.uid()
        AND created_at > clock_timestamp() - INTERVAL '1 minute') >= 20 THEN RAISE EXCEPTION 'RATE_LIMITED'; END IF;
    INSERT INTO public.booking_messages(conversation_id, sender_id, body, client_id)
        VALUES (p_conversation_id, auth.uid(), v_body, p_client_id) RETURNING * INTO m;
    UPDATE public.conversations SET last_message_at = greatest(last_message_at, m.created_at)
        WHERE id = p_conversation_id RETURNING * INTO c;
    v_other := CASE WHEN auth.uid() = c.renter_id THEN c.owner_id ELSE c.renter_id END;
    -- One push per conversation until the other person reads it.
    IF NOT EXISTS (SELECT 1 FROM public.notifications WHERE user_id = v_other AND conversation_id = c.id
        AND event = 'conversation_message' AND read_at IS NULL) THEN
        INSERT INTO public.notifications(user_id, conversation_id, event) VALUES (v_other, c.id, 'conversation_message');
    END IF;
    RETURN rental_private.message_json(m, auth.uid());
END;
$$;

-- ---------------------------------------------------------------- the terms
CREATE FUNCTION public.get_peer_terms()
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_terms JSONB := public.get_active_terms('peer_to_peer');
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    IF v_terms IS NULL THEN RAISE EXCEPTION 'TERMS_UNAVAILABLE'; END IF;
    RETURN jsonb_build_object('terms', v_terms, 'accepted', NOT rental_private.peer_terms_needed(auth.uid()));
END;
$$;

-- ---------------------------------------------------------------- writing
-- A Renter's first message about a listing. A conversation that exists already is continued, in either mode.
CREATE FUNCTION public.start_conversation(p_item_id UUID, p_body TEXT, p_terms_id UUID DEFAULT NULL,
    p_app_version TEXT DEFAULT NULL, p_client_id UUID DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE i public.items; c public.conversations; m public.booking_messages; v_version BIGINT; v_message JSONB;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    PERFORM rental_private.lock_peer_sender();
    m := rental_private.sent_peer_message(p_client_id, NULL, p_item_id);
    IF m.id IS NOT NULL THEN
        RETURN jsonb_build_object('conversation_id', m.conversation_id, 'message', rental_private.message_json(m, auth.uid()));
    END IF;
    SELECT * INTO c FROM public.conversations WHERE item_id = p_item_id AND renter_id = auth.uid();
    IF FOUND THEN
        v_message := public.send_conversation_message(c.id, p_body, p_client_id, p_terms_id, p_app_version);
        RETURN jsonb_build_object('conversation_id', c.id, 'message', v_message);
    END IF;

    v_version := rental_private.require_marketplace_mode('peer_to_peer');
    IF NOT public.is_active_user() THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    IF NOT public.can_rent() THEN RAISE EXCEPTION 'KYC_REQUIRED'; END IF;
    IF rental_private.phone_required() AND NOT rental_private.has_phone(auth.uid()) THEN RAISE EXCEPTION 'PHONE_REQUIRED'; END IF;
    SELECT * INTO i FROM public.items WHERE id = p_item_id;
    IF i.lender_id = auth.uid() THEN RAISE EXCEPTION 'OWN_ITEM'; END IF;
    IF i.id IS NULL OR NOT public.item_is_public(p_item_id) THEN RAISE EXCEPTION 'ITEM_UNAVAILABLE'; END IF;
    IF rental_private.is_blocked(auth.uid(), i.lender_id) THEN RAISE EXCEPTION 'USER_BLOCKED'; END IF;
    PERFORM rental_private.accept_peer_terms(p_terms_id, p_app_version);
    -- At most 10 new conversations in 24 hours.
    IF (SELECT count(*) FROM public.conversations WHERE renter_id = auth.uid()
        AND created_at > clock_timestamp() - INTERVAL '24 hours') >= 10 THEN RAISE EXCEPTION 'RATE_LIMITED'; END IF;
    INSERT INTO public.conversations(item_id, owner_id, renter_id, marketplace_config_version)
        VALUES (i.id, i.lender_id, auth.uid(), v_version) RETURNING * INTO c;
    RETURN jsonb_build_object('conversation_id', c.id,
        'message', rental_private.add_peer_message(c.id, p_body, p_client_id));
END;
$$;

-- An answer. The Owner accepts the terms with the first one. The active mode does not matter here.
CREATE FUNCTION public.send_conversation_message(p_conversation_id UUID, p_body TEXT, p_client_id UUID DEFAULT NULL,
    p_terms_id UUID DEFAULT NULL, p_app_version TEXT DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE c public.conversations; m public.booking_messages;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    IF NOT public.is_active_user() THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    PERFORM rental_private.lock_peer_sender();
    -- Locked against an account deletion that closes it at the same moment.
    SELECT * INTO c FROM public.conversations WHERE id = p_conversation_id FOR UPDATE;
    IF NOT FOUND OR auth.uid() NOT IN (c.owner_id, c.renter_id) THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    m := rental_private.sent_peer_message(p_client_id, c.id, NULL);
    IF m.id IS NOT NULL THEN RETURN rental_private.message_json(m, auth.uid()); END IF;
    IF c.closed_at IS NOT NULL THEN RAISE EXCEPTION 'INVALID_STATE'; END IF;
    IF rental_private.is_blocked(c.owner_id, c.renter_id) THEN RAISE EXCEPTION 'USER_BLOCKED'; END IF;
    PERFORM rental_private.accept_peer_terms(p_terms_id, p_app_version);
    RETURN rental_private.add_peer_message(c.id, p_body, p_client_id);
END;
$$;

-- ---------------------------------------------------------------- reading
CREATE FUNCTION public.list_my_conversations(p_before TIMESTAMPTZ DEFAULT NULL, p_limit INTEGER DEFAULT 30)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    RETURN (SELECT coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'item_id', x.item_id, 'item_title', i.title,
            'item_photo_path', i.photo_paths[1], 'i_am_owner', x.owner_id = auth.uid(), 'other_user_id', x.other_id,
            'other_first_name', rental_private.first_name(x.other_id), 'last_message_at', x.last_message_at,
            'last_message', rental_private.message_json(l, auth.uid()),
            'unread', (SELECT count(*) FROM public.booking_messages u WHERE u.conversation_id = x.id
                AND u.read_at IS NULL AND u.sender_id <> auth.uid()),
            'closed', x.closed_at IS NOT NULL) ORDER BY x.last_message_at DESC, x.id), '[]'::JSONB)
        FROM (SELECT c.*, CASE WHEN c.owner_id = auth.uid() THEN c.renter_id ELSE c.owner_id END AS other_id
            FROM public.conversations c WHERE auth.uid() IN (c.owner_id, c.renter_id)
                AND (p_before IS NULL OR c.last_message_at < p_before)
            ORDER BY c.last_message_at DESC, c.id LIMIT least(greatest(coalesce(p_limit, 30), 1), 100)) x
        JOIN public.items i ON i.id = x.item_id
        CROSS JOIN LATERAL (SELECT bm AS l FROM public.booking_messages bm WHERE bm.conversation_id = x.id
            ORDER BY bm.created_at DESC LIMIT 1) y);
END;
$$;

-- The two people and admins, like list_booking_messages. An admin gets no "other person" and can never send.
CREATE FUNCTION public.list_conversation_messages(p_conversation_id UUID, p_before TIMESTAMPTZ DEFAULT NULL,
    p_limit INTEGER DEFAULT 50)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE c public.conversations; v_party BOOLEAN; v_other UUID; v_list JSONB;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    SELECT * INTO c FROM public.conversations WHERE id = p_conversation_id;
    v_party := auth.uid() IN (c.owner_id, c.renter_id);
    IF NOT FOUND OR NOT (v_party OR public.is_admin()) THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    v_other := CASE WHEN NOT v_party THEN NULL WHEN c.owner_id = auth.uid() THEN c.renter_id ELSE c.owner_id END;
    SELECT coalesce(jsonb_agg(rental_private.message_json(x, auth.uid()) ORDER BY x.created_at), '[]'::JSONB)
        INTO v_list FROM (
            SELECT * FROM public.booking_messages WHERE conversation_id = c.id
                AND (p_before IS NULL OR created_at < p_before)
            ORDER BY created_at DESC LIMIT least(greatest(coalesce(p_limit, 50), 1), 200)) x;
    RETURN jsonb_build_object('conversation_id', c.id, 'item_id', c.item_id,
        'item_title', (SELECT title FROM public.items WHERE id = c.item_id),
        'i_am_owner', c.owner_id = auth.uid(), 'other_user_id', v_other,
        'other_first_name', rental_private.first_name(v_other), 'messages', v_list, 'masking', FALSE,
        'closed', c.closed_at IS NOT NULL,
        'blocked_by_me', EXISTS (SELECT 1 FROM public.user_blocks WHERE blocker_id = auth.uid() AND blocked_id = v_other),
        'terms_needed', v_party AND rental_private.peer_terms_needed(auth.uid()),
        'can_send', v_party AND c.closed_at IS NULL AND public.is_active_user()
            AND NOT rental_private.is_blocked(c.owner_id, c.renter_id));
END;
$$;

CREATE FUNCTION public.mark_conversation_read(p_conversation_id UUID)
RETURNS INTEGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_n INTEGER;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    IF NOT EXISTS (SELECT 1 FROM public.conversations WHERE id = p_conversation_id
        AND auth.uid() IN (owner_id, renter_id)) THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    UPDATE public.booking_messages SET read_at = clock_timestamp()
        WHERE conversation_id = p_conversation_id AND sender_id <> auth.uid() AND read_at IS NULL;
    GET DIAGNOSTICS v_n = ROW_COUNT;
    UPDATE public.notifications SET read_at = NOW() WHERE user_id = auth.uid() AND conversation_id = p_conversation_id
        AND event = 'conversation_message' AND read_at IS NULL;
    RETURN v_n;
END;
$$;

-- `total` and `by_booking` keep their meaning, because an installed app cannot open a conversation and its badge would stay.
CREATE OR REPLACE FUNCTION public.count_unread_messages()
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    RETURN (SELECT jsonb_build_object('total', coalesce(sum(c), 0), 'by_booking', coalesce(jsonb_object_agg(booking_id, c),
        '{}'::JSONB)) FROM (
        SELECT m.booking_id, count(*) AS c FROM public.booking_messages m JOIN public.bookings b ON b.id = m.booking_id
        WHERE auth.uid() IN (b.borrower_id, b.lender_id) AND m.sender_id <> auth.uid() AND m.read_at IS NULL
        GROUP BY m.booking_id) x)
    || (SELECT jsonb_build_object('conversations_total', coalesce(sum(c), 0), 'by_conversation',
        coalesce(jsonb_object_agg(conversation_id, c), '{}'::JSONB)) FROM (
        SELECT m.conversation_id, count(*) AS c FROM public.booking_messages m
        JOIN public.conversations v ON v.id = m.conversation_id
        WHERE auth.uid() IN (v.owner_id, v.renter_id) AND m.sender_id <> auth.uid() AND m.read_at IS NULL
        GROUP BY m.conversation_id) y);
END;
$$;

-- ---------------------------------------------------------------- blocking
-- Stops new requests and all Peer-to-Peer messages between the two, both ways. The chat of a running booking stays open,
-- because the item still has to come back. Only somebody the caller had contact with can be blocked; anybody can be unblocked.
CREATE FUNCTION public.set_user_block(p_user_id UUID, p_blocked BOOLEAN)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    IF p_user_id IS NULL OR p_blocked IS NULL OR p_user_id = auth.uid() THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    IF NOT p_blocked THEN
        DELETE FROM public.user_blocks WHERE blocker_id = auth.uid() AND blocked_id = p_user_id;
        RETURN jsonb_build_object('blocked', FALSE);
    END IF;
    IF NOT EXISTS (SELECT 1 FROM public.profiles WHERE id = p_user_id AND role <> 'admin' AND status <> 'deleted')
        OR NOT (EXISTS (SELECT 1 FROM public.conversations
                WHERE (owner_id, renter_id) IN ((auth.uid(), p_user_id), (p_user_id, auth.uid())))
            OR EXISTS (SELECT 1 FROM public.bookings
                WHERE (lender_id, borrower_id) IN ((auth.uid(), p_user_id), (p_user_id, auth.uid()))))
        THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    INSERT INTO public.user_blocks(blocker_id, blocked_id) VALUES (auth.uid(), p_user_id) ON CONFLICT DO NOTHING;
    RETURN jsonb_build_object('blocked', TRUE);
END;
$$;

CREATE FUNCTION public.list_my_blocks()
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    RETURN (SELECT coalesce(jsonb_agg(jsonb_build_object('user_id', blocked_id,
        'first_name', rental_private.first_name(blocked_id), 'blocked_at', created_at) ORDER BY created_at DESC, blocked_id),
        '[]'::JSONB) FROM public.user_blocks WHERE blocker_id = auth.uid());
END;
$$;

-- Same signature. New: a block between the two answers ITEM_UNAVAILABLE, which does not say that there is a block.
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
    IF EXISTS (SELECT 1 FROM public.items WHERE id = p_item_id AND rental_private.is_blocked(auth.uid(), lender_id)) THEN
        RAISE EXCEPTION 'ITEM_UNAVAILABLE';
    END IF;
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

-- ---------------------------------------------------------------- reports, for both kinds of chat
CREATE OR REPLACE FUNCTION public.report_booking_message(p_message_id UUID, p_reason TEXT)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE m public.booking_messages; v_id UUID;
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    IF NOT public.is_active_user() THEN RAISE EXCEPTION 'ACCOUNT_RESTRICTED'; END IF;
    SELECT * INTO m FROM public.booking_messages WHERE id = p_message_id;
    IF NOT FOUND OR m.sender_id = auth.uid() OR NOT (
        EXISTS (SELECT 1 FROM public.bookings b WHERE b.id = m.booking_id AND auth.uid() IN (b.borrower_id, b.lender_id))
        OR EXISTS (SELECT 1 FROM public.conversations c WHERE c.id = m.conversation_id
            AND auth.uid() IN (c.owner_id, c.renter_id))) THEN RAISE EXCEPTION 'NOT_ALLOWED'; END IF;
    IF coalesce(length(btrim(p_reason)), 0) < 3 THEN RAISE EXCEPTION 'REASON_REQUIRED'; END IF;
    IF EXISTS (SELECT 1 FROM public.message_reports WHERE message_id = m.id AND reporter_id = auth.uid()
        AND status = 'open') THEN RAISE EXCEPTION 'ALREADY_REPORTED'; END IF;
    INSERT INTO public.message_reports(message_id, reporter_id, reason) VALUES (m.id, auth.uid(), left(btrim(p_reason), 500))
        RETURNING id INTO v_id;
    INSERT INTO public.notifications(user_id, booking_id, conversation_id, event)
        SELECT id, m.booking_id, m.conversation_id, 'message_reported' FROM public.profiles
        WHERE role = 'admin' AND status = 'active';
    RETURN jsonb_build_object('id', v_id, 'status', 'open');
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_list_message_reports(p_status TEXT DEFAULT 'open')
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    IF NOT public.is_admin() THEN RAISE EXCEPTION 'NOT_ADMIN'; END IF;
    IF p_status IS NOT NULL AND p_status NOT IN ('open', 'dismissed', 'actioned') THEN RAISE EXCEPTION 'INVALID_VALUE'; END IF;
    RETURN (SELECT coalesce(jsonb_agg(x ORDER BY x.created_at DESC), '[]'::JSONB) FROM (
        SELECT r.id, r.message_id, r.reason, r.status, r.resolution_note, r.created_at, r.resolved_at,
            m.booking_id, m.conversation_id, m.body, o.body AS original_body, m.masked, m.hidden_at IS NOT NULL AS hidden,
            m.created_at AS sent_at, sp.display_name AS sender_name, rp.display_name AS reporter_name,
            m.sender_id, i.title AS item_title
        FROM public.message_reports r
        JOIN public.booking_messages m ON m.id = r.message_id
        LEFT JOIN public.booking_message_originals o ON o.message_id = m.id
        JOIN public.profiles sp ON sp.id = m.sender_id
        JOIN public.profiles rp ON rp.id = r.reporter_id
        LEFT JOIN public.bookings b ON b.id = m.booking_id
        LEFT JOIN public.conversations c ON c.id = m.conversation_id
        LEFT JOIN public.items i ON i.id = coalesce(b.item_id, c.item_id)
        WHERE p_status IS NULL OR r.status = p_status
        ORDER BY r.created_at DESC LIMIT 200) x);
END;
$$;

-- ---------------------------------------------------------------- notifications: bell, push, settings
-- Same shape plus conversation_id. `role` keeps its stored words: borrower takes, renter lends.
CREATE OR REPLACE FUNCTION public.list_my_notifications(p_limit INTEGER DEFAULT 50, p_before TIMESTAMPTZ DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_uid UUID := auth.uid(); v_limit INTEGER := least(greatest(coalesce(p_limit, 50), 1), 100);
    v_result JSONB;
BEGIN
    IF v_uid IS NULL THEN RAISE EXCEPTION 'NOT_AUTHENTICATED'; END IF;
    SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.created_at DESC, x.id), '[]'::JSONB) INTO v_result FROM (
        SELECT n.id, n.event, n.booking_id, n.conversation_id, n.created_at, n.read_at, i.title AS item_title,
            CASE WHEN v_uid IN (b.borrower_id, c.renter_id) THEN 'borrower'
                 WHEN v_uid IN (b.lender_id, c.owner_id) THEN 'renter'
                 WHEN num_nonnulls(b.id, c.id) > 0 THEN 'admin' END AS role
        FROM public.notifications n
        LEFT JOIN public.bookings b ON b.id = n.booking_id
        LEFT JOIN public.conversations c ON c.id = n.conversation_id
        LEFT JOIN public.items i ON i.id = coalesce(b.item_id, c.item_id)
        WHERE n.user_id = v_uid AND (p_before IS NULL OR n.created_at < p_before)
        ORDER BY n.created_at DESC, n.id
        LIMIT v_limit
    ) x;
    RETURN v_result;
END;
$$;

CREATE OR REPLACE FUNCTION public.service_claim_deliveries(p_limit INTEGER DEFAULT 50)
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
            'conversation_id', n.conversation_id,
            'role', CASE WHEN n.user_id IN (b.borrower_id, c.renter_id) THEN 'borrower'
                         WHEN n.user_id IN (b.lender_id, c.owner_id) THEN 'renter'
                         WHEN num_nonnulls(b.id, c.id) > 0 THEN 'admin' ELSE 'none' END,
            'item_title', i.title, 'display_name', pr.display_name,
            'tokens', CASE WHEN d.channel = 'push' THEN coalesce((SELECT jsonb_agg(t.token)
                FROM public.device_tokens t WHERE t.user_id = n.user_id), '[]'::JSONB) END,
            'email', CASE WHEN d.channel = 'email' THEN u.email END) ORDER BY d.id), '[]'::JSONB)
        FROM public.notification_deliveries d
        JOIN public.notifications n ON n.id = d.notification_id
        JOIN public.profiles pr ON pr.id = n.user_id
        LEFT JOIN auth.users u ON u.id = n.user_id
        LEFT JOIN public.bookings b ON b.id = n.booking_id
        LEFT JOIN public.conversations c ON c.id = n.conversation_id
        LEFT JOIN public.items i ON i.id = coalesce(b.item_id, c.item_id)
        WHERE d.id = ANY (v_ids));
END;
$$;

CREATE OR REPLACE FUNCTION rental_private.notification_events()
RETURNS TEXT[] LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
    SELECT ARRAY['welcome', 'booking_requested', 'booking_declined', 'booking_expired', 'booking_cancelled',
        'booking_renter_accepted', 'booking_awaiting_payment', 'booking_payment_submitted', 'booking_payment_verified',
        'booking_handed_over', 'booking_returned', 'booking_completed', 'booking_disputed', 'payout_paid', 'refund_paid',
        'reminder_return_tomorrow', 'reminder_return_today', 'reminder_pickup_today', 'reminder_pay_now',
        'reminder_request_expiring', 'review_received', 'report_reviewed', 'receipt_disagreement', 'return_issue',
        'damage_report', 'case_escalation_due', 'booking_overdue', 'report_submitted', 'gateway_refund_due',
        'chat_message', 'message_reported', 'review_hidden', 'complaint_received', 'complaint_in_review',
        'complaint_answered', 'complaint_submitted', 'conversation_message'];
$$;

-- ---------------------------------------------------------------- a deleted account
CREATE FUNCTION rental_private.close_conversations_on_delete()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    UPDATE public.conversations SET closed_at = NOW(), closed_reason = 'account_deleted'
        WHERE NEW.id IN (owner_id, renter_id) AND closed_at IS NULL;
    DELETE FROM public.user_blocks WHERE NEW.id IN (blocker_id, blocked_id);
    RETURN NEW;
END;
$$;
CREATE TRIGGER profile_deleted_close_conversations AFTER UPDATE OF status ON public.profiles
    FOR EACH ROW WHEN (NEW.status = 'deleted' AND OLD.status IS DISTINCT FROM 'deleted')
    EXECUTE FUNCTION rental_private.close_conversations_on_delete();

-- ---------------------------------------------------------------- grants
REVOKE ALL ON FUNCTION public.guard_conversation(), public.guard_peer_terms_acceptance(),
    rental_private.is_blocked(UUID, UUID), rental_private.first_name(UUID), rental_private.peer_terms_needed(UUID),
    rental_private.accept_peer_terms(UUID, TEXT), rental_private.lock_peer_sender(),
    rental_private.sent_peer_message(UUID, UUID, UUID), rental_private.add_peer_message(UUID, TEXT, UUID),
    rental_private.close_conversations_on_delete() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.get_peer_terms(), public.start_conversation(UUID, TEXT, UUID, TEXT, UUID),
    public.send_conversation_message(UUID, TEXT, UUID, UUID, TEXT), public.list_my_conversations(TIMESTAMPTZ, INTEGER),
    public.list_conversation_messages(UUID, TIMESTAMPTZ, INTEGER), public.mark_conversation_read(UUID),
    public.set_user_block(UUID, BOOLEAN), public.list_my_blocks() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_peer_terms(), public.start_conversation(UUID, TEXT, UUID, TEXT, UUID),
    public.send_conversation_message(UUID, TEXT, UUID, UUID, TEXT), public.list_my_conversations(TIMESTAMPTZ, INTEGER),
    public.list_conversation_messages(UUID, TIMESTAMPTZ, INTEGER), public.mark_conversation_read(UUID),
    public.set_user_block(UUID, BOOLEAN), public.list_my_blocks() TO authenticated;

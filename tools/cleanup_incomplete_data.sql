-- CLEANUP of incomplete test data (dev or demo project). Paste into the Supabase SQL editor and run.
--
-- It removes:
--   * accounts with no real name (display name empty or shorter than 2 letters), with everything they own or took
--     part in: listings, bookings (and those bookings' payments, terms, codes, handover/return records, cases,
--     damage reports, ledger lines, notifications, reviews), favourites, reports, KYC, private profile, audit lines;
--   * listings with incomplete information (no description, no photo, no category, no condition or no declared
--     value), with their bookings as above.
-- It never removes: admin accounts, the five demo accounts (list below), terms documents, app settings.
--
-- SAFE BY DEFAULT: with v_apply = FALSE it only counts and then rolls everything back (the editor shows an error
-- "DRY RUN: ..." with the counts; nothing changed). Read the counts, then set v_apply := TRUE and run again.
-- Storage files of removed users and listings are not deleted by SQL: remove them under Storage afterwards if needed.
DO $cleanup$
DECLARE
    v_apply BOOLEAN := FALSE;  -- <<< set to TRUE to really delete
    v_keep TEXT[] := ARRAY['admin@sapati.test', 'renter1@sapati.test', 'renter2@sapati.test',
                           'renter3@sapati.test', 'borrower@sapati.test'];
    n_users INT; n_items INT; n_bookings INT; v_names TEXT;
    v_tables TEXT[] := ARRAY['terms_acceptances', 'booking_terms', 'booking_cases', 'booking_handover_codes',
        'booking_payments', 'damage_reports', 'handover_records', 'receipt_confirmations', 'ledger_entries',
        'notifications', 'reviews', 'bookings', 'favourites', 'reports', 'items', 'kyc_submissions',
        'idempotency_keys', 'profile_private', 'audit_log', 'profiles'];
    t TEXT;
BEGIN
    -- The app's guards (records are immutable, audit is append-only) are switched off for THIS transaction only,
    -- so finished bookings can be removed. Foreign keys stay enforced. They are switched back on at the end, and a
    -- dry run or any error rolls this back too.
    FOREACH t IN ARRAY v_tables LOOP
        EXECUTE format('ALTER TABLE public.%I DISABLE TRIGGER USER', t);
    END LOOP;
    CREATE TEMP TABLE cl_users ON COMMIT DROP AS
        SELECT p.id FROM public.profiles p JOIN auth.users u ON u.id = p.id
        WHERE p.role <> 'admin'
          AND lower(coalesce(u.email, '')) <> ALL (v_keep)
          AND length(btrim(coalesce(p.display_name, ''))) < 2;

    CREATE TEMP TABLE cl_items ON COMMIT DROP AS
        SELECT i.id FROM public.items i
        WHERE i.lender_id IN (SELECT id FROM cl_users)
           OR length(btrim(coalesce(i.description, ''))) = 0
           OR cardinality(i.photo_paths) = 0
           OR i.category IS NULL OR i.condition IS NULL OR i.declared_value IS NULL;

    CREATE TEMP TABLE cl_bookings ON COMMIT DROP AS
        SELECT b.id FROM public.bookings b
        WHERE b.borrower_id IN (SELECT id FROM cl_users)
           OR b.lender_id IN (SELECT id FROM cl_users)
           OR b.item_id IN (SELECT id FROM cl_items);

    SELECT count(*) INTO n_users FROM cl_users;
    SELECT count(*) INTO n_items FROM cl_items;
    SELECT count(*) INTO n_bookings FROM cl_bookings;
    SELECT string_agg(coalesce(u.email, u.id::TEXT), ', ' ORDER BY u.email) INTO v_names
        FROM auth.users u WHERE u.id IN (SELECT id FROM cl_users);

    -- Everything hanging off the bookings.
    DELETE FROM public.terms_acceptances
        WHERE booking_id IN (SELECT id FROM public.booking_terms WHERE booking_id IN (SELECT id FROM cl_bookings))
           OR user_id IN (SELECT id FROM cl_users);
    DELETE FROM public.booking_terms WHERE booking_id IN (SELECT id FROM cl_bookings);
    DELETE FROM public.booking_cases WHERE booking_id IN (SELECT id FROM cl_bookings);
    DELETE FROM public.booking_handover_codes WHERE booking_id IN (SELECT id FROM cl_bookings);
    DELETE FROM public.booking_payments
        WHERE booking_id IN (SELECT id FROM cl_bookings) OR submitted_by IN (SELECT id FROM cl_users);
    DELETE FROM public.damage_reports
        WHERE booking_id IN (SELECT id FROM cl_bookings) OR reported_by IN (SELECT id FROM cl_users);
    DELETE FROM public.handover_records
        WHERE booking_id IN (SELECT id FROM cl_bookings) OR recorded_by IN (SELECT id FROM cl_users);
    DELETE FROM public.receipt_confirmations
        WHERE booking_id IN (SELECT id FROM cl_bookings) OR user_id IN (SELECT id FROM cl_users);
    DELETE FROM public.ledger_entries
        WHERE booking_id IN (SELECT id FROM cl_bookings) OR user_id IN (SELECT id FROM cl_users);
    DELETE FROM public.notifications
        WHERE booking_id IN (SELECT id FROM cl_bookings) OR user_id IN (SELECT id FROM cl_users);
    DELETE FROM public.reviews
        WHERE booking_id IN (SELECT id FROM cl_bookings)
           OR reviewer_id IN (SELECT id FROM cl_users) OR target_user_id IN (SELECT id FROM cl_users);
    DELETE FROM public.bookings WHERE id IN (SELECT id FROM cl_bookings);

    -- Listings.
    DELETE FROM public.favourites
        WHERE item_id IN (SELECT id FROM cl_items) OR user_id IN (SELECT id FROM cl_users);
    DELETE FROM public.reports
        WHERE item_id IN (SELECT id FROM cl_items)
           OR reporter_id IN (SELECT id FROM cl_users) OR reported_user_id IN (SELECT id FROM cl_users);
    DELETE FROM public.items WHERE id IN (SELECT id FROM cl_items);  -- item_pickup_details cascade

    -- The accounts themselves. Reviewer columns only ever hold admins, cleared anyway for safety.
    UPDATE public.booking_cases SET opened_by = NULL WHERE opened_by IN (SELECT id FROM cl_users);
    UPDATE public.booking_cases SET escalated_by = NULL WHERE escalated_by IN (SELECT id FROM cl_users);
    UPDATE public.booking_cases SET resolved_by = NULL WHERE resolved_by IN (SELECT id FROM cl_users);
    UPDATE public.booking_payments SET reviewed_by = NULL WHERE reviewed_by IN (SELECT id FROM cl_users);
    UPDATE public.kyc_submissions SET reviewed_by = NULL WHERE reviewed_by IN (SELECT id FROM cl_users);
    UPDATE public.reports SET resolved_by = NULL WHERE resolved_by IN (SELECT id FROM cl_users);
    DELETE FROM public.kyc_submissions WHERE user_id IN (SELECT id FROM cl_users);
    DELETE FROM public.idempotency_keys WHERE user_id IN (SELECT id FROM cl_users);
    DELETE FROM public.profile_private WHERE user_id IN (SELECT id FROM cl_users);
    DELETE FROM public.audit_log WHERE actor_id IN (SELECT id FROM cl_users);
    DELETE FROM auth.users WHERE id IN (SELECT id FROM cl_users);  -- profiles cascade

    FOREACH t IN ARRAY v_tables LOOP
        EXECUTE format('ALTER TABLE public.%I ENABLE TRIGGER USER', t);
    END LOOP;

    IF NOT v_apply THEN
        RAISE EXCEPTION 'DRY RUN (nothing changed): would remove % account(s) [%], % listing(s), % booking(s). Set v_apply := TRUE to delete.',
            n_users, coalesce(v_names, 'none'), n_items, n_bookings;
    END IF;
    RAISE NOTICE 'Removed % account(s) [%], % listing(s), % booking(s).',
        n_users, coalesce(v_names, 'none'), n_items, n_bookings;
END;
$cleanup$;

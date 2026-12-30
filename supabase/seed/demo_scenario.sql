-- DEMO SCENARIO for the demo project, the rehearsal and the backup screen recording. Fake people only.
--
-- Run AFTER seed.sql and demo_seed.sql, with the demo accounts created (tools/create_demo_users.mjs, or by hand as
-- described in demo_seed.sql; borrower@sapati.test is required here). Paste into the SQL editor and run once.
-- Every step goes through the same RPCs the apps call (the script only sets whose turn it is), so every rule,
-- snapshot, terms tick, ledger line and notification is real. It creates six bookings by Bikash (the demo
-- Renter), one at each stage, so every admin queue and every booking screen has something to show:
--   1. Pay now            PlayStation 5          awaiting_payment     (Renter: pay with the terms tick)
--   2. Verify payment     Canon EOS 90D          payment_submitted    (Admin: Payment verification)
--   3. Handover           Epson Projector        payment_verified     (Renter: code; Owner: handover)
--   4. Settle             Bosch Drill Set        returned, no issues  (Admin: Settlement)
--   5. Damage dispute     Yamaha F310 Guitar     returned + damage    (Admin: Disputes)
--   6. Completed          4-Person Tent          completed, rated     (Ledger due, both ratings)
-- The handover, payment and damage photos are database rows only (no files): the admin screens show a grey
-- placeholder for them. Dates are 20 to 60 days ahead so nothing expires or turns overdue during the demo week.
-- Safe to run twice: it stops if the scenario is already there. To start over, use a fresh demo project.
DO $scenario$
DECLARE
    v_admin UUID; v_b UUID; v_id UUID; v_code TEXT; v_path TEXT; v_status TEXT;
    rec RECORD;
BEGIN
    SELECT id INTO v_admin FROM auth.users WHERE email = 'admin@sapati.test';
    SELECT id INTO v_b FROM auth.users WHERE email = 'borrower@sapati.test';
    IF v_admin IS NULL OR v_b IS NULL THEN
        RAISE EXCEPTION 'Create admin@sapati.test and borrower@sapati.test first, then run demo_seed.sql';
    END IF;
    IF EXISTS (SELECT 1 FROM public.bookings WHERE borrower_id = v_b AND start_date >= CURRENT_DATE + 20) THEN
        RAISE NOTICE 'Demo scenario already present: nothing done.';
        RETURN;
    END IF;
    UPDATE public.profiles SET kyc_status = 'verified' WHERE id = v_b AND kyc_status <> 'verified';
    INSERT INTO public.profile_private(user_id, phone, area)
        VALUES (v_b, '9800000099', 'kathmandu') ON CONFLICT (user_id) DO NOTHING;
    INSERT INTO public.profile_private(user_id)
        SELECT DISTINCT lender_id FROM public.items ON CONFLICT (user_id) DO NOTHING;
    -- Phones are ten digits (97/98 prefix) and unique per account.
    UPDATE public.profile_private SET phone = coalesce(phone, '9800' || lpad((abs(hashtext(user_id::TEXT)) % 1000000)::TEXT, 6, '0'))
        WHERE user_id IN (SELECT lender_id FROM public.items);

    FOR rec IN SELECT * FROM (VALUES
        (1, 'PlayStation 5 Console', 20, 22, 'awaiting_payment'),
        (2, 'Canon EOS 90D with 18-135mm lens', 25, 26, 'payment_submitted'),
        (3, 'Epson Full HD Projector', 30, 31, 'payment_verified'),
        (4, 'Bosch Cordless Drill Set', 35, 37, 'returned'),
        (5, 'Yamaha F310 Acoustic Guitar', 40, 42, 'damage'),
        (6, '4-Person Camping Tent', 50, 52, 'completed')
    ) AS t(n, title, start_in, end_in, target) ORDER BY n
    LOOP
        -- Request (Renter).
        PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', v_b, 'role', 'authenticated')::TEXT, TRUE);
        v_id := (public.create_booking_request(
            (SELECT id FROM public.items WHERE title = rec.title AND deleted_at IS NULL LIMIT 1),
            CURRENT_DATE + rec.start_in, CURRENT_DATE + rec.end_in)->>'id')::UUID;

        -- Accept with the renter terms tick (Owner), approve if auto-approval is off (Admin).
        PERFORM set_config('request.jwt.claims', jsonb_build_object('sub',
            (SELECT lender_id FROM public.bookings WHERE id = v_id), 'role', 'authenticated')::TEXT, TRUE);
        PERFORM public.renter_decide_booking(v_id, TRUE, TRUE, (SELECT terms_document_id FROM public.booking_terms
            WHERE booking_id = v_id AND audience = 'renter'), NULL, 'demo-scenario');
        SELECT status INTO v_status FROM public.bookings WHERE id = v_id;
        IF v_status = 'renter_accepted' THEN
            PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', v_admin, 'role', 'authenticated')::TEXT, TRUE);
            PERFORM public.admin_approve_order(v_id, TRUE);
        END IF;
        CONTINUE WHEN rec.target = 'awaiting_payment';

        -- Pay with the borrower terms tick (Renter).
        PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', v_b, 'role', 'authenticated')::TEXT, TRUE);
        PERFORM public.set_booking_delivery(v_id, 'Lazimpat, Kathmandu (demo)', 27.7223, 85.3240);
        v_path := v_b::TEXT || '/' || v_id::TEXT || '/demo-proof.jpg';
        INSERT INTO storage.objects(bucket_id, name) VALUES ('payment-proof', v_path) ON CONFLICT DO NOTHING;
        PERFORM public.submit_payment_proof(v_id, TRUE, (SELECT terms_document_id FROM public.booking_terms
            WHERE booking_id = v_id AND audience = 'borrower'), v_path, 'ESW-DEMO-' || rec.n, 'esewa', 'demo-scenario');
        CONTINUE WHEN rec.target = 'payment_submitted';

        -- Verify the exact amount (Admin).
        PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', v_admin, 'role', 'authenticated')::TEXT, TRUE);
        PERFORM public.admin_verify_payment(v_id, TRUE,
            (SELECT (rental_fee + deposit_amount)::INTEGER FROM public.bookings WHERE id = v_id));
        CONTINUE WHEN rec.target = 'payment_verified';

        -- Handover with the Renter's code and the evidence (Owner); receipt confirmed (Renter).
        PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', v_b, 'role', 'authenticated')::TEXT, TRUE);
        v_code := public.get_handover_code(v_id)->>'code';
        PERFORM set_config('request.jwt.claims', jsonb_build_object('sub',
            (SELECT lender_id FROM public.bookings WHERE id = v_id), 'role', 'authenticated')::TEXT, TRUE);
        v_path := (SELECT lender_id FROM public.bookings WHERE id = v_id)::TEXT || '/' || v_id::TEXT || '/';
        INSERT INTO storage.objects(bucket_id, name) SELECT 'handover', v_path || f
            FROM unnest(ARRAY['item1.jpg', 'face.jpg', 'id.jpg', 'return1.jpg', 'damage1.jpg']) f ON CONFLICT DO NOTHING;
        PERFORM public.record_handover(v_id, v_code, ARRAY[v_path || 'item1.jpg'],
            '{"item_matches_listing":true,"accessories_present":true,"id_matches_name":true}'::JSONB,
            v_path || 'face.jpg', v_path || 'id.jpg');
        PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', v_b, 'role', 'authenticated')::TEXT, TRUE);
        PERFORM public.confirm_receipt(v_id, TRUE);

        -- Return (Owner): no issues, or a damage report.
        PERFORM set_config('request.jwt.claims', jsonb_build_object('sub',
            (SELECT lender_id FROM public.bookings WHERE id = v_id), 'role', 'authenticated')::TEXT, TRUE);
        IF rec.target = 'damage' THEN
            PERFORM public.record_return(v_id, ARRAY[v_path || 'return1.jpg'], FALSE, 'Crack on the guitar neck.');
            PERFORM public.report_damage(v_id, 'Crack on the neck near the headstock; needs a luthier repair.',
                ARRAY[v_path || 'damage1.jpg'], 4000);
            CONTINUE;
        END IF;
        PERFORM public.record_return(v_id, ARRAY[v_path || 'return1.jpg'], TRUE);
        CONTINUE WHEN rec.target = 'returned';

        -- Settle (Admin) and rate (both).
        PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', v_admin, 'role', 'authenticated')::TEXT, TRUE);
        PERFORM public.settle_booking(v_id);
        PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', v_b, 'role', 'authenticated')::TEXT, TRUE);
        PERFORM public.submit_review(v_id, 5, 'Tent was clean and complete. Easy pickup in Thamel.');
        PERFORM set_config('request.jwt.claims', jsonb_build_object('sub',
            (SELECT lender_id FROM public.bookings WHERE id = v_id), 'role', 'authenticated')::TEXT, TRUE);
        PERFORM public.submit_review(v_id, 5, 'Returned on time and dry. Recommended.');
    END LOOP;
    PERFORM set_config('request.jwt.claims', '', TRUE);
    RAISE NOTICE 'Demo scenario created: 6 bookings for borrower@sapati.test.';
END;
$scenario$;

-- What was created (run on its own to check).
SELECT i.title, b.status, b.start_date, b.end_date, b.rental_fee + b.deposit_amount AS borrower_pays
FROM public.bookings b JOIN public.items i ON i.id = b.item_id
JOIN auth.users u ON u.id = b.borrower_id AND u.email = 'borrower@sapati.test'
WHERE b.start_date >= CURRENT_DATE + 20
ORDER BY b.start_date;

-- Fills a throw-away database with the amount of data the first goal needs, for speed_check.py.
-- With scale 1: 100,000 accounts, 50,000 listings, 200,000 bookings, 500,000 notifications.
-- Never run it against a real project: triggers and foreign keys are switched off while it runs.
\set ON_ERROR_STOP on
SELECT set_config('session_replication_role', 'replica', FALSE);

-- Two fixed people the timings are taken as: an admin, and somebody who both lends and takes a lot.
INSERT INTO public.profiles (id, display_name, role, kyc_status) VALUES
    ('5eed0000-0000-4000-8000-00000000000a', 'Speed Admin', 'admin', 'verified'),
    ('5eed0000-0000-4000-8000-000000000001', 'Speed User', 'user', 'verified');

INSERT INTO public.profiles (id, display_name, kyc_status, created_at)
SELECT gen_random_uuid(), 'Load ' || g, CASE WHEN g % 100 = 0 THEN 'pending' ELSE 'verified' END,
    NOW() - random() * INTERVAL '300 days' FROM generate_series(1, 100000 * :scale) g;
CREATE TEMP TABLE u AS SELECT id, row_number() OVER () AS n FROM public.profiles WHERE display_name LIKE 'Load %';
CREATE INDEX ON u (n);
ANALYZE u;
INSERT INTO public.profile_private (user_id, phone)
SELECT id, '98' || lpad(n::TEXT, 8, '0') FROM u ON CONFLICT DO NOTHING;
INSERT INTO public.kyc_submissions (user_id, id_path, face_path, submitted_at)
SELECT id, id || '/id.jpg', id || '/face.jpg', NOW() - random() * INTERVAL '30 days'
FROM public.profiles WHERE kyc_status = 'pending' AND display_name LIKE 'Load %';

INSERT INTO public.items (lender_id, title, description, daily_rate, declared_value, pickup_area, status, category,
    condition, photo_paths, created_at)
SELECT CASE WHEN g % 250 = 0 THEN '5eed0000-0000-4000-8000-000000000001' ELSE u.id END,
    (ARRAY['Camera', 'Tent', 'Drill', 'Bicycle', 'Guitar', 'Projector', 'Speaker', 'Ladder'])[1 + g % 8] || ' ' || g,
    'Load item', 100 + 10 * (g % 500), 5000 + 10 * (g % 9000), (ARRAY['Kathmandu', 'Lalitpur', 'Bhaktapur'])[1 + g % 3],
    'active', (ARRAY['Electronics', 'Outdoor', 'Tools', 'Sports', 'Music'])[1 + g % 5], 'Good', ARRAY['x/1.jpg'],
    NOW() - random() * INTERVAL '300 days'
FROM generate_series(1, 50000 * :scale) g JOIN u ON u.n = 1 + (g * 7) % (100000 * :scale);
CREATE TEMP TABLE it AS SELECT id, lender_id, daily_rate AS rate, declared_value AS declared, row_number() OVER () AS n
    FROM public.items WHERE description = 'Load item';
CREATE INDEX ON it (n);
ANALYZE it;

-- Four rounds of bookings for every listing. Round 0 is around today, and one in twelve of it is still running.
INSERT INTO public.bookings (item_id, lender_id, borrower_id, start_date, end_date, commission_rate, deposit_rate, status,
    created_at, updated_at, agreed_daily_rate, declared_value_snapshot, rental_fee, deposit_amount, commission_amount,
    lender_earning, snapshot_recorded_at, returned_at)
SELECT it.id, it.lender_id, b.who, b.day, b.day + 2, 0.1, 0.2, b.status, b.at, b.at + INTERVAL '3 days', it.rate, it.declared,
    3 * it.rate, 0.2 * it.declared, 0.3 * it.rate, 2.7 * it.rate, b.at,
    CASE WHEN b.status IN ('returned', 'completed') THEN (b.day + 2)::TIMESTAMP AT TIME ZONE 'Asia/Kathmandu' + INTERVAL '12 hours' END
FROM (SELECT 1 + g % (50000 * :scale) AS item_n,
        CASE WHEN g % 251 = 0 THEN '5eed0000-0000-4000-8000-000000000001' ELSE u.id END AS who,
        current_date - (g / (50000 * :scale)) * 90 - (g % 7)::INTEGER AS day,
        CASE WHEN g < 50000 * :scale AND g % 12 = 0
            THEN (ARRAY['requested', 'renter_accepted', 'awaiting_payment', 'payment_submitted', 'payment_verified',
                'handed_over', 'returned', 'disputed'])[1 + (g / 12) % 8]
            ELSE (ARRAY['completed', 'cancelled', 'declined', 'expired', 'completed'])[1 + g % 5] END AS status,
        NOW() - (g / (50000 * :scale)) * INTERVAL '90 days' - random() * INTERVAL '20 days' AS at
    FROM generate_series(1, 200000 * :scale - 1) g JOIN u ON u.n = 1 + (g * 13) % (100000 * :scale)) b
JOIN it ON it.n = b.item_n WHERE it.lender_id <> b.who;

INSERT INTO public.booking_payments (booking_id, submitted_by, proof_path, reference, status, channel, submitted_at, reviewed_at)
SELECT id, borrower_id, borrower_id || '/' || id || '.jpg', 'REF' || left(id::TEXT, 8),
    CASE WHEN status = 'payment_submitted' THEN 'submitted' ELSE 'verified' END, 'bank', created_at + INTERVAL '1 day',
    CASE WHEN status <> 'payment_submitted' THEN created_at + INTERVAL '1 day 1 hour' END
FROM public.bookings WHERE status IN ('payment_submitted', 'payment_verified', 'handed_over', 'returned', 'completed', 'disputed')
    AND agreed_daily_rate IS NOT NULL AND id IN (SELECT b.id FROM public.bookings b JOIN it ON it.id = b.item_id);
INSERT INTO public.ledger_entries (booking_id, user_id, kind, amount, status, created_at, paid_at, reference)
SELECT b.id, CASE WHEN k.kind = 'lender_earning' THEN b.lender_id ELSE b.borrower_id END, k.kind,
    CASE WHEN k.kind = 'lender_earning' THEN b.lender_earning ELSE b.deposit_amount END,
    CASE WHEN b.created_at > NOW() - INTERVAL '25 days' THEN 'due' ELSE 'paid' END, b.updated_at,
    CASE WHEN b.created_at <= NOW() - INTERVAL '25 days' THEN b.updated_at + INTERVAL '1 day' END,
    CASE WHEN b.created_at <= NOW() - INTERVAL '25 days' THEN 'PAY' || left(b.id::TEXT, 8) END
FROM public.bookings b JOIN it ON it.id = b.item_id CROSS JOIN (VALUES ('lender_earning'), ('deposit_refund')) k (kind)
WHERE b.status = 'completed';
INSERT INTO public.handover_records (booking_id, stage, recorded_by, item_photo_paths, no_issues)
SELECT b.id, 'return', b.lender_id, ARRAY[b.id || '/r.jpg'], TRUE
FROM public.bookings b JOIN it ON it.id = b.item_id WHERE b.status IN ('returned', 'completed');
INSERT INTO public.reviews (booking_id, reviewer_id, target_user_id, comment, rating, reviewer_role, created_at)
SELECT b.id, b.borrower_id, b.lender_id, 'Good', 4, 'borrower', b.updated_at
FROM public.bookings b JOIN it ON it.id = b.item_id WHERE b.status = 'completed';
INSERT INTO public.reports (reporter_id, item_id, reason, created_at)
SELECT u.id, it.id, 'Load report', NOW() - random() * INTERVAL '300 days'
FROM generate_series(1, 5000 * :scale) g JOIN u ON u.n = g JOIN it ON it.n = g;
INSERT INTO public.notifications (user_id, event, created_at, read_at)
SELECT u.id, 'welcome', NOW() - random() * INTERVAL '300 days', CASE WHEN g % 3 > 0 THEN NOW() END
FROM generate_series(1, 500000 * :scale) g JOIN u ON u.n = 1 + g % (100000 * :scale);

SELECT set_config('session_replication_role', 'origin', FALSE);
VACUUM ANALYZE;

-- The reviews of one listing are found through its bookings. Without this index every open listing page read all bookings,
-- which the load test found (docs/operations/load-test.md). No rule and no function changes.
CREATE INDEX bookings_item ON public.bookings(item_id);

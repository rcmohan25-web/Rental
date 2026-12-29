import 'package:rental_core/rental_core.dart' show AppException, ListPage;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/json_helpers.dart';
import '../../models/models.dart';
import '../booking_repository.dart';
import 'supabase_helpers.dart';
import 'table_changes.dart';

/// Renter-side bookings. Writes go through RPCs only; reads use the participant RLS policy.
class SupabaseBookingRepository implements BookingRepository {
  SupabaseBookingRepository(this._client);

  final SupabaseClient _client;

  String _userId() {
    final id = _client.auth.currentUser?.id;
    if (id == null) {
      throw const AppException(
        'Please sign in to continue.',
        code: 'NOT_AUTHENTICATED',
      );
    }
    return id;
  }

  @override
  Future<Booking> createBookingRequest({
    required String itemId,
    required DateTime startDate,
    required DateTime endDate,
    required String idempotencyKey,
  }) =>
      guarded(() async {
        final result = await _client.rpc(
          'create_booking_request',
          params: {
            'p_item_id': itemId,
            'p_start_date': formatDate(startDate),
            'p_end_date': formatDate(endDate),
            'p_idempotency_key': idempotencyKey,
          },
        );
        return Booking.fromJson(asRow(result));
      });

  @override
  Future<Booking> cancelBooking(String bookingId, {String? reason}) =>
      guarded(() async {
        await _client.rpc(
          'cancel_booking',
          params: {'p_booking_id': bookingId, 'p_reason': reason},
        );
        return getBooking(bookingId);
      });

  @override
  Future<ListPage<Booking>> listMyBookings({int limit = ListPage.size}) =>
      guarded(() async {
        final rows = await _client
            .from('bookings')
            .select()
            .eq('borrower_id', _userId())
            .not('snapshot_recorded_at', 'is', null)
            .order('created_at', ascending: false)
            .order('id', ascending: false)
            .limit(limit + 1);
        final all = [for (final row in rows) Booking.fromJson(asRow(row))];
        return ListPage.part(all, null, limit);
      });

  @override
  Future<Booking> getBooking(String bookingId) => guarded(() async {
        final row = await _client
            .from('bookings')
            .select()
            .eq('id', bookingId)
            .maybeSingle();
        if (row == null) {
          throw const AppException('Not found.', code: 'NOT_ALLOWED');
        }
        return Booking.fromJson(asRow(row));
      });

  /// The list, then again whenever any of the Renter's bookings changes (Supabase Realtime;
  /// the `bookings` table is in the realtime publication since migration 20261127010100).
  @override
  Stream<ListPage<Booking>> watchMyBookings({
    int limit = ListPage.size,
  }) async* {
    yield await listMyBookings(limit: limit);
    await for (final _ in _changes('borrower_id', _userId())) {
      yield await listMyBookings(limit: limit);
    }
  }

  @override
  Stream<Booking?> watchMyBooking(String bookingId) async* {
    yield await _mine(bookingId);
    await for (final _ in _changes('id', bookingId)) {
      yield await _mine(bookingId);
    }
  }

  Stream<void> _changes(String column, String value) =>
      tableChanges(_client, table: 'bookings', column: column, value: value);

  Future<Booking?> _mine(String bookingId) => guarded(() async {
        final row = await _client
            .from('bookings')
            .select()
            .eq('id', bookingId)
            .eq('borrower_id', _userId())
            .maybeSingle();
        return row == null ? null : Booking.fromJson(asRow(row));
      });

  @override
  Future<List<DateRange>> blockedDates(String itemId) => guarded(() async {
        final result = asRow(
          await _client.rpc('get_blocked_dates', params: {'p_item_id': itemId}),
        );
        final ranges = <DateRange>[
          for (final r in (result['ranges'] as List? ?? const []))
            DateRange.fromJson(asRow(r)),
        ];
        // An overdue or disputed item is blocked from the given day on.
        final from = result['blocked_from'];
        if (from != null) {
          final start = parseDate(from);
          ranges.add(DateRange(start, start.add(const Duration(days: 400))));
        }
        return ranges;
      });
}

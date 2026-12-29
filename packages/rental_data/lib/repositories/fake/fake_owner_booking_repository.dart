import 'package:rental_core/rental_core.dart'
    show AppException, HonestyTexts, ListPage;

import '../../models/models.dart';
import '../owner_booking_repository.dart';
import 'fake_booking_store.dart';
import 'fake_data.dart';

/// In-memory Owner calls on the shared [FakeBookingStore]. The fake Owner is Prasanta, the
/// owner of items 1, 3, 8 and 11 in [FakeData].
class FakeOwnerBookingRepository implements OwnerBookingRepository {
  FakeOwnerBookingRepository({
    FakeBookingStore? store,
    this.currentUserId = FakeData.ownerPrasantaId,
    this.latency = Duration.zero,
  }) : store = store ?? FakeBookingStore() {
    this.store.ensureSeeded(DateTime.now());
  }

  final FakeBookingStore store;
  final String currentUserId;
  final Duration latency;

  Never _fail(String code) => throw AppException(code, code: code);

  Booking _mine(String bookingId) {
    final b = store.byId(bookingId);
    if (b.ownerId != currentUserId) _fail('NOT_ALLOWED');
    return b;
  }

  @override
  Future<ListPage<IncomingRequest>> listIncoming({
    Set<BookingStatus>? statuses,
    String? after,
    int limit = ListPage.size,
  }) async {
    await Future<void>.delayed(latency);
    final list = store.bookings
        .where((b) => b.ownerId == currentUserId)
        .where((b) => statuses?.contains(b.status) ?? true)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return ListPage.part([for (final b in list) _toRequest(b)], after, limit);
  }

  @override
  Future<IncomingRequest?> incoming(String bookingId) async {
    await Future<void>.delayed(latency);
    for (final b in store.bookings) {
      if (b.id == bookingId && b.ownerId == currentUserId) return _toRequest(b);
    }
    return null;
  }

  IncomingRequest _toRequest(Booking b) => IncomingRequest(
        booking: b,
        itemTitle: _title(b.itemId),
        renterFirstName: 'Bikash',
      );

  String _title(String itemId) {
    final matches = FakeData.items.where((i) => i.id == itemId);
    return matches.isEmpty ? 'Item' : matches.first.title;
  }

  @override
  Future<TermsDocument> ownerTerms(String bookingId) async {
    await Future<void>.delayed(latency);
    _mine(bookingId);
    return TermsDocument(
      id: 'fake-terms-owner',
      title: 'renter terms',
      version: '1',
      body: '${HonestyTexts.termsTemplate}\n\n'
          'You describe the item honestly and hand it over only against the '
          'handover code.\n\n${HonestyTexts.idMisuseWarning}',
      status: TermsStatus.published,
      audience: TermsAudience.owner,
      createdAt: DateTime.utc(2026, 11, 1),
      publishedAt: DateTime.utc(2026, 11, 1),
    );
  }

  @override
  Future<void> accept({
    required String bookingId,
    required String termsId,
    required bool termsAccepted,
    required String appVersion,
  }) async {
    await Future<void>.delayed(latency);
    final b = _mine(bookingId);
    if (b.status != BookingStatus.requested) _fail('INVALID_STATE');
    if (!termsAccepted) _fail('TERMS_NOT_ACCEPTED');
    if (appVersion.trim().isEmpty) _fail('INVALID_VALUE');
    store.replace(b.copyWith(status: BookingStatus.ownerAccepted));
    // Same as the server: pending requests for overlapping dates are declined.
    for (final other in List<Booking>.of(store.bookings)) {
      if (other.id != b.id &&
          other.itemId == b.itemId &&
          other.status == BookingStatus.requested &&
          DateRange(other.startDate, other.endDate)
              .overlaps(b.startDate, b.endDate)) {
        store.replace(
          other.copyWith(
            status: BookingStatus.declined,
            declineReason: 'dates_taken',
          ),
        );
      }
    }
  }

  @override
  Future<void> decline(String bookingId, {String? reason}) async {
    await Future<void>.delayed(latency);
    final b = _mine(bookingId);
    if (b.status != BookingStatus.requested) _fail('INVALID_STATE');
    store.replace(
      b.copyWith(
        status: BookingStatus.declined,
        declineReason:
            (reason == null || reason.trim().isEmpty) ? null : reason.trim(),
      ),
    );
  }
}

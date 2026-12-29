import 'dart:async';

import 'package:rental_core/rental_core.dart'
    show AppException, ListPage, Money;

import '../../models/models.dart';
import '../booking_repository.dart';
import '../item_repository.dart';
import '../settings_repository.dart';
import 'fake_booking_store.dart';
import 'fake_data.dart';

/// In-memory bookings that apply the same checks as `create_booking_request`
/// (docs/api-contract.md section 6.1), so screens can be built and tested
/// before the database exists. The bookings live in a
/// [FakeBookingStore] that the Owner and admin fakes share.
class FakeBookingRepository implements BookingRepository {
  FakeBookingRepository({
    required this.items,
    required this.settings,
    this.currentUserId = FakeData.renterId,
    this.kycStatus = KycStatus.verified,
    List<Booking>? seedBookings,
    DateTime Function()? clock,
    this.latency = Duration.zero,
    FakeBookingStore? store,
  })  : _clock = clock ?? DateTime.now,
        _store = store ?? FakeBookingStore() {
    _store.ensureSeeded(_clock(), seed: seedBookings);
  }

  final ItemRepository items;
  final SettingsRepository settings;

  /// The signed-in Renter.
  final String currentUserId;

  /// Set to [KycStatus.none] to see KYC_REQUIRED.
  final KycStatus kycStatus;
  final Duration latency;
  final DateTime Function() _clock;
  final FakeBookingStore _store;

  List<Booking> get _bookings => _store.bookings;

  @override
  Future<Booking> createBookingRequest({
    required String itemId,
    required DateTime startDate,
    required DateTime endDate,
    required String idempotencyKey,
  }) async {
    await Future<void>.delayed(latency);

    // Same key from the same Renter returns the original booking.
    for (final b in _bookings) {
      if (b.renterId == currentUserId && b.idempotencyKey == idempotencyKey) {
        return b;
      }
    }
    final marketplace = _store.marketplace;
    if (marketplace.mode != MarketplaceMode.managedRental) {
      _fail('MODE_NOT_ACTIVE');
    }
    if (kycStatus == KycStatus.none) _fail('KYC_REQUIRED');

    final Item item;
    try {
      item = await items.getItem(itemId);
    } on AppException {
      _fail('ITEM_UNAVAILABLE');
    }
    if (item.ownerId == currentUserId) _fail('OWN_ITEM');
    if (_store.isBlocked(currentUserId, item.ownerId)) {
      _fail('ITEM_UNAVAILABLE');
    }

    final today = _dateOnly(_clock());
    final start = _dateOnly(startDate);
    final end = _dateOnly(endDate);
    if (start.isBefore(today) || end.isBefore(start)) _fail('INVALID_DATES');

    final blocked = await blockedDates(itemId);
    if (blocked.any((r) => r.overlaps(start, end))) _fail('DATES_TAKEN');

    final duplicate = _bookings.any(
      (b) =>
          b.itemId == itemId &&
          b.renterId == currentUserId &&
          b.status == BookingStatus.requested &&
          DateRange(b.startDate, b.endDate).overlaps(start, end),
    );
    if (duplicate) _fail('DUPLICATE_REQUEST');

    final s = await settings.getSettings();
    final minDeposit = s.minDepositAmount ?? 0;
    final amounts = Money.breakdown(
      start: start,
      end: end,
      dailyPrice: item.dailyPrice,
      declaredValue: item.declaredValue,
      depositRateBps: s.depositRateBps,
      commissionRateBps: s.commissionRateBps,
      minDepositAmount: minDeposit,
      deliveryFee: item.deliveryFee,
    );
    final now = _clock().toUtc();
    final booking = Booking(
      id: _store.nextId(),
      itemId: item.id,
      ownerId: item.ownerId,
      renterId: currentUserId,
      startDate: start,
      endDate: end,
      status: BookingStatus.requested,
      days: amounts.days,
      dailyPrice: item.dailyPrice,
      declaredValue: item.declaredValue,
      rentalFee: amounts.rentalFee,
      deposit: amounts.deposit,
      commissionRateBps: s.commissionRateBps,
      depositRateBps: s.depositRateBps,
      minDepositAmount: minDeposit,
      commissionAmount: amounts.commission,
      ownerEarning: amounts.ownerEarning,
      lateFeeMultiplierX100: s.lateFeeMultiplierX100,
      returnGraceHours: s.returnGraceHours,
      termsVersionIds: FakeData.termsVersionIds,
      idempotencyKey: idempotencyKey,
      createdAt: now,
      updatedAt: now,
      deliveryFee: amounts.deliveryFee,
      marketplaceVersion: marketplace.version,
    );
    _store.add(booking);
    return booking;
  }

  @override
  Future<Booking> cancelBooking(String bookingId, {String? reason}) async {
    await Future<void>.delayed(latency);
    final index = _bookings.indexWhere((b) => b.id == bookingId);
    if (index == -1 || _bookings[index].renterId != currentUserId) {
      _fail('NOT_ALLOWED');
    }
    final current = _bookings[index];
    if (!current.status.renterCanCancel) _fail('INVALID_STATE');
    final updated = current.copyWith(
      status: BookingStatus.cancelled,
      updatedAt: _clock().toUtc(),
    );
    _store.replace(updated);
    return updated;
  }

  @override
  Future<ListPage<Booking>> listMyBookings({int limit = ListPage.size}) async {
    await Future<void>.delayed(latency);
    return ListPage.part(_mine(), null, limit);
  }

  @override
  Future<Booking> getBooking(String bookingId) async {
    await Future<void>.delayed(latency);
    for (final b in _bookings) {
      final isParty = b.renterId == currentUserId || b.ownerId == currentUserId;
      if (b.id == bookingId && isParty) return b;
    }
    _fail('NOT_ALLOWED');
  }

  @override
  Stream<ListPage<Booking>> watchMyBookings({
    int limit = ListPage.size,
  }) async* {
    yield ListPage.part(_mine(), null, limit);
    yield* _store.changes.map((_) => ListPage.part(_mine(), null, limit));
  }

  @override
  Stream<Booking?> watchMyBooking(String bookingId) async* {
    Booking? find() {
      for (final b in _mine()) {
        if (b.id == bookingId) return b;
      }
      return null;
    }

    yield find();
    yield* _store.changes.map((_) => find());
  }

  @override
  Future<List<DateRange>> blockedDates(String itemId) async {
    await Future<void>.delayed(latency);
    return [
      for (final b in _bookings)
        if (b.itemId == itemId && b.status.blocksDates)
          DateRange(b.startDate, b.endDate),
    ];
  }

  /// Test helper: stop the store's change stream.
  Future<void> dispose() => _store.close();

  List<Booking> _mine() {
    final mine = _bookings.where((b) => b.renterId == currentUserId).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return mine;
  }

  DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  /// The message is the code; screens map the code to friendly text.
  Never _fail(String code) => throw AppException(code, code: code);
}

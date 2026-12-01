import 'dart:async';

import 'package:rental_core/rental_core.dart' show AppException, Money;

import '../../models/models.dart';
import 'fake_data.dart';

/// The latest payment of one fake booking.
class FakePaymentRow {
  FakePaymentRow({
    required this.channel,
    required this.reference,
    required this.submittedAt,
    this.status = PaymentStatus.submitted,
    this.reason,
    this.amountReceived,
  });

  String channel;
  String reference;
  DateTime submittedAt;
  PaymentStatus status;
  String? reason;
  int? amountReceived;
}

/// The in-memory "database" shared by the booking fakes of the Borrower, the Renter and the
/// admin, so a request can be followed from the first tap to a verified payment without a
/// server. Fake data only.
class FakeBookingStore {
  final List<Booking> bookings = [];
  final Map<String, FakePaymentRow> payments = {};
  final Map<String, String> handoverCodes = {};
  bool _seeded = false;
  bool _adminDemo = false;
  int _counter = 0;
  final StreamController<void> _changes = StreamController<void>.broadcast();

  /// Fires after every change.
  Stream<void> get changes => _changes.stream;

  /// The first caller decides the seed; later calls do nothing.
  void ensureSeeded(DateTime today, {List<Booking>? seed}) {
    if (_seeded) return;
    _seeded = true;
    bookings.addAll(seed ?? FakeData.seedBookings(today));
  }

  /// Two orders for the admin screens: one waiting for approval, one with a payment to check.
  void ensureAdminDemo(DateTime today) {
    if (_adminDemo) return;
    _adminDemo = true;
    bookings.add(
      _demo(
        'demo-accepted',
        FakeData.items[1],
        BookingStatus.renterAccepted,
        today,
        12,
      ),
    );
    final paid = _demo(
      'demo-paid',
      FakeData.items[2],
      BookingStatus.paymentSubmitted,
      today,
      15,
    );
    bookings.add(paid);
    payments[paid.id] = FakePaymentRow(
      channel: 'esewa',
      reference: 'ESW-DEMO-1',
      submittedAt: DateTime.now().toUtc(),
    );
  }

  String nextId() => 'fake-booking-${++_counter}';

  void add(Booking booking) {
    bookings.add(booking);
    notify();
  }

  void replace(Booking updated) {
    final index = bookings.indexWhere((b) => b.id == updated.id);
    if (index == -1) return;
    bookings[index] = updated;
    notify();
  }

  Booking byId(String id) => bookings.firstWhere(
        (b) => b.id == id,
        orElse: () =>
            throw const AppException('Not found.', code: 'NOT_ALLOWED'),
      );

  /// A fake six-digit code, stable for one booking.
  String codeFor(String bookingId) =>
      (100000 + bookingId.hashCode.abs() % 900000).toString();

  void notify() {
    if (!_changes.isClosed) _changes.add(null);
  }

  Future<void> close() => _changes.close();

  static Booking _demo(
    String id,
    Item item,
    BookingStatus status,
    DateTime today,
    int offsetDays,
  ) {
    final start = DateTime(today.year, today.month, today.day + offsetDays);
    final end = DateTime(start.year, start.month, start.day + 1);
    final m = Money.breakdown(
      start: start,
      end: end,
      dailyPrice: item.dailyPrice,
      declaredValue: item.declaredValue,
      depositRateBps: 2000,
      commissionRateBps: 1000,
    );
    final now = DateTime.utc(today.year, today.month, today.day);
    return Booking(
      id: id,
      itemId: item.id,
      lenderId: item.lenderId,
      borrowerId: FakeData.otherBorrowerId,
      startDate: start,
      endDate: end,
      status: status,
      days: m.days,
      dailyPrice: item.dailyPrice,
      declaredValue: item.declaredValue,
      rentalFee: m.rentalFee,
      deposit: m.deposit,
      commissionRateBps: 1000,
      depositRateBps: 2000,
      commissionAmount: m.commission,
      renterEarning: m.renterEarning,
      termsVersionIds: FakeData.termsVersionIds,
      createdAt: now,
      updatedAt: now,
    );
  }
}

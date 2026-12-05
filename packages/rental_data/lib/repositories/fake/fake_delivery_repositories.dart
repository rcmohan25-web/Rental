import 'package:rental_core/rental_core.dart' show AppException;

import '../../models/models.dart';
import '../auto_accept_repository.dart';
import '../delivery_repository.dart';
import 'fake_booking_store.dart';

const Set<BookingStatus> _editable = {
  BookingStatus.requested,
  BookingStatus.renterAccepted,
  BookingStatus.awaitingPayment,
};

const Set<BookingStatus> _unlocked = {
  BookingStatus.paymentVerified,
  BookingStatus.handedOver,
  BookingStatus.returned,
  BookingStatus.completed,
  BookingStatus.disputed,
};

/// Delivery addresses offline, with the same rules as the Build 1.4 RPCs. Fake data only.
class FakeDeliveryRepository implements DeliveryRepository {
  FakeDeliveryRepository({required this.store, this.latency = Duration.zero});

  final FakeBookingStore store;
  final Duration latency;

  /// The signed-in Borrower of the fake session (the fakes have one).
  DeliveryAddress? saved;
  final Map<String, DeliveryAddress> byBooking = {};

  Never _fail(String code) => throw AppException(code, code: code);

  void _check(DeliveryAddress a) {
    if (a.address.trim().length < 5 ||
        a.address.trim().length > 300 ||
        !DeliveryAddress.pinIsValid(a.latitude, a.longitude) ||
        (a.note?.length ?? 0) > 200) {
      _fail('INVALID_VALUE');
    }
  }

  @override
  Future<DeliveryAddress?> myAddress() async {
    await Future<void>.delayed(latency);
    return saved;
  }

  @override
  Future<DeliveryAddress> saveMyAddress(DeliveryAddress address) async {
    await Future<void>.delayed(latency);
    _check(address);
    saved = address;
    return address;
  }

  @override
  Future<BookingDelivery> bookingDelivery(String bookingId) async {
    await Future<void>.delayed(latency);
    final b = store.byId(bookingId);
    // New fake bookings start with the saved address, like create_booking_request.
    final a = byBooking[bookingId] ?? saved;
    if (a != null) byBooking[bookingId] = a;
    return BookingDelivery(
      bookingId: bookingId,
      deliveryFee: b.deliveryFee,
      hasAddress: a != null,
      unlocked: _unlocked.contains(b.status),
      address: a,
    );
  }

  @override
  Future<BookingDelivery> setBookingDelivery(
    String bookingId,
    DeliveryAddress address, {
    bool saveAsDefault = false,
  }) async {
    await Future<void>.delayed(latency);
    final b = store.byId(bookingId);
    if (!_editable.contains(b.status)) _fail('INVALID_STATE');
    _check(address);
    byBooking[bookingId] = address;
    if (saveAsDefault) saved = address;
    return bookingDelivery(bookingId);
  }
}

/// Auto-accept offline. The fake Renter's ID counts as verified and eSewa as on. Fake data only.
class FakeAutoAcceptRepository implements AutoAcceptRepository {
  FakeAutoAcceptRepository({
    required this.listingIds,
    this.latency = Duration.zero,
    this.kycVerified = true,
    this.gatewayOn = true,
  });

  /// Reads the fake Renter's listings (id and title) when asked.
  final List<({String id, String title, String status})> Function() listingIds;
  final Duration latency;
  bool kycVerified;
  bool gatewayOn;
  bool termsAccepted = false;
  final Set<String> enabled = {};

  static const String termsId = 'fake-terms-renter';

  Never _fail(String code) => throw AppException(code, code: code);

  AutoAcceptStatus _status() => AutoAcceptStatus(
        termsId: termsId,
        termsVersion: '1',
        termsBody: 'Prototype renter terms, not legal advice. Fake data.',
        termsAccepted: termsAccepted,
        kycVerified: kycVerified,
        gatewayOn: gatewayOn,
        holdMinutes: 30,
        listings: [
          for (final l in listingIds())
            AutoAcceptListing(
              itemId: l.id,
              title: l.title,
              autoAccept: enabled.contains(l.id),
              status: l.status,
            ),
        ],
      );

  @override
  Future<AutoAcceptStatus> status() async {
    await Future<void>.delayed(latency);
    return _status();
  }

  @override
  Future<AutoAcceptStatus> acceptStandingTerms({
    required String termsId,
    required String appVersion,
  }) async {
    await Future<void>.delayed(latency);
    if (termsId != FakeAutoAcceptRepository.termsId) {
      _fail('TERMS_VERSION_MISMATCH');
    }
    if (appVersion.trim().isEmpty) _fail('INVALID_VALUE');
    termsAccepted = true;
    return _status();
  }

  @override
  Future<int> setAutoAccept({String? itemId, required bool enabled}) async {
    await Future<void>.delayed(latency);
    final ids = [for (final l in listingIds()) l.id];
    if (itemId != null && !ids.contains(itemId)) _fail('NOT_ALLOWED');
    if (enabled) {
      if (!kycVerified) _fail('KYC_NOT_VERIFIED');
      if (!termsAccepted) _fail('TERMS_NOT_ACCEPTED');
      if (!gatewayOn) _fail('GATEWAY_DISABLED');
    }
    var changed = 0;
    for (final id in itemId == null ? ids : [itemId]) {
      final has = this.enabled.contains(id);
      if (enabled && !has) {
        this.enabled.add(id);
        changed++;
      } else if (!enabled && has) {
        this.enabled.remove(id);
        changed++;
      }
    }
    return changed;
  }
}

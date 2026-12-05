import 'package:equatable/equatable.dart';

/// An address with its map pin (Build 1.4). Latitude and longitude are WGS84 degrees inside Nepal.
class DeliveryAddress extends Equatable {
  const DeliveryAddress({
    required this.address,
    required this.latitude,
    required this.longitude,
    this.note,
  });

  factory DeliveryAddress.fromJson(Map<String, dynamic> json) =>
      DeliveryAddress(
        address: (json['address'] as String?) ?? '',
        latitude: (json['latitude'] as num).toDouble(),
        longitude: (json['longitude'] as num).toDouble(),
        note: json['note'] as String?,
      );

  final String address;
  final double latitude;
  final double longitude;

  /// For example "Blue gate, call on arrival" (up to 200 characters).
  final String? note;

  /// Nepal's bounding box, the same check as the database (INVALID_VALUE outside it).
  static bool pinIsValid(double lat, double lng) =>
      lat >= 26.3 && lat <= 30.5 && lng >= 80.0 && lng <= 88.3;

  /// A Google Maps link with directions to the pin. A plain link: no Google API key is used.
  Uri get googleMapsDirections => Uri.https('www.google.com', '/maps/dir/', {
        'api': '1',
        'destination': '$latitude,$longitude',
      });

  @override
  List<Object?> get props => [address, latitude, longitude, note];
}

/// The delivery details of one booking (`get_booking_delivery`). For the Renter the address is null
/// until payment_verified; [hasAddress] still says whether the Borrower has set one.
class BookingDelivery extends Equatable {
  const BookingDelivery({
    required this.bookingId,
    required this.deliveryFee,
    required this.hasAddress,
    required this.unlocked,
    this.address,
  });

  factory BookingDelivery.fromJson(Map<String, dynamic> json) {
    final lat = json['latitude'];
    final text = json['address'] as String?;
    return BookingDelivery(
      bookingId: json['booking_id'] as String,
      deliveryFee: (json['delivery_fee'] as num?)?.toInt() ?? 0,
      hasAddress: (json['has_address'] as bool?) ?? false,
      unlocked: (json['unlocked'] as bool?) ?? false,
      address: text == null || lat == null
          ? null
          : DeliveryAddress.fromJson(Map<String, dynamic>.from(json)),
    );
  }

  final String bookingId;
  final int deliveryFee;
  final bool hasAddress;

  /// payment_verified or later: the Renter may see the address.
  final bool unlocked;
  final DeliveryAddress? address;

  @override
  List<Object?> get props =>
      [bookingId, deliveryFee, hasAddress, unlocked, address];
}

/// The Borrower's saved address and the delivery address of each booking (Build 1.4): RPCs
/// `get_my_address`, `set_my_address`, `get_booking_delivery`, `set_booking_delivery`.
/// Owner: Srijan (built by Mohan); the screens are in apps/mobile/lib/features/delivery.
abstract class DeliveryRepository {
  /// Null when nothing is saved yet.
  Future<DeliveryAddress?> myAddress();

  /// INVALID_VALUE for a pin outside Nepal or an address under 5 characters.
  Future<DeliveryAddress> saveMyAddress(DeliveryAddress address);

  Future<BookingDelivery> bookingDelivery(String bookingId);

  /// Borrower only, until the payment (INVALID_STATE afterwards). [saveAsDefault] also updates the
  /// saved address.
  Future<BookingDelivery> setBookingDelivery(
    String bookingId,
    DeliveryAddress address, {
    bool saveAsDefault = false,
  });
}

import 'package:supabase_flutter/supabase_flutter.dart';

import '../auto_accept_repository.dart';
import '../delivery_repository.dart';
import 'supabase_helpers.dart';

/// Delivery addresses through the Build 1.4 RPCs.
class SupabaseDeliveryRepository implements DeliveryRepository {
  SupabaseDeliveryRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<DeliveryAddress?> myAddress() => guarded(() async {
        final result = await _client.rpc('get_my_address');
        return result == null ? null : DeliveryAddress.fromJson(asRow(result));
      });

  @override
  Future<DeliveryAddress> saveMyAddress(DeliveryAddress address) =>
      guarded(() async {
        return DeliveryAddress.fromJson(
          asRow(
            await _client.rpc(
              'set_my_address',
              params: {
                'p_address': address.address.trim(),
                'p_lat': address.latitude,
                'p_lng': address.longitude,
                'p_note': address.note,
              },
            ),
          ),
        );
      });

  @override
  Future<BookingDelivery> bookingDelivery(String bookingId) =>
      guarded(() async {
        return BookingDelivery.fromJson(
          asRow(
            await _client.rpc(
              'get_booking_delivery',
              params: {'p_booking_id': bookingId},
            ),
          ),
        );
      });

  @override
  Future<BookingDelivery> setBookingDelivery(
    String bookingId,
    DeliveryAddress address, {
    bool saveAsDefault = false,
  }) =>
      guarded(() async {
        return BookingDelivery.fromJson(
          asRow(
            await _client.rpc(
              'set_booking_delivery',
              params: {
                'p_booking_id': bookingId,
                'p_address': address.address.trim(),
                'p_lat': address.latitude,
                'p_lng': address.longitude,
                'p_note': address.note,
                'p_save_as_default': saveAsDefault,
              },
            ),
          ),
        );
      });
}

/// Renter auto-accept through the Build 1.4 RPCs.
class SupabaseAutoAcceptRepository implements AutoAcceptRepository {
  SupabaseAutoAcceptRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<AutoAcceptStatus> status() => guarded(() async {
        return AutoAcceptStatus.fromJson(
          asRow(await _client.rpc('get_auto_accept_status')),
        );
      });

  @override
  Future<AutoAcceptStatus> acceptStandingTerms({
    required String termsId,
    required String appVersion,
  }) =>
      guarded(() async {
        return AutoAcceptStatus.fromJson(
          asRow(
            await _client.rpc(
              'accept_standing_renter_terms',
              params: {'p_terms_id': termsId, 'p_app_version': appVersion},
            ),
          ),
        );
      });

  @override
  Future<int> setAutoAccept({String? itemId, required bool enabled}) =>
      guarded(() async {
        final result = asRow(
          await _client.rpc(
            'set_auto_accept',
            params: {'p_item_id': itemId, 'p_enabled': enabled},
          ),
        );
        return (result['updated'] as num?)?.toInt() ?? 0;
      });
}

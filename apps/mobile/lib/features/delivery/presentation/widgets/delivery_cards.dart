import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../../item_details/application/booking_error_messages.dart';
import '../../application/delivery_providers.dart';
import 'delivery_map.dart';

/// Renter: where the Owner will bring the item, with "Add" or "Change" until the payment.
class RenterDeliveryCard extends ConsumerWidget {
  const RenterDeliveryCard({required this.booking, super.key});

  final Booking booking;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (id: booking.id, status: booking.status);
    final delivery = ref.watch(bookingDeliveryProvider(key));
    final editable = deliveryAddressEditable(booking.status);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: delivery.when(
          loading: () => const InlineLoading(),
          error: (e, _) => InlineError(
            message: friendlyBookingError(e),
            onRetry: () => ref.invalidate(bookingDeliveryProvider(key)),
          ),
          data: (d) {
            final a = d.address;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Delivery address',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                if (a == null)
                  const Text(
                    'Not set yet. The Owner brings the item to your address '
                    'and collects it there.',
                    style: TextStyle(color: BrandColors.textMuted),
                  )
                else ...[
                  Text(a.address),
                  if (a.note != null && a.note!.isNotEmpty)
                    Text(
                      a.note!,
                      style: const TextStyle(color: BrandColors.textMuted),
                    ),
                  const SizedBox(height: 8),
                  DeliveryMap(latitude: a.latitude, longitude: a.longitude),
                ],
                if (d.deliveryFee > 0) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Delivery fee ${Formatters.npr(d.deliveryFee)}. '
                    '${HonestyTexts.deliveryFeeToOwner}',
                    style: const TextStyle(color: BrandColors.textMuted),
                  ),
                ],
                if (editable) ...[
                  const SizedBox(height: 12),
                  SecondaryButton(
                    label:
                        a == null ? 'Add delivery address' : 'Change address',
                    icon: Icons.edit_location_alt_outlined,
                    onPressed: () async {
                      await context
                          .push('/delivery/address?booking=${booking.id}');
                      ref.invalidate(bookingDeliveryProvider(key));
                    },
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Owner: deliver to and collect from the Renter's address. The address and pin are shown
/// only from payment_verified (server gate); before that the card says so.
class OwnerDeliveryCard extends ConsumerWidget {
  const OwnerDeliveryCard({required this.booking, super.key});

  final Booking booking;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (id: booking.id, status: booking.status);
    final delivery = ref.watch(bookingDeliveryProvider(key));
    final collecting = booking.status == BookingStatus.handedOver ||
        booking.status == BookingStatus.disputed;
    return delivery.when(
      loading: () => const InlineLoading(),
      error: (e, _) => InlineError(
        message: friendlyBookingError(e),
        onRetry: () => ref.invalidate(bookingDeliveryProvider(key)),
      ),
      data: (d) {
        final a = d.address;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              collecting ? 'Collect from' : 'Deliver to',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            if (a == null)
              Text(
                d.unlocked
                    ? 'The Renter has not set an address. Ask in the chat.'
                    : 'The address is shared once the payment is verified.',
                style: const TextStyle(color: BrandColors.textMuted),
              )
            else ...[
              Text(a.address),
              if (a.note != null && a.note!.isNotEmpty)
                Text(
                  a.note!,
                  style: const TextStyle(color: BrandColors.textMuted),
                ),
              const SizedBox(height: 8),
              DeliveryMap(
                latitude: a.latitude,
                longitude: a.longitude,
                height: 150,
              ),
              const SizedBox(height: 8),
              GoogleMapsButton(latitude: a.latitude, longitude: a.longitude),
            ],
            if (d.deliveryFee > 0)
              Text(
                'Delivery fee ${Formatters.npr(d.deliveryFee)} (all yours).',
                style: const TextStyle(color: BrandColors.textMuted),
              ),
          ],
        );
      },
    );
  }
}

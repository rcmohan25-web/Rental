import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../../item_details/application/booking_error_messages.dart';
import '../../application/booking_providers.dart';
import '../../application/next_step.dart';

/// The "what now" banner of a booking.
class NextStepBanner extends StatelessWidget {
  const NextStepBanner({required this.step, this.onAction, super.key});

  final NextStep step;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StatusChip(label: step.title, tone: step.tone),
            const SizedBox(height: 8),
            Text(step.message),
            if (step.action == NextAction.pay && onAction != null) ...[
              const SizedBox(height: 12),
              PrimaryButton(label: 'Pay now', onPressed: onAction),
            ],
          ],
        ),
      ),
    );
  }
}

/// Happy-path steps with the current one marked.
class BookingTimeline extends StatelessWidget {
  const BookingTimeline({required this.status, super.key});

  final BookingStatus status;

  @override
  Widget build(BuildContext context) {
    final current = timelineIndex(status);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Progress', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            for (var i = 0; i < timelineLabels.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Icon(
                      i < current
                          ? Icons.check_circle
                          : (i == current
                              ? Icons.radio_button_checked
                              : Icons.radio_button_unchecked),
                      size: 20,
                      color: i <= current && current >= 0
                          ? BrandColors.success
                          : BrandColors.textMuted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        timelineLabels[i],
                        style: TextStyle(
                          fontWeight:
                              i == current ? FontWeight.w700 : FontWeight.w400,
                          color: i > current
                              ? BrandColors.textMuted
                              : BrandColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Fee and deposit from the booking snapshot, with the manual-payment label.
class BookingCostCard extends StatelessWidget {
  const BookingCostCard({required this.booking, super.key});

  final Booking booking;

  @override
  Widget build(BuildContext context) {
    Widget row(String label, String value, {bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(child: Text(label)),
              Text(
                value,
                style: TextStyle(
                  fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
            ],
          ),
        );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Cost', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            row(
              '${Formatters.npr(booking.dailyPrice)} x ${booking.days} days',
              Formatters.npr(booking.rentalFee),
            ),
            row('Refundable deposit', Formatters.npr(booking.deposit)),
            // Delivery and collection by the Owner (all of it goes to the Owner).
            if (booking.deliveryFee > 0)
              row(
                'Delivery and collection',
                Formatters.npr(booking.deliveryFee),
              ),
            const Divider(),
            row('Total', Formatters.npr(booking.renterPays), bold: true),
            const SizedBox(height: 8),
            StatusChip(
              label: booking.instant
                  ? 'Instant booking: pay with eSewa (test mode)'
                  : HonestyTexts.manualPayment,
              tone: StatusTone.info,
            ),
          ],
        ),
      ),
    );
  }
}

/// The Owner's first name and area always; phone and exact address only after the server has
/// verified the payment.
class ContactCard extends ConsumerWidget {
  const ContactCard({required this.booking, super.key});

  final Booking booking;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (id: booking.id, status: booking.status);
    final contact = ref.watch(bookingContactProvider(key));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: contact.when(
          loading: () => const InlineLoading(),
          error: (e, _) => InlineError(
            message: friendlyBookingError(e),
            onRetry: () => ref.invalidate(bookingContactProvider(key)),
          ),
          data: (c) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Owner', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(c.firstName.isEmpty ? 'Owner' : c.firstName),
              if (c.area.isNotEmpty) Text(c.area),
              const SizedBox(height: 8),
              // The Owner delivers, so no pick-up address is shown. The name on the
              // Owner's checked ID.
              if (c.unlocked) ...[
                if (c.legalName != null) Text('Name on ID: ${c.legalName}'),
                if (c.phone != null) Text('Phone: ${c.phone}'),
              ] else
                const Text(
                  'The phone number is shared after your payment is verified. '
                  'Until then, use the chat.',
                  style: TextStyle(color: BrandColors.textMuted),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The six-digit code the Owner needs to hand the item over. Hidden until tapped.
class HandoverCodeCard extends ConsumerStatefulWidget {
  const HandoverCodeCard({required this.bookingId, super.key});

  final String bookingId;

  @override
  ConsumerState<HandoverCodeCard> createState() => _HandoverCodeCardState();
}

class _HandoverCodeCardState extends ConsumerState<HandoverCodeCard> {
  bool _shown = false;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Handover code',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            const Text(
              'Read this code to the Owner only when you receive the item. '
              'Never send it in a message. The Owner types it in to hand the '
              'item over.',
            ),
            const SizedBox(height: 12),
            if (!_shown)
              SecondaryButton(
                label: 'Show handover code',
                icon: Icons.visibility_outlined,
                onPressed: () => setState(() => _shown = true),
              )
            else
              ref.watch(handoverCodeProvider(widget.bookingId)).when(
                    loading: () => const InlineLoading(),
                    error: (e, _) => InlineError(
                      message: friendlyBookingError(e),
                      onRetry: () => ref
                          .invalidate(handoverCodeProvider(widget.bookingId)),
                    ),
                    data: (code) => Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          code,
                          // Digit by digit, not "four hundred thousand".
                          semanticsLabel: code.split('').join(' '),
                          style: const TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 6,
                            color: BrandColors.navy,
                          ),
                        ),
                        TextButton(
                          onPressed: () => setState(() => _shown = false),
                          child: const Text('Hide'),
                        ),
                      ],
                    ),
                  ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../../shared/handover_photos_section.dart';
import '../../../shared/report_dialog.dart';
import '../../../shared/trust_summary.dart';
import '../../agreement/presentation/agreement_button.dart';
import '../../chat/presentation/chat_button.dart';
import '../../delivery/presentation/widgets/delivery_cards.dart';
import '../../explore/application/catalog_providers.dart';
import '../../item_details/application/booking_error_messages.dart';
import '../../reviews/presentation/widgets/review_widgets.dart';
import '../application/booking_providers.dart';
import '../application/next_step.dart';
import 'widgets/booking_cards.dart';
import 'widgets/handover_cards.dart';

/// One booking: status, next step, cost, contact, handover code, receipt confirmation, deposit
/// refund and progress.
class BookingDetailScreen extends ConsumerStatefulWidget {
  const BookingDetailScreen({required this.bookingId, super.key});

  final String bookingId;

  @override
  ConsumerState<BookingDetailScreen> createState() =>
      _BookingDetailScreenState();
}

class _BookingDetailScreenState extends ConsumerState<BookingDetailScreen> {
  bool _cancelling = false;

  Future<void> _cancel(Booking booking) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Cancel this booking?'),
        content: const Text(
          'Nothing has been charged. You can send a new request later.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: const Text('Keep it'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(true),
            child: const Text('Cancel booking'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _cancelling = true);
    try {
      await ref.read(bookingRepositoryProvider).cancelBooking(booking.id);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(friendlyBookingError(e))));
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bookings = ref.watch(myBookingsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Booking')),
      body: bookings.when(
        loading: () => const LoadingView(message: 'Loading booking'),
        error: (e, _) => ErrorState(
          onRetry: () => ref.invalidate(myBookingsProvider),
        ),
        data: (list) {
          final matches = list.where((b) => b.id == widget.bookingId);
          if (matches.isEmpty) {
            return EmptyState(
              title: 'Booking not found',
              icon: Icons.search_off,
              action: SecondaryButton(
                label: 'My bookings',
                onPressed: () => context.go('/bookings'),
              ),
            );
          }
          return _body(context, matches.first);
        },
      ),
    );
  }

  Widget _body(BuildContext context, Booking b) {
    final title = ref
        .watch(itemTitleProvider(b.itemId))
        .maybeWhen(data: (t) => t, orElse: () => 'Item');
    final payment = b.status == BookingStatus.awaitingPayment
        ? ref
            .watch(latestPaymentProvider((id: b.id, status: b.status)))
            .maybeWhen(data: (p) => p, orElse: () => null)
        : null;
    final key = (id: b.id, status: b.status);
    final receipt = b.status == BookingStatus.handedOver
        ? ref
            .watch(receiptProvider(key))
            .maybeWhen(data: (r) => r, orElse: () => null)
        : null;
    final showMoney = b.status == BookingStatus.returned ||
        b.status == BookingStatus.disputed ||
        b.status == BookingStatus.completed;
    final settlement = showMoney
        ? ref
            .watch(settlementProvider(key))
            .maybeWhen(data: (s) => s, orElse: () => null)
        : null;
    final step = nextStepFor(
      b,
      payment: payment,
      receipt: receipt,
      settlement: settlement,
    );
    final showContact = b.status != BookingStatus.declined &&
        b.status != BookingStatus.cancelled &&
        b.status != BookingStatus.expired;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        Text(Formatters.dateRange(b.startDate, b.endDate)),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: StatusChip(label: b.status.label, tone: b.status.tone),
        ),
        const SizedBox(height: 12),
        NextStepBanner(
          step: step,
          onAction: () => context.push('/bookings/${b.id}/pay'),
        ),
        const SizedBox(height: 12),
        if (b.status == BookingStatus.paymentVerified) ...[
          HandoverCodeCard(bookingId: b.id),
          const SizedBox(height: 12),
        ],
        if (b.status == BookingStatus.handedOver) ...[
          ReceiptCard(booking: b),
          const SizedBox(height: 12),
        ],
        // The item photos recorded at pickup and return.
        if (hasHandoverPhotos(b.status)) ...[
          HandoverPhotosSection(bookingId: b.id),
          const SizedBox(height: 12),
        ],
        if (showMoney) ...[
          RefundCard(booking: b),
          const SizedBox(height: 12),
        ],
        // Rate the Renter once Sapati completes the booking.
        if (b.status == BookingStatus.completed) ...[
          ReviewPromptCard(bookingId: b.id, otherPartyLabel: 'Renter'),
          const SizedBox(height: 12),
        ],
        BookingCostCard(booking: b),
        const SizedBox(height: 12),
        // Where the Renter brings the item.
        if (showContact) ...[
          BorrowerDeliveryCard(booking: b),
          const SizedBox(height: 12),
        ],
        // Who the Renter is, and the booking chat.
        TrustSummaryCard(
          userId: b.lenderId,
          fallbackName: 'Renter',
          role: 'Renter',
        ),
        const SizedBox(height: 8),
        ChatButton(bookingId: b.id, otherParty: 'the Renter'),
        // The rental agreement with signature lines.
        AgreementButton(booking: b),
        const SizedBox(height: 12),
        if (showContact) ...[
          ContactCard(booking: b),
          const SizedBox(height: 12),
        ],
        BookingTimeline(status: b.status),
        if (b.status.borrowerCanCancel) ...[
          const SizedBox(height: 16),
          SecondaryButton(
            label: 'Cancel booking',
            onPressed: _cancelling ? null : () => _cancel(b),
          ),
        ],
        const SizedBox(height: 8),
        // Re-read (and save as PDF) the exact terms ticked for this booking.
        // (Enum order: payment_submitted and every later status.)
        if (b.status.index >= BookingStatus.paymentSubmitted.index)
          Center(
            child: TextButton.icon(
              onPressed: () => context.push('/profile/terms?booking=${b.id}'),
              icon: const Icon(Icons.description_outlined),
              label: const Text('Terms you accepted'),
            ),
          ),
        Center(
          child: TextButton.icon(
            onPressed: () => showReportDialog(
              context,
              ref,
              userId: b.lenderId,
              targetName: 'the Renter',
            ),
            icon: const Icon(Icons.flag_outlined),
            label: const Text('Report a problem with the Renter'),
          ),
        ),
        Center(
          child: TextButton.icon(
            onPressed: () => context.push('/complaints/new?booking=${b.id}'),
            icon: const Icon(Icons.feedback_outlined),
            label: const Text('Send a complaint to Sapati'),
          ),
        ),
      ],
    );
  }
}

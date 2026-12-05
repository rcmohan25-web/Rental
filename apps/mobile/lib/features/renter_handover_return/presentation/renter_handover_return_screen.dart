import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../../shared/handover_photos_section.dart';
import '../../agreement/presentation/agreement_button.dart';
import '../../chat/presentation/chat_button.dart';
import '../../delivery/presentation/widgets/delivery_cards.dart';
import '../application/handover_providers.dart';

/// Handovers and returns: every booking of the Renter from a verified payment to the return,
/// with the one next step for each (hand over, record return, report damage). Owner: Srijan.
class RenterHandoverReturnScreen extends ConsumerWidget {
  const RenterHandoverReturnScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookings = ref.watch(handoverBookingsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Handovers and returns'),
        actions: [
          IconButton(
            tooltip: 'Earnings',
            icon: const Icon(Icons.account_balance_wallet_outlined),
            onPressed: () => context.push('/earnings'),
          ),
        ],
      ),
      body: bookings.when(
        loading: () => const LoadingView(message: 'Loading bookings'),
        error: (e, _) => ErrorState(
          message: friendlyHandoverError(e),
          onRetry: () => ref.invalidate(handoverBookingsProvider),
        ),
        data: (list) => list.isEmpty
            ? const EmptyState(
                title: 'Nothing to hand over',
                message: 'Bookings appear here once Sapati has verified the '
                    "Borrower's payment.",
                icon: Icons.handshake_outlined,
              )
            : RefreshIndicator(
                onRefresh: () => ref.refresh(handoverBookingsProvider.future),
                child: ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, i) => HandoverBookingCard(
                    request: list[i],
                    onChanged: () => ref.invalidate(handoverBookingsProvider),
                  ),
                ),
              ),
      ),
    );
  }
}

/// One booking with its next Renter step. Also used by the requests inbox.
class HandoverBookingCard extends StatelessWidget {
  const HandoverBookingCard({
    required this.request,
    this.onChanged,
    super.key,
  });

  final IncomingRequest request;

  /// Called after the Renter comes back from a step screen.
  final VoidCallback? onChanged;

  Future<void> _go(BuildContext context, String path) async {
    await context.push(path);
    onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final b = request.booking;
    final today = DateTime.now();
    final overdue = b.status == BookingStatus.handedOver &&
        DateTime(today.year, today.month, today.day).isAfter(b.endDate);
    final (String note, String? action, String? path) = switch (b.status) {
      BookingStatus.paymentVerified => (
          'Paid and verified. Bring the item to the Borrower\'s address, '
              'check the ID and take the six-digit code.',
          'Hand over',
          '/handover/${b.id}',
        ),
      BookingStatus.handedOver => (
          overdue
              ? 'The return date has passed. If the Borrower does not return '
                  'it, Sapati opens a case.'
              : 'With the Borrower until ${Formatters.date(b.endDate)}.',
          'Record return',
          '/handover/${b.id}/return',
        ),
      BookingStatus.returned => (
          'Returned. Sapati settles it, then your earning becomes due. Found '
              'damage? Report it now.',
          'Report damage',
          '/handover/${b.id}/damage',
        ),
      BookingStatus.disputed => (
          'Sapati is deciding this booking. Your earning is on hold.',
          null,
          null,
        ),
      _ => ('', null, null),
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    request.itemTitle,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                StatusChip(
                  label: overdue ? 'Overdue' : b.status.label,
                  tone: overdue ? StatusTone.danger : b.status.tone,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              request.borrowerFirstName.isEmpty
                  ? 'A Borrower'
                  : 'Borrower ${request.borrowerFirstName}',
            ),
            Text(Formatters.dateRange(b.startDate, b.endDate)),
            Text(
              'Your earning ${Formatters.npr(b.renterEarning)}',
              style: const TextStyle(color: BrandColors.textMuted),
            ),
            if (note.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(note),
            ],
            // Build 1.4: deliver to and collect from the Borrower's pinned address.
            const SizedBox(height: 8),
            RenterDeliveryCard(booking: b),
            const SizedBox(height: 8),
            ChatButton(bookingId: b.id, otherParty: 'the Borrower'),
            // Build 1.7: the rental agreement with signature lines.
            AgreementButton(booking: b),
            // Build 1.1: the same item photos the Borrower sees.
            if (hasHandoverPhotos(b.status)) ...[
              const SizedBox(height: 8),
              HandoverPhotosSection(bookingId: b.id),
            ],
            if (action != null && path != null) ...[
              const SizedBox(height: 12),
              b.status == BookingStatus.returned
                  ? SecondaryButton(
                      label: action,
                      onPressed: () => _go(context, path),
                    )
                  : PrimaryButton(
                      label: action,
                      onPressed: () => _go(context, path),
                    ),
            ],
          ],
        ),
      ),
    );
  }
}

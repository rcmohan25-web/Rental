import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../../config/app_env.dart';
import '../../../shared/id_gate.dart';
import '../application/inbox_providers.dart';
import 'accept_terms_sheet.dart';

/// Requests for the Renter's items. Accept shows the renter terms with a tick first; Decline
/// takes an optional reason. Owner: Srijan.
class RenterInboxScreen extends ConsumerWidget {
  const RenterInboxScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requests = ref.watch(incomingRequestsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Requests inbox')),
      body: requests.when(
        loading: () => const LoadingView(message: 'Loading requests'),
        error: (e, _) => ErrorState(
          message: friendlyInboxError(e),
          onRetry: () => ref.invalidate(incomingRequestsProvider),
        ),
        data: (list) => list.isEmpty
            ? const EmptyState(
                title: 'No requests yet',
                message: 'When someone asks to borrow one of your items, it '
                    'appears here.',
                icon: Icons.inbox_outlined,
              )
            : RefreshIndicator(
                onRefresh: () => ref.refresh(incomingRequestsProvider.future),
                child: ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, i) => _RequestCard(request: list[i]),
                ),
              ),
      ),
    );
  }
}

String _statusNote(BookingStatus s) => switch (s) {
      BookingStatus.renterAccepted =>
        'You accepted. Sapati is checking both IDs.',
      BookingStatus.awaitingPayment => 'Waiting for the Borrower to pay.',
      BookingStatus.paymentSubmitted =>
        'The payment is being checked by Sapati.',
      BookingStatus.paymentVerified =>
        'Payment verified. Handover opens in the next build.',
      _ => '',
    };

class _RequestCard extends ConsumerStatefulWidget {
  const _RequestCard({required this.request});

  final IncomingRequest request;

  @override
  ConsumerState<_RequestCard> createState() => _RequestCardState();
}

class _RequestCardState extends ConsumerState<_RequestCard> {
  bool _busy = false;

  void _toast(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _accept() async {
    final booking = widget.request.booking;
    // The ID gate: an ID must be submitted before a request can be accepted.
    if (!await ensureIdSubmitted(context, ref)) return;
    if (!mounted) return;
    final termsId = await showAcceptTermsSheet(context, booking.id);
    if (termsId == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(renterBookingRepositoryProvider).accept(
            bookingId: booking.id,
            termsId: termsId,
            termsAccepted: true,
            appVersion: AppEnv.appVersion,
          );
      ref.invalidate(incomingRequestsProvider);
      if (mounted) _toast('Request accepted. Sapati checks both IDs next.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast(friendlyInboxError(e));
    }
  }

  Future<void> _decline() async {
    final controller = TextEditingController();
    final go = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Decline this request?'),
        content: TextField(
          controller: controller,
          maxLines: 2,
          decoration: const InputDecoration(
            hintText: 'Reason (optional, the Borrower sees it)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: const Text('Keep it'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(true),
            child: const Text('Decline'),
          ),
        ],
      ),
    );
    final reason = controller.text;
    controller.dispose();
    if (go != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(renterBookingRepositoryProvider).decline(
            widget.request.booking.id,
            reason: reason,
          );
      ref.invalidate(incomingRequestsProvider);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast(friendlyInboxError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    final b = r.booking;
    final note = _statusNote(b.status);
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
                    r.itemTitle,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                StatusChip(label: b.status.label, tone: b.status.tone),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              r.borrowerFirstName.isEmpty
                  ? 'A Borrower'
                  : 'From ${r.borrowerFirstName}',
            ),
            Text(Formatters.dateRange(b.startDate, b.endDate)),
            const SizedBox(height: 4),
            Text(
              'You earn ${Formatters.npr(b.renterEarning)} '
              '(rental fee ${Formatters.npr(b.rentalFee)} minus Sapati '
              'commission ${Formatters.npr(b.commissionAmount)}). The deposit '
              'is held by Sapati.',
              style: const TextStyle(color: BrandColors.textMuted),
            ),
            if (note.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(note),
            ],
            if (b.declineReason != null &&
                b.status == BookingStatus.declined) ...[
              const SizedBox(height: 8),
              Text(
                b.declineReason == 'dates_taken'
                    ? 'Declined: the dates went to another request.'
                    : 'Reason: ${b.declineReason}',
              ),
            ],
            if (b.status == BookingStatus.requested) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: SecondaryButton(
                      label: 'Decline',
                      onPressed: _busy ? null : _decline,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: PrimaryButton(
                      label: 'Accept',
                      loading: _busy,
                      onPressed: _accept,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

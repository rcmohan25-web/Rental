import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../../config/app_env.dart';
import '../../../shared/id_gate.dart';
import '../../../shared/trust_summary.dart';
import '../../agreement/presentation/agreement_button.dart';
import '../../chat/presentation/chat_button.dart';
import '../../delivery/application/delivery_providers.dart';
import '../../delivery/presentation/widgets/delivery_cards.dart';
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
        'Payment verified. Meet the Borrower and hand the item over with the '
            'six-digit code.',
      BookingStatus.handedOver =>
        'With the Borrower. Record the return when it is back.',
      BookingStatus.returned =>
        'Returned. Sapati settles it, then your earning becomes due.',
      BookingStatus.disputed =>
        'Sapati is deciding this booking. Your earning is on hold.',
      BookingStatus.completed => 'Completed. See Earnings for the payout.',
      _ => '',
    };

/// The Phase 3 step screen for a status, with its button label (Build 0.6).
(String, String)? _nextScreen(Booking b) => switch (b.status) {
      BookingStatus.paymentVerified => ('Hand over', '/handover/${b.id}'),
      BookingStatus.handedOver => ('Record return', '/handover/${b.id}/return'),
      BookingStatus.returned => ('Report damage', '/handover/${b.id}/damage'),
      _ => null,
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
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const _DeclineDialog(),
    );
    if (reason == null || !mounted) return;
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
              'commission ${Formatters.npr(b.commissionAmount)}'
              '${b.deliveryFee > 0 ? ', plus your delivery fee ${Formatters.npr(b.deliveryFee)}' : ''}'
              '). The deposit is held by Sapati.',
              style: const TextStyle(color: BrandColors.textMuted),
            ),
            if (b.instant)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                  'Accepted automatically (instant booking).',
                  style: TextStyle(color: BrandColors.info),
                ),
              ),
            // Build 1.5: who the Borrower is, and the chat. Build 1.4: where to deliver.
            const SizedBox(height: 8),
            TrustSummaryCard(
              userId: b.borrowerId,
              fallbackName: r.borrowerFirstName,
              role: 'Borrower',
            ),
            if (renterSeesDelivery(b.status)) ...[
              const SizedBox(height: 8),
              RenterDeliveryCard(booking: b),
            ],
            if (b.status != BookingStatus.declined &&
                b.status != BookingStatus.expired &&
                b.status != BookingStatus.cancelled) ...[
              const SizedBox(height: 8),
              ChatButton(bookingId: b.id, otherParty: 'the Borrower'),
              AgreementButton(booking: b),
            ],
            if (note.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(note),
            ],
            if (_nextScreen(b) case (final label, final path)) ...[
              const SizedBox(height: 12),
              SecondaryButton(
                label: label,
                onPressed: () async {
                  await context.push(path);
                  if (mounted) ref.invalidate(incomingRequestsProvider);
                },
              ),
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

/// Decline dialog: returns the reason ('' when none), or null when the Renter keeps the request.
/// Owns its controller and disposes it after the closing animation.
class _DeclineDialog extends StatefulWidget {
  const _DeclineDialog();

  @override
  State<_DeclineDialog> createState() => _DeclineDialogState();
}

class _DeclineDialogState extends State<_DeclineDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Decline this request?'),
      content: TextField(
        controller: _controller,
        maxLines: 2,
        decoration: const InputDecoration(
          hintText: 'Reason (optional, the Borrower sees it)',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Keep it'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('Decline'),
        ),
      ],
    );
  }
}

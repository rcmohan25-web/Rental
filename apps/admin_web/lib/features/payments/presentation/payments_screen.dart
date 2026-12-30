import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_error_messages.dart';
import '../../shell/application/admin_providers.dart';
import '../../shell/presentation/ask_reason_dialog.dart';
import '../application/payments_providers.dart';

String _channelLabel(String? wire) {
  for (final c in PaymentChannel.values) {
    if (c.name == wire) return c.label;
  }
  return 'Unknown channel';
}

/// Manual payment check: compare the proof and the Sapati account statement, then verify
/// or reject with a reason. Verifying creates the handover code for the Renter.
class PaymentsScreen extends ConsumerWidget {
  const PaymentsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = ref.watch(pendingPaymentsProvider);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Payment verification',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: 'Reload',
                icon: const Icon(Icons.refresh),
                onPressed: () => ref.invalidate(pendingPaymentsProvider),
              ),
            ],
          ),
          const Text(
            '${HonestyTexts.manualPayment}. ${HonestyTexts.manualPaymentDetail} '
            'Confirm the money in the Sapati account before you verify.',
            style: TextStyle(color: BrandColors.textMuted),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: pending.when(
              loading: () => const LoadingView(message: 'Loading payments'),
              error: (e, _) => ErrorState(
                onRetry: () => ref.invalidate(pendingPaymentsProvider),
              ),
              data: (list) => list.isEmpty
                  ? const EmptyState(
                      title: 'No payments waiting',
                      message: 'Submitted payment proofs appear here.',
                      icon: Icons.payments_outlined,
                    )
                  : PagedListView(
                      page: list,
                      onMore: () =>
                          ref.read(pendingPaymentsProvider.notifier).loadMore(),
                      itemBuilder: (context, item) =>
                          _PaymentCard(payment: item),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PaymentCard extends ConsumerStatefulWidget {
  const _PaymentCard({required this.payment});

  final PendingPayment payment;

  @override
  ConsumerState<_PaymentCard> createState() => _PaymentCardState();
}

class _PaymentCardState extends ConsumerState<_PaymentCard> {
  late final TextEditingController _amount = TextEditingController(
    text: '${widget.payment.expectedAmount}',
  );
  bool _busy = false;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _toast(SnackBar message) =>
      ScaffoldMessenger.of(context).showSnackBar(message);

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      ref.invalidate(pendingPaymentsProvider);
      if (mounted) _toast(successMessage(done));
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast(failureMessage(adminErrorText(e)));
    }
  }

  Future<void> _verify() async {
    final amount = int.tryParse(_amount.text.replaceAll(',', '').trim());
    if (amount == null || amount < 0) {
      _toast(
        failureMessage('Enter the amount received as a whole number of NPR.'),
      );
      return;
    }
    await _run(
      () => ref.read(adminPaymentRepositoryProvider).verify(
            bookingId: widget.payment.bookingId,
            amountReceived: amount,
          ),
      'Payment verified. The Renter can now see the handover code.',
    );
  }

  Future<void> _reject() async {
    final reason = await askReason(
      context,
      title: 'Why is this payment rejected?',
      hint: 'The Renter sees this and can submit again.',
      confirmLabel: 'Reject payment',
    );
    if (reason == null) return;
    await _run(
      () => ref.read(adminPaymentRepositoryProvider).reject(
            bookingId: widget.payment.bookingId,
            reason: reason,
          ),
      'Payment rejected. The Renter can submit again.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.payment;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(p.itemTitle, style: Theme.of(context).textTheme.titleMedium),
            Text('Renter ${p.renterName}'),
            Text('${_channelLabel(p.channel)}, reference ${p.reference}'),
            Text(
              'Submitted ${Formatters.dateTime(p.submittedAt.toLocal())}',
              style: const TextStyle(color: BrandColors.textMuted),
            ),
            const SizedBox(height: 12),
            Semantics(
              button: true,
              label: 'Open the payment screenshot',
              child: InkWell(
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (_) => Dialog(
                    child: InteractiveViewer(
                      child: Image.network(
                        p.proofUrl,
                        errorBuilder: (_, __, ___) => const Padding(
                          padding: EdgeInsets.all(48),
                          child: Text('Link expired. Reload the list.'),
                        ),
                      ),
                    ),
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 240,
                    height: 320,
                    child: Image.network(
                      p.proofUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const ColoredBox(
                        color: BrandColors.border,
                        child: Center(child: Icon(Icons.broken_image_outlined)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Expected: ${Formatters.npr(p.expectedAmount)} (fee plus deposit)',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: 260,
              child: AppTextField(
                label: 'Amount received (NPR)',
                controller: _amount,
                keyboardType: TextInputType.number,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: SecondaryButton(
                    label: 'Reject',
                    onPressed: _busy ? null : _reject,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: PrimaryButton(
                    label: 'Verify payment',
                    loading: _busy,
                    onPressed: _verify,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

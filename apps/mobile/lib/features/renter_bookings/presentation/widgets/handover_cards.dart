import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../../item_details/application/booking_error_messages.dart';
import '../../application/booking_providers.dart';

/// After the handover: the Renter confirms the item is fine, or reports a problem with a
/// short note (Sapati sees it before the return). Once only.
class ReceiptCard extends ConsumerStatefulWidget {
  const ReceiptCard({required this.booking, super.key});

  final Booking booking;

  @override
  ConsumerState<ReceiptCard> createState() => _ReceiptCardState();
}

class _ReceiptCardState extends ConsumerState<ReceiptCard> {
  bool _busy = false;

  BookingKey get _key => (id: widget.booking.id, status: widget.booking.status);

  Future<void> _confirm({required bool ok, String? note}) async {
    setState(() => _busy = true);
    try {
      await ref.read(renterHandoverRepositoryProvider).confirmReceipt(
            bookingId: widget.booking.id,
            ok: ok,
            note: note,
          );
      ref.invalidate(receiptProvider(_key));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          successMessage(
            ok
                ? 'Thanks. Enjoy the item and return it on time.'
                : 'Reported. Sapati will look at it.',
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(failureMessage(friendlyBookingError(e)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _report() async {
    final note = await showDialog<String>(
      context: context,
      builder: (_) => const _ProblemDialog(),
    );
    if (note == null || !mounted) return;
    await _confirm(ok: false, note: note);
  }

  @override
  Widget build(BuildContext context) {
    final receipt = ref.watch(receiptProvider(_key));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Item received',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            receipt.when(
              loading: () => const InlineLoading(),
              error: (e, _) => InlineError(
                message: friendlyBookingError(e),
                onRetry: () => ref.invalidate(receiptProvider(_key)),
              ),
              data: (r) {
                if (r != null) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      StatusChip(
                        label: r.conditionOk
                            ? 'You confirmed: good condition'
                            : 'You reported a problem',
                        tone: r.conditionOk
                            ? StatusTone.success
                            : StatusTone.warning,
                      ),
                      if (r.note != null) ...[
                        const SizedBox(height: 4),
                        Text('"${r.note}"'),
                      ],
                      const SizedBox(height: 4),
                      Text(
                        Formatters.dateTime(r.confirmedAt.toLocal()),
                        style: const TextStyle(color: BrandColors.textMuted),
                      ),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Check the item now, in front of the Owner if you can. '
                      'If something is damaged or missing, report it before '
                      'you use the item, so it is not counted against your '
                      'deposit.',
                    ),
                    const SizedBox(height: 12),
                    PrimaryButton(
                      label: 'Item is fine',
                      icon: Icons.check,
                      loading: _busy,
                      onPressed: () => _confirm(ok: true),
                    ),
                    const SizedBox(height: 8),
                    SecondaryButton(
                      label: 'Report a problem',
                      icon: Icons.report_problem_outlined,
                      onPressed: _busy ? null : _report,
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// "Report a problem" dialog. It owns its controller and disposes it after the closing
/// animation (disposing it when showDialog returns would crash the fading TextField).
class _ProblemDialog extends StatefulWidget {
  const _ProblemDialog();

  @override
  State<_ProblemDialog> createState() => _ProblemDialogState();
}

class _ProblemDialogState extends State<_ProblemDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Report a problem'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLines: 3,
        decoration: const InputDecoration(
          hintText: 'What is wrong? For example: scratch on the lens, '
              'charger missing.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () {
            final text = _controller.text.trim();
            if (text.isNotEmpty) Navigator.of(context).pop(text);
          },
          child: const Text('Send report'),
        ),
      ],
    );
  }
}

/// Where the deposit stands after the return: held, refund due or paid, any deduction.
class RefundCard extends ConsumerWidget {
  const RefundCard({required this.booking, super.key});

  final Booking booking;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (id: booking.id, status: booking.status);
    final view = ref.watch(settlementProvider(key));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: view.when(
          loading: () => const InlineLoading(),
          error: (e, _) => InlineError(
            message: friendlyBookingError(e),
            onRetry: () => ref.invalidate(settlementProvider(key)),
          ),
          data: (s) {
            final refund = s.refund;
            final deducted = s.deductionAmount ?? 0;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Your deposit',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text('Held by Sapati: ${Formatters.npr(s.deposit)}'),
                if (deducted > 0)
                  Text(
                    'Deducted after the return check: '
                    '${Formatters.npr(deducted)}',
                  ),
                const SizedBox(height: 8),
                if (refund == null)
                  StatusChip(
                    label: s.inDispute
                        ? 'Held while Sapati decides'
                        : 'Refund after Sapati checks the return',
                    tone: s.inDispute ? StatusTone.warning : StatusTone.info,
                  )
                else if (refund.amount == 0)
                  const StatusChip(
                    label: 'No refund due',
                    tone: StatusTone.neutral,
                  )
                else
                  StatusChip(
                    label: refund.status == LedgerStatus.paid
                        ? 'Refunded ${Formatters.npr(refund.amount)}'
                        : 'Refund due: ${Formatters.npr(refund.amount)}',
                    tone: refund.status == LedgerStatus.paid
                        ? StatusTone.success
                        : StatusTone.info,
                  ),
                if (refund?.reference != null &&
                    refund!.status == LedgerStatus.paid &&
                    refund.amount > 0) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Reference ${refund.reference}'
                    '${refund.paidAt == null ? '' : ', ${Formatters.date(refund.paidAt!.toLocal())}'}',
                  ),
                ],
                const SizedBox(height: 8),
                const Text(
                  HonestyTexts.payoutsRecorded,
                  style: TextStyle(color: BrandColors.textMuted),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

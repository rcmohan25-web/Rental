import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../renter_handover_return/application/handover_providers.dart';
import '../application/earnings_providers.dart';

/// Earnings: what is on hold (booking not settled yet), due (Sapati owes it) and paid (with the
/// transfer reference). Sapati pays outside the app. Owner: Srijan.
class RenterEarningsScreen extends ConsumerWidget {
  const RenterEarningsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final earnings = ref.watch(earningsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Earnings')),
      body: earnings.when(
        loading: () => const LoadingView(message: 'Loading earnings'),
        error: (e, _) => ErrorState(
          message: friendlyHandoverError(e),
          onRetry: () => ref.invalidate(earningsProvider),
        ),
        data: (lines) {
          final totals = EarningTotals.of(lines);
          return RefreshIndicator(
            onRefresh: () => ref.refresh(earningsProvider.future),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _Total(
                        label: 'On hold',
                        amount: totals.onHold,
                        tone: StatusTone.warning,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _Total(
                        label: 'Due to you',
                        amount: totals.due,
                        tone: StatusTone.info,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _Total(
                        label: 'Paid',
                        amount: totals.paid,
                        tone: StatusTone.success,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'Your earning is the rental fee minus the Sapati commission. '
                  'It is on hold until the item is back and Sapati settles the '
                  'booking. ${HonestyTexts.payoutsRecorded}',
                  style: TextStyle(color: BrandColors.textMuted),
                ),
                const SizedBox(height: 12),
                if (lines.isEmpty)
                  const EmptyState(
                    title: 'No earnings yet',
                    message: 'Earnings appear once a Borrower has paid for one '
                        'of your items.',
                    icon: Icons.account_balance_wallet_outlined,
                  )
                else
                  for (final line in lines) _EarningTile(line: line),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Total extends StatelessWidget {
  const _Total({required this.label, required this.amount, required this.tone});

  final String label;
  final int amount;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StatusChip(label: label, tone: tone),
            const SizedBox(height: 8),
            Text(
              Formatters.npr(amount),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ],
        ),
      ),
    );
  }
}

class _EarningTile extends StatelessWidget {
  const _EarningTile({required this.line});

  final EarningLine line;

  StatusTone get _tone => switch (line.status) {
        LedgerStatus.onHold => StatusTone.warning,
        LedgerStatus.due => StatusTone.info,
        LedgerStatus.paid => StatusTone.success,
        LedgerStatus.cancelled => StatusTone.neutral,
      };

  @override
  Widget build(BuildContext context) {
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
                    line.itemTitle,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Text(
                  Formatters.npr(line.amount),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            Text(Formatters.dateRange(line.startDate, line.endDate)),
            const SizedBox(height: 8),
            StatusChip(label: ledgerStatusLabel(line.status), tone: _tone),
            if (line.status == LedgerStatus.onHold)
              Text(
                'Booking: ${line.bookingStatus.label}',
                style: const TextStyle(color: BrandColors.textMuted),
              ),
            if (line.status == LedgerStatus.paid && line.reference != null)
              Text(
                'Reference ${line.reference}'
                '${line.paidAt == null ? '' : ', ${Formatters.date(line.paidAt!.toLocal())}'}',
                style: const TextStyle(color: BrandColors.textMuted),
              ),
            // Build 0.7: rate the Borrower once the booking is completed.
            if (line.bookingStatus == BookingStatus.completed)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => context.push('/reviews/${line.bookingId}'),
                  icon: const Icon(Icons.star_outline),
                  label: const Text('Rate the Borrower'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

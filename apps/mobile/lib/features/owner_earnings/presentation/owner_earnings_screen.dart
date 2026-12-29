import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../owner_handover_return/application/handover_providers.dart';
import '../application/earnings_providers.dart';

/// Earnings: what is on hold (booking not settled yet), due (Sapati owes it) and paid (with the
/// transfer reference). Sapati pays outside the app.
class OwnerEarningsScreen extends ConsumerWidget {
  const OwnerEarningsScreen({super.key});

  void _reload(WidgetRef ref) => ref
    ..invalidate(earningsProvider)
    ..invalidate(earningTotalsProvider);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final earnings = ref.watch(earningsProvider);
    final totals = ref.watch(earningTotalsProvider).value;
    return Scaffold(
      appBar: AppBar(title: const Text('Earnings')),
      body: earnings.when(
        loading: () => const LoadingView(message: 'Loading earnings'),
        error: (e, _) => ErrorState(
          message: friendlyHandoverError(e),
          onRetry: () => _reload(ref),
        ),
        data: (lines) => RefreshIndicator(
          onRefresh: () {
            _reload(ref);
            return ref.read(earningsProvider.future);
          },
          child: PagedListView(
            page: lines,
            onMore: () => ref.read(earningsProvider.notifier).loadMore(),
            padding: const EdgeInsets.all(16),
            separator: const SizedBox(height: 8),
            itemBuilder: (context, line) => _EarningTile(line: line),
            header: [
              Row(
                children: [
                  Expanded(
                    child: _Total(
                      label: 'On hold',
                      amount: totals?.onHold,
                      tone: StatusTone.warning,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _Total(
                      label: 'Due to you',
                      amount: totals?.due,
                      tone: StatusTone.info,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _Total(
                      label: 'Paid',
                      amount: totals?.paid,
                      tone: StatusTone.success,
                    ),
                  ),
                ],
              ),
              const Text(
                'Your earning is the rental fee minus the Sapati commission. '
                'It is on hold until the item is back and Sapati settles the '
                'booking. ${HonestyTexts.payoutsRecorded}',
                style: TextStyle(color: BrandColors.textMuted),
              ),
              if (lines.isEmpty)
                const EmptyState(
                  title: 'No earnings yet',
                  message: 'Earnings appear once a Renter has paid for one '
                      'of your items.',
                  icon: Icons.account_balance_wallet_outlined,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Total extends StatelessWidget {
  const _Total({required this.label, required this.amount, required this.tone});

  final String label;

  /// Null while the sums load or when they could not be loaded.
  final int? amount;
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
              amount == null ? '-' : Formatters.npr(amount!),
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
            // Rate the Renter once the booking is completed.
            if (line.bookingStatus == BookingStatus.completed)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => context.push('/reviews/${line.bookingId}'),
                  icon: const Icon(Icons.star_outline),
                  label: const Text('Rate the Renter'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

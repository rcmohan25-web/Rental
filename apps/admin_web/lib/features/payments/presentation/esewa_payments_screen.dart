import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_providers.dart';
import '../../shell/application/paged.dart';

/// Every eSewa attempt, read-only. eSewa (TEST MODE) verifies a booking without an admin; this
/// page only shows what happened. A "refund due" row was paid but could not be used: refund it by hand
/// and note it in the audit trail.
final esewaPaymentsProvider = AsyncNotifierProvider.autoDispose
    .family<PagedNotifier<GatewayPayment>, ListPage<GatewayPayment>, String?>(
  (status) => PagedNotifier((ref) {
    final repo = ref.watch(adminGatewayRepositoryProvider);
    return (after) => repo.adminList(status: status, after: after);
  }),
);

const Map<String?, String> _filters = {
  null: 'All',
  'completed': 'Paid',
  'pending': 'Open',
  'refund_due': 'Refund due',
  'failed': 'Failed',
  'expired': 'Expired',
};

(String, StatusTone) _statusChip(String status) => switch (status) {
      'completed' => ('Paid', StatusTone.success),
      'refund_due' => ('Refund due', StatusTone.danger),
      'pending' => ('Open', StatusTone.info),
      'failed' => ('Failed', StatusTone.warning),
      'expired' => ('Expired', StatusTone.neutral),
      'superseded' => ('Replaced', StatusTone.neutral),
      _ => (status, StatusTone.neutral),
    };

class EsewaPaymentsScreen extends ConsumerStatefulWidget {
  const EsewaPaymentsScreen({super.key});

  @override
  ConsumerState<EsewaPaymentsScreen> createState() =>
      _EsewaPaymentsScreenState();
}

class _EsewaPaymentsScreenState extends ConsumerState<EsewaPaymentsScreen> {
  String? _status;

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(esewaPaymentsProvider(_status));
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'eSewa payments',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: 'Reload',
                icon: const Icon(Icons.refresh),
                onPressed: () => ref.invalidate(esewaPaymentsProvider(_status)),
              ),
            ],
          ),
          const StatusChip(
            label: HonestyTexts.gatewayTestMode,
            tone: StatusTone.warning,
          ),
          const SizedBox(height: 4),
          const Text(
            'Read-only. eSewa answers decide these payments: a paid one '
            'verifies its booking without an admin. "Refund due" means money '
            'arrived for a booking that could not take it; refund it by hand.',
            style: TextStyle(color: BrandColors.textMuted),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final e in _filters.entries)
                ChoiceChip(
                  label: Text(e.value),
                  selected: _status == e.key,
                  onSelected: (_) => setState(() => _status = e.key),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: list.when(
              loading: () => const LoadingView(message: 'Loading payments'),
              error: (e, _) => ErrorState(
                onRetry: () => ref.invalidate(esewaPaymentsProvider(_status)),
              ),
              data: (rows) => AdminDataTable(
                more: rows.hasMore
                    ? MoreRows(
                        page: rows,
                        onMore: () => ref
                            .read(esewaPaymentsProvider(_status).notifier)
                            .loadMore(),
                      )
                    : null,
                emptyTitle: 'No eSewa payments',
                columns: const [
                  'Started',
                  'Item',
                  'Renter',
                  'Amount',
                  'Status',
                  'eSewa reference',
                  'Note',
                ],
                rows: [
                  for (final p in rows.items)
                    [
                      Text(Formatters.date(p.createdAt.toLocal())),
                      Text(p.itemTitle ?? '-'),
                      Text(p.renterName ?? '-'),
                      Text(Formatters.npr(p.amount)),
                      StatusChip(
                        label: _statusChip(p.status).$1,
                        tone: _statusChip(p.status).$2,
                      ),
                      SelectableText(p.gatewayRef ?? '-'),
                      Text(p.failureReason ?? p.bookingStatus ?? ''),
                    ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

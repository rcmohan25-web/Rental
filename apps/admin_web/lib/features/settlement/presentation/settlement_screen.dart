import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../disputes/application/case_providers.dart';
import '../../disputes/presentation/widgets/case_card.dart';
import '../../shell/application/admin_error_messages.dart';
import '../../shell/application/admin_providers.dart';
import '../../shell/presentation/ask_reason_dialog.dart';
import '../application/ledger_providers.dart';

/// Settlement and ledger: settle smooth returns, then record every payout (Renter earning) and
/// refund (Borrower deposit) that an admin made OUTSIDE the app, with its reference.
/// Owner: Mohan.
class SettlementScreen extends ConsumerStatefulWidget {
  const SettlementScreen({super.key});

  @override
  ConsumerState<SettlementScreen> createState() => _SettlementScreenState();
}

class _SettlementScreenState extends ConsumerState<SettlementScreen> {
  SettlementTab _view = SettlementTab.ready;

  void _reload() {
    refreshCases(ref);
    ref
      ..invalidate(adminLedgerProvider(LedgerStatus.due))
      ..invalidate(adminLedgerProvider(LedgerStatus.paid));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Settlement and ledger',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: 'Reload',
                icon: const Icon(Icons.refresh),
                onPressed: _reload,
              ),
            ],
          ),
          const Text(
            HonestyTexts.payoutsRecorded,
            style: TextStyle(color: BrandColors.textMuted),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final v in SettlementTab.values)
                ChoiceChip(
                  label: Text(v.label),
                  selected: v == _view,
                  onSelected: (_) => setState(() => _view = v),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: switch (_view) {
              SettlementTab.ready => const _ReadyList(),
              SettlementTab.due => const _LedgerList(status: LedgerStatus.due),
              SettlementTab.paid =>
                const _LedgerList(status: LedgerStatus.paid),
              SettlementTab.closed => const _ClosedList(),
            },
          ),
        ],
      ),
    );
  }
}

/// Smooth returns: settle in one click (the server checks evidence, payment and dates again).
class _ReadyList extends ConsumerStatefulWidget {
  const _ReadyList();

  @override
  ConsumerState<_ReadyList> createState() => _ReadyListState();
}

class _ReadyListState extends ConsumerState<_ReadyList> {
  final Set<String> _busy = {};

  Future<void> _settle(AdminCase c) async {
    setState(() => _busy.add(c.booking.id));
    try {
      await ref.read(adminCaseRepositoryProvider).settle(c.booking.id);
      refreshCases(ref, bookingId: c.booking.id);
      ref.invalidate(adminLedgerProvider(LedgerStatus.due));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Settled. Earning and refund are due in the ledger.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(adminErrorText(e))));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(c.booking.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cases = ref.watch(adminCasesProvider(CaseQueue.settle));
    return cases.when(
      loading: () => const LoadingView(message: 'Loading returns'),
      error: (e, _) => ErrorState(
        onRetry: () => ref.invalidate(adminCasesProvider(CaseQueue.settle)),
      ),
      data: (list) => list.isEmpty
          ? const EmptyState(
              title: 'Nothing to settle',
              message: 'Returns with no issue, back on time, appear here. Late '
                  'returns and returns with an issue go to Disputes.',
              icon: Icons.account_balance_wallet_outlined,
            )
          : ListView.separated(
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, i) {
                final c = list[i];
                return CaseCard(
                  item: c,
                  onOpen: () => context.go('/disputes/${c.booking.id}'),
                  trailing: Row(
                    children: [
                      Expanded(
                        child: SecondaryButton(
                          label: 'Open case',
                          onPressed: () =>
                              context.go('/disputes/${c.booking.id}'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: PrimaryButton(
                          label: 'Settle',
                          loading: _busy.contains(c.booking.id),
                          onPressed: () => _settle(c),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

class _ClosedList extends ConsumerWidget {
  const _ClosedList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cases = ref.watch(adminCasesProvider(CaseQueue.closed));
    return cases.when(
      loading: () => const LoadingView(message: 'Loading bookings'),
      error: (e, _) => ErrorState(
        onRetry: () => ref.invalidate(adminCasesProvider(CaseQueue.closed)),
      ),
      data: (list) => list.isEmpty
          ? const EmptyState(
              title: 'No closed bookings yet',
              icon: Icons.done_all,
            )
          : ListView.separated(
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, i) {
                final c = list[i];
                return CaseCard(
                  item: c,
                  onOpen: () => context.go('/disputes/${c.booking.id}'),
                  trailing: Text(
                    '${decisionLabel(c.decision)}'
                    '${(c.deductionAmount ?? 0) > 0 ? ': ${Formatters.npr(c.deductionAmount!)} to the Renter' : ''}'
                    '${(c.recoverableAmount ?? 0) > 0 ? '. Claim to recover offline: ${Formatters.npr(c.recoverableAmount!)}' : ''}',
                  ),
                );
              },
            ),
    );
  }
}

/// Ledger rows of one status, with totals. Due rows get "Record payout".
class _LedgerList extends ConsumerStatefulWidget {
  const _LedgerList({required this.status});

  final LedgerStatus status;

  @override
  ConsumerState<_LedgerList> createState() => _LedgerListState();
}

class _LedgerListState extends ConsumerState<_LedgerList> {
  final Set<String> _busy = {};

  Future<void> _markPaid(AdminLedgerRow row) async {
    final what = row.kind == LedgerEntryType.depositRefund
        ? 'refund to ${row.userName}'
        : 'payout to ${row.userName}';
    final reference = await askReason(
      context,
      title: 'Record the $what (${Formatters.npr(row.amount)})',
      hint: 'eSewa, Khalti or bank reference of the transfer you made',
      confirmLabel: 'Record as paid',
    );
    if (reference == null || !mounted) return;
    setState(() => _busy.add(row.id));
    try {
      await ref
          .read(adminLedgerRepositoryProvider)
          .markPaid(entryId: row.id, reference: reference);
      ref
        ..invalidate(adminLedgerProvider(LedgerStatus.due))
        ..invalidate(adminLedgerProvider(LedgerStatus.paid));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Recorded. ${row.userName} is notified.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              adminErrorText(
                e,
                overrides: const {
                  'INVALID_STATE':
                      'This row is not due any more (already recorded). '
                          'Reload the list.',
                  'REASON_REQUIRED': 'Enter the transfer reference.',
                },
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy.remove(row.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = ref.watch(adminLedgerProvider(widget.status));
    return rows.when(
      loading: () => const LoadingView(message: 'Loading ledger'),
      error: (e, _) => ErrorState(
        onRetry: () => ref.invalidate(adminLedgerProvider(widget.status)),
      ),
      data: (list) {
        if (list.isEmpty) {
          return EmptyState(
            title: widget.status == LedgerStatus.due
                ? 'Nothing to pay'
                : 'No payments recorded yet',
            icon: Icons.account_balance_outlined,
          );
        }
        var earnings = 0;
        var refunds = 0;
        for (final r in list) {
          if (r.kind == LedgerEntryType.depositRefund) {
            refunds += r.amount;
          } else {
            earnings += r.amount;
          }
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Renter earnings ${Formatters.npr(earnings)}  |  Deposit refunds '
              '${Formatters.npr(refunds)}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.separated(
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, i) => _LedgerCard(
                  row: list[i],
                  busy: _busy.contains(list[i].id),
                  onMarkPaid: widget.status == LedgerStatus.due
                      ? () => _markPaid(list[i])
                      : null,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _LedgerCard extends StatelessWidget {
  const _LedgerCard({required this.row, required this.busy, this.onMarkPaid});

  final AdminLedgerRow row;
  final bool busy;
  final VoidCallback? onMarkPaid;

  @override
  Widget build(BuildContext context) {
    final refund = row.kind == LedgerEntryType.depositRefund;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      StatusChip(
                        label: ledgerTypeLabel(row.kind),
                        tone: refund ? StatusTone.info : StatusTone.success,
                      ),
                      Text(
                        Formatters.npr(row.amount),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text('${refund ? 'Borrower' : 'Renter'} ${row.userName}'),
                  Text(
                    row.payoutText,
                    style: const TextStyle(color: BrandColors.textMuted),
                  ),
                  Text(
                    '${row.itemTitle}, written '
                    '${Formatters.date(row.createdAt.toLocal())}',
                    style: const TextStyle(color: BrandColors.textMuted),
                  ),
                  if (row.status == LedgerStatus.paid)
                    Text(
                      'Paid${row.paidAt == null ? '' : ' ${Formatters.date(row.paidAt!.toLocal())}'}'
                      '${row.reference == null ? '' : ', reference ${row.reference}'}',
                    ),
                ],
              ),
            ),
            if (onMarkPaid != null)
              SizedBox(
                width: 200,
                child: PrimaryButton(
                  label: 'Record payout',
                  loading: busy,
                  onPressed: onMarkPaid,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_error_messages.dart';
import '../../shell/application/admin_providers.dart';
import '../../shell/presentation/ask_reason_dialog.dart';
import '../application/orders_providers.dart';

/// Order queue. The first filter shows orders both parties agreed on, waiting for an admin
/// to approve them so that payment can open.
class OrdersScreen extends ConsumerStatefulWidget {
  const OrdersScreen({super.key});

  @override
  ConsumerState<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends ConsumerState<OrdersScreen> {
  OrderFilter _filter = OrderFilter.needsApproval;

  @override
  Widget build(BuildContext context) {
    final orders = ref.watch(adminOrdersProvider(_filter));
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Orders',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: 'Reload',
                icon: const Icon(Icons.refresh),
                onPressed: () => ref.invalidate(adminOrdersProvider(_filter)),
              ),
            ],
          ),
          const Text(
            'Approve an order only when both IDs are checked. Approval opens '
            'payment for the Renter. When "auto approve orders" is on in '
            'Platform settings, orders with two checked IDs skip this step.',
            style: TextStyle(color: BrandColors.textMuted),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final f in OrderFilter.values)
                ChoiceChip(
                  label: Text(f.label),
                  selected: f == _filter,
                  onSelected: (_) => setState(() => _filter = f),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: orders.when(
              loading: () => const LoadingView(message: 'Loading orders'),
              error: (e, _) => ErrorState(
                onRetry: () => ref.invalidate(adminOrdersProvider(_filter)),
              ),
              data: (list) => list.isEmpty
                  ? const EmptyState(
                      title: 'No orders here',
                      message: 'Orders appear as Renters and Owners move on.',
                      icon: Icons.receipt_long_outlined,
                    )
                  : PagedListView(
                      page: list,
                      onMore: () => ref
                          .read(adminOrdersProvider(_filter).notifier)
                          .loadMore(),
                      itemBuilder: (context, item) => _OrderCard(
                        order: item,
                        onChanged: () =>
                            ref.invalidate(adminOrdersProvider(_filter)),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

StatusTone _kycTone(KycStatus s) => switch (s) {
      KycStatus.verified => StatusTone.success,
      KycStatus.pending => StatusTone.warning,
      KycStatus.none || KycStatus.rejected => StatusTone.danger,
    };

String _kycLabel(KycStatus s) => switch (s) {
      KycStatus.verified => 'checked',
      KycStatus.pending => 'waiting for an admin',
      KycStatus.none => 'not submitted',
      KycStatus.rejected => 'rejected',
    };

class _OrderCard extends ConsumerStatefulWidget {
  const _OrderCard({required this.order, required this.onChanged});

  final AdminOrder order;
  final VoidCallback onChanged;

  @override
  ConsumerState<_OrderCard> createState() => _OrderCardState();
}

class _OrderCardState extends ConsumerState<_OrderCard> {
  bool _busy = false;

  void _toast(SnackBar message) =>
      ScaffoldMessenger.of(context).showSnackBar(message);

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      widget.onChanged();
      if (mounted) _toast(successMessage(done));
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast(failureMessage(adminErrorText(e)));
    }
  }

  Future<void> _decline() async {
    final reason = await askReason(
      context,
      title: 'Why is this order declined?',
      hint: 'The Renter and the Owner see this.',
      confirmLabel: 'Decline order',
    );
    if (reason == null) return;
    await _run(
      () => ref
          .read(adminOrderRepositoryProvider)
          .decline(widget.order.booking.id, reason: reason),
      'Order declined.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final b = o.booking;
    final canAct = b.status == BookingStatus.ownerAccepted;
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
                    o.itemTitle,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                StatusChip(label: b.status.label, tone: b.status.tone),
              ],
            ),
            const SizedBox(height: 4),
            Text('Owner ${o.ownerName}  |  Renter ${o.renterName}'),
            Text(Formatters.dateRange(b.startDate, b.endDate)),
            const SizedBox(height: 4),
            Text(
              'Fee ${Formatters.npr(b.rentalFee)} + deposit '
              '${Formatters.npr(b.deposit)} = ${Formatters.npr(b.renterPays)}'
              '   (Sapati commission ${Formatters.npr(b.commissionAmount)})',
              style: const TextStyle(color: BrandColors.textMuted),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                StatusChip(
                  label: 'Owner ID ${_kycLabel(o.ownerKyc)}',
                  tone: _kycTone(o.ownerKyc),
                ),
                StatusChip(
                  label: 'Renter ID ${_kycLabel(o.renterKyc)}',
                  tone: _kycTone(o.renterKyc),
                ),
              ],
            ),
            if (o.payment != null) ...[
              const SizedBox(height: 8),
              Text(
                'Payment ${o.payment!.status.wire}'
                '${o.payment!.channel == null ? '' : ' via ${o.payment!.channel}'}'
                ', reference ${o.payment!.reference}'
                '${o.payment!.reason == null ? '' : '. Reason: ${o.payment!.reason}'}',
              ),
            ],
            if (b.declineReason != null) ...[
              const SizedBox(height: 8),
              Text('Reason: ${b.declineReason}'),
            ],
            if (canAct) ...[
              const SizedBox(height: 12),
              if (!o.bothVerified)
                const Text(
                  'Approval is blocked until both IDs are checked. Open the ID '
                  'verification queue.',
                  style: TextStyle(color: BrandColors.warning),
                ),
              const SizedBox(height: 8),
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
                      label: 'Approve order',
                      loading: _busy,
                      onPressed: o.bothVerified
                          ? () => _run(
                                () => ref
                                    .read(adminOrderRepositoryProvider)
                                    .approve(b.id),
                                'Order approved. Payment is open.',
                              )
                          : null,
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

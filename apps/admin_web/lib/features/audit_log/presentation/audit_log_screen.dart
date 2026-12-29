import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_error_messages.dart';
import '../application/audit_providers.dart';

/// Readable names for the actions the database records.
const Map<String, String> auditActionLabels = {
  'update_setting': 'Setting changed',
  'publish_terms': 'Terms published',
  'review_kyc': 'ID reviewed',
  'set_user_status': 'Account suspended or reactivated',
  'approve_order': 'Order approved',
  'decline_order': 'Order declined',
  'verify_payment': 'Payment verified',
  'reject_payment': 'Payment rejected',
  'create_booking_request': 'Booking request created',
  'reset_handover_code': 'Handover code reset',
  'open_dispute': 'Dispute opened',
  'escalate_case': 'Case escalated',
  'resolve_case': 'Case decided',
  'settle_booking': 'Booking settled',
  'mark_ledger_paid': 'Payout or refund recorded',
  'run_jobs': 'Scheduled checks run by hand',
  'resolve_report': 'Report decided',
  'set_marketplace_mode': 'Marketplace mode switched',
  'save_prohibited_item': 'Prohibited items changed',
  'update_complaint': 'Complaint updated',
  'delete_account': 'Account deleted by its owner',
};

String auditActionLabel(String action) => auditActionLabels[action] ?? action;

/// What an entry is about. Published terms are logged under their stored audience, where `renter` is
/// the old word for the Owner; everything else is an id or a setting key.
String auditTargetText(AuditEntry e) => e.action == 'publish_terms'
    ? '${roleWordsFromDb(e.targetId)} terms'
    : e.targetId;

/// Read-only audit log: every admin decision and setting change with its before and after values.
/// Nothing here can be edited or deleted (the table is append-only through the RPCs).
class AuditLogScreen extends ConsumerStatefulWidget {
  const AuditLogScreen({super.key});

  @override
  ConsumerState<AuditLogScreen> createState() => _AuditLogScreenState();
}

class _AuditLogScreenState extends ConsumerState<AuditLogScreen> {
  String _action = '';

  @override
  Widget build(BuildContext context) {
    final page = ref.watch(adminAuditProvider(_action));
    final actions = ref.watch(adminAuditActionsProvider).value ?? const [];
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Audit log',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: 'Reload',
                icon: const Icon(Icons.refresh),
                onPressed: () => ref
                  ..invalidate(adminAuditProvider)
                  ..invalidate(adminAuditActionsProvider),
              ),
            ],
          ),
          const Text(
            'Every admin decision and setting change, newest first, with what '
            'it was before and after. The log cannot be edited.',
            style: TextStyle(color: BrandColors.textMuted),
          ),
          const SizedBox(height: 12),
          if (actions.isNotEmpty)
            SizedBox(
              width: 360,
              child: DropdownButtonFormField<String>(
                // Long action names must shrink to the field, not overflow it.
                isExpanded: true,
                initialValue: _action,
                decoration: const InputDecoration(labelText: 'Action'),
                items: [
                  const DropdownMenuItem(value: '', child: Text('All actions')),
                  for (final a in {
                    ...actions,
                    if (_action.isNotEmpty) _action,
                  })
                    DropdownMenuItem(
                      value: a,
                      child: Text(
                        auditActionLabel(a),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _action = v ?? ''),
              ),
            ),
          const SizedBox(height: 12),
          Expanded(
            child: page.when(
              loading: () => const LoadingView(message: 'Loading the log'),
              error: (e, _) => ErrorState(
                message: adminErrorText(e),
                onRetry: () => ref.invalidate(adminAuditProvider(_action)),
              ),
              data: (p) => p.isEmpty
                  ? const EmptyState(
                      title: 'Nothing logged yet',
                      icon: Icons.history,
                    )
                  : PagedListView(
                      page: p,
                      onMore: () => ref
                          .read(adminAuditProvider(_action).notifier)
                          .loadMore(),
                      separator: const SizedBox(height: 4),
                      itemBuilder: (context, entry) => _EntryTile(entry: entry),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

String _pretty(Object? value) {
  if (value == null) return '-';
  if (value is String) return value;
  return const JsonEncoder.withIndent('  ').convert(value);
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.entry});

  final AuditEntry entry;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final who = e.actorName ?? 'Unknown';
    return Card(
      child: ExpansionTile(
        leading: const Icon(Icons.history, color: BrandColors.navy),
        title: Text(auditActionLabel(e.action)),
        subtitle: Text(
          '${Formatters.dateTime(e.createdAt.toLocal())} · '
          '${e.actorRole == 'admin' ? '$who (admin)' : who} · '
          'target ${auditTargetText(e)}',
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Before', style: TextStyle(fontWeight: FontWeight.w700)),
          SelectableText(_pretty(e.before)),
          const SizedBox(height: 8),
          const Text('After', style: TextStyle(fontWeight: FontWeight.w700)),
          SelectableText(_pretty(e.after)),
        ],
      ),
    );
  }
}

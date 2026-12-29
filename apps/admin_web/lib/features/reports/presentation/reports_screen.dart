import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_error_messages.dart';
import '../../shell/application/admin_providers.dart';
import '../application/reports_providers.dart';

/// The admin's decision on one report.
class ReportDecision {
  const ReportDecision(this.outcome, this.note, {this.pauseItem = false});
  final ReportStatus outcome;
  final String note;
  final bool pauseItem;
}

/// Reports of listings and people sent from the app. The admin dismisses a report or marks it
/// actioned, always with a note (audited, and the reporter is told it was reviewed). An item report
/// can pause the listing in the same step; suspending a person stays in Users.
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  ReportStatus? _filter = ReportStatus.open;
  final Set<String> _busy = {};

  Future<void> _decide(AdminReportRow row) async {
    final decision = await showDialog<ReportDecision>(
      context: context,
      builder: (_) => _DecisionDialog(report: row),
    );
    if (decision == null || !mounted) return;
    setState(() => _busy.add(row.id));
    try {
      await ref.read(adminReportRepositoryProvider).resolve(
            reportId: row.id,
            outcome: decision.outcome,
            note: decision.note,
            pauseItem: decision.pauseItem,
          );
      ref.invalidate(adminReportsProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              decision.pauseItem
                  ? 'Report closed and the listing paused.'
                  : 'Report closed. The reporter is told it was reviewed.',
            ),
          ),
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
                      'Another admin already closed this report. Reload.',
                  'INVALID_VALUE':
                      'Only a listing report marked "actioned" can pause the '
                          'listing.',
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
    final reports = ref.watch(adminReportsProvider(_filter));
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Reports',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: 'Reload',
                icon: const Icon(Icons.refresh),
                onPressed: () => ref.invalidate(adminReportsProvider),
              ),
            ],
          ),
          const Text(
            'Listings and people reported from the app. Check the listing or the '
            'user, then dismiss the report or mark it actioned with a note. '
            'Suspend a person from Users.',
            style: TextStyle(color: BrandColors.textMuted),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final (label, value) in const [
                ('Open', ReportStatus.open),
                ('Actioned', ReportStatus.actioned),
                ('Dismissed', ReportStatus.dismissed),
                ('All', null),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _filter == value,
                  onSelected: (_) => setState(() => _filter = value),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: reports.when(
              loading: () => const LoadingView(message: 'Loading reports'),
              error: (e, _) => ErrorState(
                message: adminErrorText(e),
                onRetry: () => ref.invalidate(adminReportsProvider),
              ),
              data: (list) => list.isEmpty
                  ? EmptyState(
                      title: _filter == ReportStatus.open
                          ? 'No open reports'
                          : 'Nothing here',
                      icon: Icons.flag_outlined,
                    )
                  : PagedListView(
                      page: list,
                      onMore: () => ref
                          .read(adminReportsProvider(_filter).notifier)
                          .loadMore(),
                      separator: const SizedBox(height: 8),
                      itemBuilder: (context, row) => _ReportCard(
                        report: row,
                        busy: _busy.contains(row.id),
                        onDecide: () => _decide(row),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({
    required this.report,
    required this.busy,
    required this.onDecide,
  });

  final AdminReportRow report;
  final bool busy;
  final VoidCallback onDecide;

  @override
  Widget build(BuildContext context) {
    final r = report;
    final target = r.isItemReport
        ? 'Listing: ${r.itemTitle ?? 'Item'}'
            '${r.itemDeleted ? ' (deleted)' : r.itemStatus == 'paused' ? ' (paused)' : ''}'
            ' by ${r.targetUserName ?? 'Owner'}'
        : 'Person: ${r.targetUserName ?? 'User'}'
            '${r.targetUserStatus == 'suspended' ? ' (suspended)' : ''}';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  r.isItemReport
                      ? Icons.inventory_2_outlined
                      : Icons.person_outline,
                  color: BrandColors.navy,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    target,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                StatusChip(
                  label: switch (r.status) {
                    ReportStatus.open => 'Open',
                    ReportStatus.actioned => 'Actioned',
                    ReportStatus.dismissed => 'Dismissed',
                  },
                  tone: switch (r.status) {
                    ReportStatus.open => StatusTone.warning,
                    ReportStatus.actioned => StatusTone.success,
                    ReportStatus.dismissed => StatusTone.neutral,
                  },
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text('"${r.reason}"'),
            const SizedBox(height: 4),
            Text(
              'Reported by ${r.reporterName}, '
              '${Formatters.dateTime(r.createdAt.toLocal())}'
              '${r.otherOpenReports > 0 ? ' · ${r.otherOpenReports} other open report(s) on this target' : ''}',
              style: const TextStyle(color: BrandColors.textMuted),
            ),
            if (r.status != ReportStatus.open) ...[
              const SizedBox(height: 4),
              Text(
                'Decision by ${r.resolverName ?? 'an admin'}'
                '${r.resolvedAt == null ? '' : ', ${Formatters.dateTime(r.resolvedAt!.toLocal())}'}'
                ': ${r.resolutionNote ?? ''}',
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                if (r.targetUserId != null)
                  TextButton.icon(
                    onPressed: () => context.go('/users'),
                    icon: const Icon(Icons.people_outline),
                    label: const Text('Open Users'),
                  ),
                if (r.status == ReportStatus.open)
                  busy
                      ? const Padding(
                          padding: EdgeInsets.all(8),
                          child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : FilledButton(
                          onPressed: onDecide,
                          child: const Text('Decide'),
                        ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DecisionDialog extends StatefulWidget {
  const _DecisionDialog({required this.report});

  final AdminReportRow report;

  @override
  State<_DecisionDialog> createState() => _DecisionDialogState();
}

class _DecisionDialogState extends State<_DecisionDialog> {
  final TextEditingController _note = TextEditingController();
  ReportStatus _outcome = ReportStatus.actioned;
  bool _pause = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canPause = widget.report.isItemReport &&
        !widget.report.itemDeleted &&
        widget.report.itemStatus == 'active';
    return AlertDialog(
      title: const Text('Decide this report'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SegmentedButton<ReportStatus>(
              segments: const [
                ButtonSegment(
                  value: ReportStatus.actioned,
                  label: Text('Actioned'),
                ),
                ButtonSegment(
                  value: ReportStatus.dismissed,
                  label: Text('Dismiss'),
                ),
              ],
              selected: {_outcome},
              onSelectionChanged: (s) => setState(() {
                _outcome = s.first;
                if (_outcome != ReportStatus.actioned) _pause = false;
              }),
            ),
            if (canPause)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _pause,
                onChanged: _outcome == ReportStatus.actioned
                    ? (v) => setState(() => _pause = v ?? false)
                    : null,
                title: const Text('Pause the listing'),
                subtitle: const Text(
                  'It disappears from Explore. The owner can edit and '
                  'publish it again.',
                ),
              ),
            TextField(
              controller: _note,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'What did you check and decide? Kept in the audit '
                    'log.',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () {
            final text = _note.text.trim();
            if (text.isEmpty) return;
            Navigator.of(context).pop(
              ReportDecision(_outcome, text, pauseItem: _pause),
            );
          },
          child: const Text('Save decision'),
        ),
      ],
    );
  }
}

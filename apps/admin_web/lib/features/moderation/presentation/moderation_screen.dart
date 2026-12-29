import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_error_messages.dart';
import '../../shell/application/admin_providers.dart';
import '../../shell/application/paged.dart';
import '../../shell/presentation/ask_reason_dialog.dart';

/// Review moderation and reported chat messages. Every decision is audited on the server.
final adminReviewsProvider = AsyncNotifierProvider.autoDispose
    .family<PagedNotifier<AdminReview>, ListPage<AdminReview>, bool>(
  (hiddenOnly) => PagedNotifier((ref) {
    final repo = ref.watch(adminModerationRepositoryProvider);
    return (after) => repo.listReviews(hiddenOnly: hiddenOnly, after: after);
  }),
);

final messageReportsProvider = AsyncNotifierProvider.autoDispose
    .family<PagedNotifier<MessageReport>, ListPage<MessageReport>, String?>(
  (status) => PagedNotifier((ref) {
    final repo = ref.watch(adminModerationRepositoryProvider);
    return (after) => repo.listMessageReports(status: status, after: after);
  }),
);

class ModerationScreen extends StatelessWidget {
  const ModerationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Moderation', style: Theme.of(context).textTheme.titleLarge),
            const Text(
              'Hide reviews that break the terms, and handle reported chat '
              'messages. Hidden reviews leave every rating. Every action is '
              'in the audit log.',
              style: TextStyle(color: BrandColors.textMuted),
            ),
            const TabBar(
              isScrollable: true,
              tabs: [Tab(text: 'Reviews'), Tab(text: 'Chat reports')],
            ),
            const SizedBox(height: 12),
            const Expanded(
              child: TabBarView(children: [_ReviewsTab(), _ReportsTab()]),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReviewsTab extends ConsumerStatefulWidget {
  const _ReviewsTab();

  @override
  ConsumerState<_ReviewsTab> createState() => _ReviewsTabState();
}

class _ReviewsTabState extends ConsumerState<_ReviewsTab> {
  bool _hiddenOnly = false;

  Future<void> _toggle(AdminReview r) async {
    String? reason;
    if (!r.hidden) {
      reason = await askReason(
        context,
        title: 'Hide this review?',
        hint: 'Why (the reviewer is told it was removed)',
        confirmLabel: 'Hide',
      );
      if (reason == null || reason.trim().isEmpty || !mounted) return;
    }
    try {
      await ref
          .read(adminModerationRepositoryProvider)
          .setReviewHidden(r.id, hidden: !r.hidden, reason: reason);
      ref.invalidate(adminReviewsProvider(_hiddenOnly));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(adminErrorText(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final reviews = ref.watch(adminReviewsProvider(_hiddenOnly));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Hidden reviews only'),
          value: _hiddenOnly,
          onChanged: (v) => setState(() => _hiddenOnly = v),
        ),
        Expanded(
          child: reviews.when(
            loading: () => const LoadingView(message: 'Loading reviews'),
            error: (e, _) => ErrorState(
              onRetry: () => ref.invalidate(adminReviewsProvider(_hiddenOnly)),
            ),
            data: (list) => AdminDataTable(
              more: list.hasMore
                  ? MoreRows(
                      page: list,
                      onMore: () => ref
                          .read(adminReviewsProvider(_hiddenOnly).notifier)
                          .loadMore(),
                    )
                  : null,
              emptyTitle: 'No reviews',
              columns: const [
                'Date',
                'Item',
                'From',
                'About',
                'Rating',
                'Comment',
                'State',
                '',
              ],
              rows: [
                for (final r in list.items)
                  [
                    Text(Formatters.date(r.createdAt.toLocal())),
                    Text(r.itemTitle ?? '-'),
                    Text(
                      '${r.reviewerName} (${ReviewerRole.fromWire(r.reviewerRole).label})',
                    ),
                    Text(r.targetName),
                    Text('${r.rating} / 5'),
                    SizedBox(
                      width: 260,
                      child: Text(r.comment ?? '-', maxLines: 3),
                    ),
                    StatusChip(
                      label: r.hidden ? 'Hidden' : 'Visible',
                      tone: r.hidden ? StatusTone.danger : StatusTone.success,
                    ),
                    TextButton(
                      onPressed: () => _toggle(r),
                      child: Text(r.hidden ? 'Show again' : 'Hide'),
                    ),
                  ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ReportsTab extends ConsumerStatefulWidget {
  const _ReportsTab();

  @override
  ConsumerState<_ReportsTab> createState() => _ReportsTabState();
}

class _ReportsTabState extends ConsumerState<_ReportsTab> {
  String? _status = 'open';

  Future<void> _resolve(MessageReport r, {required bool hide}) async {
    final note = await askReason(
      context,
      title: hide ? 'Hide the message?' : 'Dismiss the report?',
      hint: 'Decision note (kept in the audit log)',
      confirmLabel: hide ? 'Hide message' : 'Dismiss',
    );
    if (note == null || note.trim().isEmpty || !mounted) return;
    try {
      await ref.read(adminModerationRepositoryProvider).resolveMessageReport(
            r.id,
            outcome: hide ? 'actioned' : 'dismissed',
            note: note,
            hideMessage: hide,
          );
      ref.invalidate(messageReportsProvider(_status));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(adminErrorText(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final reports = ref.watch(messageReportsProvider(_status));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final s in const ['open', 'actioned', 'dismissed'])
              ChoiceChip(
                label: Text(s[0].toUpperCase() + s.substring(1)),
                selected: _status == s,
                onSelected: (_) => setState(() => _status = s),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: reports.when(
            loading: () => const LoadingView(message: 'Loading reports'),
            error: (e, _) => ErrorState(
              onRetry: () => ref.invalidate(messageReportsProvider(_status)),
            ),
            data: (list) => list.isEmpty
                ? const EmptyState(
                    title: 'No reports here',
                    icon: Icons.mark_chat_read_outlined,
                  )
                : PagedListView(
                    page: list,
                    onMore: () => ref
                        .read(messageReportsProvider(_status).notifier)
                        .loadMore(),
                    itemBuilder: (context, item) {
                      final r = item;
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${r.itemTitle ?? 'Booking'}: '
                                '${r.reporterName} reported ${r.senderName}',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              Text(
                                r.conversationId == null
                                    ? 'Booking chat'
                                    : 'Peer-to-Peer conversation',
                              ),
                              Text('Reason: ${r.reason}'),
                              const SizedBox(height: 8),
                              Text('Shown: ${r.body}'),
                              if (r.originalBody != null)
                                Text(
                                  'Original (admins only): ${r.originalBody}',
                                  style: const TextStyle(
                                    color: BrandColors.warning,
                                  ),
                                ),
                              if (r.resolutionNote != null)
                                Text('Decision: ${r.resolutionNote}'),
                              if (r.status == 'open') ...[
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    TextButton(
                                      onPressed: () => _resolve(r, hide: false),
                                      child: const Text('Dismiss'),
                                    ),
                                    TextButton(
                                      onPressed: () => _resolve(r, hide: true),
                                      child: const Text('Hide message'),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}

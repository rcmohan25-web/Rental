import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../../shared/friendly_errors.dart';
import '../application/complaint_providers.dart';

/// The user's complaints: number, status, deadline and answer.
class ComplaintsScreen extends ConsumerWidget {
  const ComplaintsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(myComplaintsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('My complaints')),
      body: list.when(
        loading: () => const LoadingView(message: 'Loading your complaints'),
        error: (e, _) => ErrorState(
          message: friendlyError(e),
          onRetry: () => ref.invalidate(myComplaintsProvider),
        ),
        data: (complaints) => complaints.isEmpty
            ? EmptyState(
                title: 'No complaints',
                message: 'If something went wrong, tell Sapati. Every '
                    'complaint gets a number and an answer.',
                icon: Icons.support_agent,
                action: PrimaryButton(
                  label: 'Send a complaint',
                  onPressed: () => context.push('/complaints/new'),
                ),
              )
            : RefreshIndicator(
                onRefresh: () => ref.refresh(myComplaintsProvider.future),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    for (final c in complaints) ...[
                      _ComplaintCard(complaint: c),
                      const SizedBox(height: 12),
                    ],
                    SecondaryButton(
                      label: 'Send another complaint',
                      onPressed: () => context.push('/complaints/new'),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _ComplaintCard extends StatelessWidget {
  const _ComplaintCard({required this.complaint});

  final Complaint complaint;

  @override
  Widget build(BuildContext context) {
    final c = complaint;
    final late = c.isLate(DateTime.now());
    final due = Formatters.date(c.dueAt.toLocal());
    const muted = TextStyle(fontSize: 13, color: BrandColors.textMuted);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: SelectableText(
                    c.number,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                StatusChip(
                  label: c.status.label,
                  tone: switch (c.status) {
                    ComplaintStatus.received => StatusTone.info,
                    ComplaintStatus.inReview => StatusTone.warning,
                    ComplaintStatus.resolved => StatusTone.success,
                    ComplaintStatus.rejected => StatusTone.neutral,
                  },
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              [
                c.category.label,
                if (c.itemTitle != null) c.itemTitle!,
                'sent ${Formatters.date(c.createdAt.toLocal())}',
              ].join(', '),
              style: muted,
            ),
            const SizedBox(height: 8),
            Text(c.description),
            const SizedBox(height: 12),
            if (c.status.isOpen)
              Text(
                late
                    ? 'The answer was due on $due and is late. We are sorry. '
                        'Write to support and give the number above.'
                    : 'Answer by $due',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: late ? BrandColors.danger : null,
                ),
              )
            else ...[
              Text(
                'Answer from Sapati, '
                '${Formatters.date((c.closedAt ?? c.dueAt).toLocal())}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              SelectableText(c.answer ?? ''),
            ],
          ],
        ),
      ),
    );
  }
}

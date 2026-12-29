import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_error_messages.dart';
import '../../shell/application/admin_providers.dart';
import '../application/complaints_providers.dart';

/// Complaints from the app. Every one needs an answer before its deadline; the
/// user reads the answer, and it is final.
class AdminComplaintsScreen extends ConsumerStatefulWidget {
  const AdminComplaintsScreen({super.key});

  @override
  ConsumerState<AdminComplaintsScreen> createState() =>
      _AdminComplaintsScreenState();
}

class _AdminComplaintsScreenState extends ConsumerState<AdminComplaintsScreen> {
  bool _open = true;
  final Set<String> _busy = {};

  Future<void> _run(
    Complaint c,
    Future<void> Function(AdminComplaintRepository repo) action,
    String done,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy.add(c.id));
    try {
      await action(ref.read(adminComplaintRepositoryProvider));
      messenger.showSnackBar(SnackBar(content: Text(done)));
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            adminErrorText(
              e,
              overrides: const {
                'INVALID_STATE':
                    'Another admin already changed this complaint. The list is '
                        'reloaded.',
                'INVALID_VALUE': 'Write ${ComplaintLimits.minAnswer} to '
                    '${ComplaintLimits.maxText} characters.',
              },
            ),
          ),
        ),
      );
    } finally {
      if (mounted) {
        ref.invalidate(adminComplaintsProvider);
        setState(() => _busy.remove(c.id));
      }
    }
  }

  Future<void> _answer(Complaint c) async {
    final answer = await showDialog<_Answer>(
      context: context,
      builder: (_) => _AnswerDialog(number: c.number),
    );
    if (answer == null || !mounted) return;
    await _run(
      c,
      (repo) => repo.close(c.id, upheld: answer.upheld, answer: answer.text),
      '${c.number} is closed. The user is told.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final complaints = ref.watch(adminComplaintsProvider(_open));
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Complaints',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: 'Reload',
                icon: const Icon(Icons.refresh),
                onPressed: () => ref.invalidate(adminComplaintsProvider),
              ),
            ],
          ),
          const Text(
            'Every complaint needs an answer before its deadline. The user '
            'reads the answer, and a closed complaint stays closed. Money and '
            'damage of a booking are decided in Disputes.',
            style: TextStyle(color: BrandColors.textMuted),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final (label, open) in const [
                ('Open', true),
                ('Closed', false),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _open == open,
                  onSelected: (_) => setState(() => _open = open),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: complaints.when(
              loading: () => const LoadingView(message: 'Loading complaints'),
              error: (e, _) => ErrorState(
                message: adminErrorText(e),
                onRetry: () => ref.invalidate(adminComplaintsProvider),
              ),
              data: (list) => list.isEmpty
                  ? EmptyState(
                      title: _open ? 'No open complaints' : 'Nothing here',
                      icon: Icons.feedback_outlined,
                    )
                  : PagedListView(
                      page: list,
                      onMore: () => ref
                          .read(adminComplaintsProvider(_open).notifier)
                          .loadMore(),
                      separator: const SizedBox(height: 8),
                      itemBuilder: (context, item) {
                        final c = item.complaint;
                        return _ComplaintCard(
                          row: item,
                          busy: _busy.contains(c.id),
                          onReview: () => _run(
                            c,
                            (repo) => repo.startReview(c.id),
                            '${c.number} is in review. The user is told.',
                          ),
                          onAnswer: () => _answer(c),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ComplaintCard extends StatelessWidget {
  const _ComplaintCard({
    required this.row,
    required this.busy,
    required this.onReview,
    required this.onAnswer,
  });

  final AdminComplaint row;
  final bool busy;
  final VoidCallback onReview;
  final VoidCallback onAnswer;

  @override
  Widget build(BuildContext context) {
    final c = row.complaint;
    final late = c.isLate(DateTime.now());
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
                    '${c.number}  ${c.category.label}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                StatusChip(
                  label: late ? 'Late' : c.status.label,
                  tone: late
                      ? StatusTone.danger
                      : switch (c.status) {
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
              'From ${row.userName}'
              '${row.userStatus == 'active' ? '' : ' (${row.userStatus})'}, '
              '${Formatters.dateTime(c.createdAt.toLocal())}'
              '${c.itemTitle == null ? '' : '. Booking: ${c.itemTitle}'}',
              style: const TextStyle(color: BrandColors.textMuted),
            ),
            const SizedBox(height: 8),
            SelectableText(c.description),
            const SizedBox(height: 8),
            if (c.status.isOpen)
              Text(
                '${late ? 'Was due' : 'Answer by'} '
                '${Formatters.dateTime(c.dueAt.toLocal())}',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: late ? BrandColors.danger : null,
                ),
              )
            else
              Text(
                'Answer by ${row.closedByName ?? 'an admin'}'
                '${c.closedAt == null ? '' : ', ${Formatters.dateTime(c.closedAt!.toLocal())}'}'
                ': ${c.answer ?? ''}',
              ),
            if (c.status.isOpen) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  if (c.status == ComplaintStatus.received)
                    TextButton(
                      onPressed: busy ? null : onReview,
                      child: const Text('Take in review'),
                    ),
                  FilledButton(
                    onPressed: busy ? null : onAnswer,
                    child: const Text('Answer and close'),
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

class _Answer {
  const _Answer(this.text, {required this.upheld});
  final String text;
  final bool upheld;
}

class _AnswerDialog extends StatefulWidget {
  const _AnswerDialog({required this.number});

  final String number;

  @override
  State<_AnswerDialog> createState() => _AnswerDialogState();
}

class _AnswerDialogState extends State<_AnswerDialog> {
  final TextEditingController _text = TextEditingController();
  bool _upheld = true;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _send() {
    final text = _text.text.trim();
    if (text.length < ComplaintLimits.minAnswer) {
      setState(() => _error = 'Write the answer. The user reads it.');
      return;
    }
    Navigator.of(context).pop(_Answer(text, upheld: _upheld));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Answer ${widget.number}'),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('Resolved')),
                ButtonSegment(value: false, label: Text('Not upheld')),
              ],
              selected: {_upheld},
              onSelectionChanged: (s) => setState(() => _upheld = s.first),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _text,
              minLines: 4,
              maxLines: 8,
              maxLength: ComplaintLimits.maxText,
              decoration: InputDecoration(
                hintText: 'What you checked, what you decided and why. The '
                    'user reads this text.',
                errorText: _error,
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
        FilledButton(
          onPressed: _send,
          child: const Text('Send answer and close'),
        ),
      ],
    );
  }
}

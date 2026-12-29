import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_error_messages.dart';
import '../../shell/application/admin_providers.dart';
import '../application/terms_providers.dart';

String _audienceLabel(TermsAudience a) => switch (a) {
      TermsAudience.general => 'General',
      TermsAudience.borrower => 'Borrower',
      TermsAudience.renter => 'Renter',
      TermsAudience.privacy => 'Privacy policy',
    };

/// Three term sets (general, borrower, renter) and the privacy policy. Publishing creates a new version and
/// archives the old one. Old versions stay readable so every acceptance can be traced.
class TermsManagerScreen extends ConsumerStatefulWidget {
  const TermsManagerScreen({super.key});

  @override
  ConsumerState<TermsManagerScreen> createState() => _TermsManagerScreenState();
}

class _TermsManagerScreenState extends ConsumerState<TermsManagerScreen> {
  TermsAudience _audience = TermsAudience.borrower;
  bool _busy = false;

  /// The privacy policy is read, not ticked, so it applies to everyone at once.
  String get _note => _audience == TermsAudience.privacy
      ? 'Everyone can read it at once, also before signing in. The app calls '
          'it a draft until you record the legal review in Release checks.'
      : '${HonestyTexts.termsTemplate} ${HonestyTexts.appliesToNewRequests}';

  Future<void> _publish(TermsDocument? active) async {
    final body = await showDialog<String>(
      context: context,
      builder: (_) => _PublishTermsDialog(
        title: _audience == TermsAudience.privacy
            ? 'New privacy policy'
            : 'New ${_audienceLabel(_audience)} terms',
        note: _note,
        initialText: active?.body ?? '',
      ),
    );
    if (body == null) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(adminTermsRepositoryProvider)
          .publish(audience: _audience, body: body);
      ref.invalidate(adminTermsProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('New version published.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(adminErrorText(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(adminTermsProvider);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Terms manager',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          Text(
            _note,
            style: const TextStyle(color: BrandColors.textMuted),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final a in TermsAudience.values)
                ChoiceChip(
                  label: Text(_audienceLabel(a)),
                  selected: a == _audience,
                  onSelected: (_) => setState(() => _audience = a),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: all.when(
              loading: () => const LoadingView(message: 'Loading terms'),
              error: (e, _) => ErrorState(
                onRetry: () => ref.invalidate(adminTermsProvider),
              ),
              data: (list) {
                final docs =
                    list.where((d) => d.audience == _audience).toList();
                final published =
                    docs.where((d) => d.status == TermsStatus.published);
                final active = published.isEmpty ? null : published.first;
                return ListView(
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    active == null
                                        ? 'No active version yet'
                                        : 'Active: version ${active.version}',
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
                                  ),
                                ),
                                if (active != null)
                                  const StatusChip(
                                    label: 'Active',
                                    tone: StatusTone.success,
                                  ),
                              ],
                            ),
                            if (active != null) ...[
                              const SizedBox(height: 8),
                              Text(active.body),
                            ],
                            const SizedBox(height: 12),
                            SizedBox(
                              width: 280,
                              child: PrimaryButton(
                                label: 'Publish a new version',
                                loading: _busy,
                                onPressed: () => _publish(active),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'History',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 8),
                    for (final d in docs.where((d) => d != active))
                      Card(
                        child: ExpansionTile(
                          title: Text('Version ${d.version}'),
                          subtitle: Text(
                            d.status == TermsStatus.archived
                                ? 'Archived'
                                : d.status.wire,
                          ),
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Text(d.body),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Publish dialog. Owns its controller and disposes it after the closing animation.
class _PublishTermsDialog extends StatefulWidget {
  const _PublishTermsDialog({
    required this.title,
    required this.note,
    required this.initialText,
  });

  final String title;
  final String note;
  final String initialText;

  @override
  State<_PublishTermsDialog> createState() => _PublishTermsDialogState();
}

class _PublishTermsDialogState extends State<_PublishTermsDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialText);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.note),
            const SizedBox(height: 12),
            TextField(controller: _controller, maxLines: 12),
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
            final text = _controller.text.trim();
            if (text.isNotEmpty) Navigator.of(context).pop(text);
          },
          child: const Text('Publish new version'),
        ),
      ],
    );
  }
}

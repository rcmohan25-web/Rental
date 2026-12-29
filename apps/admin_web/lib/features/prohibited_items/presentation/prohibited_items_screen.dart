import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_error_messages.dart';
import '../../shell/application/admin_providers.dart';
import '../application/prohibited_items_providers.dart';

/// The list that stops a listing from being published. Groups are switched
/// off, never deleted. Every change takes the approval of the list back.
class AdminProhibitedItemsScreen extends ConsumerStatefulWidget {
  const AdminProhibitedItemsScreen({super.key});

  @override
  ConsumerState<AdminProhibitedItemsScreen> createState() =>
      _AdminProhibitedItemsScreenState();
}

class _AdminProhibitedItemsScreenState
    extends ConsumerState<AdminProhibitedItemsScreen> {
  bool _busy = false;

  Future<void> _save(ProhibitedItem item) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await ref.read(adminProhibitedItemsRepositoryProvider).save(item);
      messenger.showSnackBar(
        const SnackBar(content: Text('Saved. It applies at once.')),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            adminErrorText(
              e,
              overrides: const {
                'INVALID_VALUE':
                    'Give the group a name no other group has, and 1 to 60 '
                        'words of 2 to 40 characters.',
              },
            ),
          ),
        ),
      );
    } finally {
      if (mounted) {
        ref.invalidate(adminProhibitedItemsProvider);
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _edit([ProhibitedItem? item]) async {
    final edited = await showDialog<ProhibitedItem>(
      context: context,
      builder: (_) => _EditDialog(item: item),
    );
    if (edited != null && mounted) await _save(edited);
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(adminProhibitedItemsProvider);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Prohibited items',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              FilledButton.icon(
                onPressed: _busy ? null : _edit,
                icon: const Icon(Icons.add),
                label: const Text('Add group'),
              ),
            ],
          ),
          const Text(
            'A listing whose title contains one of these words cannot be '
            'published. Only the title is checked, so reports still matter.',
            style: TextStyle(color: BrandColors.textMuted),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: list.when(
              loading: () => const LoadingView(message: 'Loading the list'),
              error: (e, _) => ErrorState(
                message: adminErrorText(e),
                onRetry: () => ref.invalidate(adminProhibitedItemsProvider),
              ),
              data: _list,
            ),
          ),
        ],
      ),
    );
  }

  Widget _list(ProhibitedItems data) {
    return ListView(
      children: [
        Card(
          child: ListTile(
            leading: Icon(
              data.approved ? Icons.verified_outlined : Icons.edit_note,
              color: data.approved ? BrandColors.success : BrandColors.warning,
            ),
            title: Text(data.approved ? 'Approved list' : 'Draft list'),
            subtitle: Text(
              data.approved
                  ? 'A change makes it a draft again.'
                  : 'It works already, and the app calls it a draft. Let a '
                      'lawyer check it, then switch on "Prohibited items list '
                      'approved" in Platform settings.',
            ),
          ),
        ),
        if (data.listings.isNotEmpty)
          Card(
            child: ListTile(
              leading: const Icon(
                Icons.warning_amber_outlined,
                color: BrandColors.warning,
              ),
              title: Text('${data.listings.length} published listing(s) match'),
              subtitle: Text(
                '${[
                  for (final l in data.listings.take(20))
                    '${l.title} (${l.group})',
                ].join('\n')}\n'
                'They stay public. Report one in the app, then pause it under '
                'Reports.',
              ),
            ),
          ),
        for (final item in data.items)
          Card(
            child: ListTile(
              title: Text(item.name),
              subtitle: Text(
                [
                  if (item.examples.isNotEmpty) item.examples,
                  'Stops: ${item.words.join(', ')}',
                  if (item.allowed.isNotEmpty)
                    'Allows: ${item.allowed.join(', ')}',
                ].join('\n'),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Edit ${item.name}',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: _busy ? null : () => _edit(item),
                  ),
                  Switch(
                    value: item.active,
                    onChanged:
                        _busy ? null : (on) => _save(item.copyWith(active: on)),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _EditDialog extends StatefulWidget {
  const _EditDialog({this.item});

  final ProhibitedItem? item;

  @override
  State<_EditDialog> createState() => _EditDialogState();
}

class _EditDialogState extends State<_EditDialog> {
  late final _name = TextEditingController(text: widget.item?.name);
  late final _examples = TextEditingController(text: widget.item?.examples);
  late final _words = TextEditingController(
    text: widget.item?.words.join(', '),
  );
  late final _allowed = TextEditingController(
    text: widget.item?.allowed.join(', '),
  );
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _examples, _words, _allowed]) {
      c.dispose();
    }
    super.dispose();
  }

  static List<String> _split(String text) => [
        for (final part in text.split(RegExp('[,\n]')))
          if (part.trim().isNotEmpty) part.trim(),
      ];

  void _save() {
    final words = _split(_words.text);
    if (_name.text.trim().length < 2 || words.isEmpty) {
      setState(() => _error = 'A name and at least one word are needed.');
      return;
    }
    Navigator.of(context).pop(
      ProhibitedItem(
        id: widget.item?.id,
        name: _name.text.trim(),
        examples: _examples.text.trim(),
        words: words,
        allowed: _split(_allowed.text),
        active: widget.item?.active ?? true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.item == null ? 'Add group' : 'Edit group'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _name,
                maxLength: 80,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              TextField(
                controller: _examples,
                maxLength: 200,
                decoration: const InputDecoration(
                  labelText: 'Examples',
                  helperText: 'Shown to Renters.',
                ),
              ),
              TextField(
                controller: _words,
                minLines: 2,
                maxLines: 6,
                decoration: const InputDecoration(
                  labelText: 'Words that stop a title',
                  helperText: 'Separated by commas. Whole words only, so add '
                      'the plural too.',
                  helperMaxLines: 2,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _allowed,
                minLines: 2,
                maxLines: 6,
                decoration: const InputDecoration(
                  labelText: 'Phrases that are fine',
                  helperText: 'For example "toy pistol" or "car seat".',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: const TextStyle(color: BrandColors.danger),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

import '../../shell/application/admin_error_messages.dart';
import '../../shell/application/admin_providers.dart';
import '../application/settings_providers.dart';
import '../application/settings_values.dart';

/// Commission, deposit and the other admin-set values. Every change applies only to
/// requests created after it.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final values = ref.watch(adminSettingsProvider);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Platform settings',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const StatusChip(
            label: HonestyTexts.appliesToNewRequests,
            tone: StatusTone.info,
          ),
          const SizedBox(height: 12),
          Expanded(
            child: values.when(
              loading: () => const LoadingView(message: 'Loading settings'),
              error: (e, _) => ErrorState(
                onRetry: () => ref.invalidate(adminSettingsProvider),
              ),
              data: (map) => ListView(
                children: [
                  for (final spec in settingSpecs)
                    _SettingRow(
                      key: ValueKey('${spec.key}-${map[spec.key]}'),
                      spec: spec,
                      value: map[spec.key],
                    ),
                  const SizedBox(height: 20),
                  Text(
                    'Company details',
                    key: const Key('company-details'),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Everyone sees these in the app under Help and contact, '
                    'also before signing in. They change at once. Copy them '
                    'from the registration papers.',
                    style: TextStyle(color: BrandColors.textMuted),
                  ),
                  const SizedBox(height: 8),
                  for (final spec in companySpecs)
                    _SettingRow(
                      key: ValueKey('${spec.key}-${map[spec.key]}'),
                      spec: spec,
                      value: map[spec.key],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingRow extends ConsumerStatefulWidget {
  const _SettingRow({required this.spec, required this.value, super.key});

  final SettingSpec spec;
  final Object? value;

  @override
  ConsumerState<_SettingRow> createState() => _SettingRowState();
}

class _SettingRowState extends ConsumerState<_SettingRow> {
  late final TextEditingController _controller = TextEditingController(
    text: formatSettingValue(widget.spec, widget.value),
  );
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save(Object value) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(adminSettingsRepositoryProvider)
          .update(widget.spec.key, value);
      ref.invalidate(adminSettingsProvider);
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.spec.kind == SettingKind.flag ||
                    widget.spec.kind == SettingKind.text
                ? 'Saved.'
                : 'Saved. ${HonestyTexts.appliesToNewRequests}',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = adminErrorText(e);
      });
    }
  }

  void _saveText() {
    try {
      _save(parseSettingInput(widget.spec, _controller.text));
    } on FormatException catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final spec = widget.spec;
    final isFlag = spec.kind == SettingKind.flag;
    final isText = spec.kind == SettingKind.text;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: isFlag
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(spec.label),
                    subtitle: Text(spec.help),
                    value: widget.value == true,
                    onChanged: _busy ? null : _save,
                  ),
                  if (_error != null) _ErrorText(_error!),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    spec.label,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    widget.value == null || widget.value == ''
                        ? '${spec.help} Not set yet.'
                        : spec.help,
                    style: const TextStyle(color: BrandColors.textMuted),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      SizedBox(
                        width: isText ? 420 : 200,
                        child: AppTextField(
                          label: 'Value',
                          controller: _controller,
                          keyboardType: isText
                              ? TextInputType.text
                              : TextInputType.number,
                        ),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 140,
                        child: PrimaryButton(
                          label: 'Save',
                          loading: _busy,
                          onPressed: _saveText,
                        ),
                      ),
                    ],
                  ),
                  if (_error != null) _ErrorText(_error!),
                ],
              ),
      ),
    );
  }
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(text, style: const TextStyle(color: BrandColors.danger)),
      );
}

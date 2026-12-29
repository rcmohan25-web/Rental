import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_error_messages.dart';
import '../../shell/application/admin_providers.dart';
import '../../shell/presentation/ask_reason_dialog.dart';
import '../application/release_providers.dart';

/// Release checks: the go-live checklist computed by the database, the legal
/// review of the active terms, and the two release settings (minimum app version, service notice).
class ReleaseScreen extends ConsumerWidget {
  const ReleaseScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(releaseStatusProvider);
    return status.when(
      loading: () => const LoadingView(message: 'Running the release checks'),
      error: (e, _) => ErrorState(
        message: adminErrorText(e),
        onRetry: () => ref.invalidate(releaseStatusProvider),
      ),
      data: (s) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Release checks',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              Text(
                'Checked ${Formatters.dateTime(s.generatedAt.toLocal())}',
                style: const TextStyle(color: BrandColors.textMuted),
              ),
              IconButton(
                tooltip: 'Check again',
                icon: const Icon(Icons.refresh),
                onPressed: () => ref.invalidate(releaseStatusProvider),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _Summary(status: s),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                for (final c in s.checks) _CheckTile(check: c),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Legal review of the active terms',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          const Text(
            'Record the review once Sapati\'s legal team has approved the wording. '
            'Recording a review never changes the text; publishing a new version in the '
            'Terms manager needs a new review.',
            style: TextStyle(color: BrandColors.textMuted),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                for (final t in s.terms) _TermsTile(terms: t),
                if (s.terms.isEmpty)
                  const ListTile(
                    title: Text(
                      'No active terms. Publish them in the Terms manager.',
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _AppStatusCard(app: s.app),
        ],
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.status});

  final ReleaseStatus status;

  @override
  Widget build(BuildContext context) {
    final fails = status.count(ReleaseLevel.fail);
    final warns = status.count(ReleaseLevel.warn);
    final ready = status.readyForDemo;
    return Card(
      color: ready ? const Color(0xFFE8F5EE) : const Color(0xFFFDECEA),
      child: ListTile(
        leading: Icon(
          ready ? Icons.verified_outlined : Icons.error_outline,
          color: ready ? BrandColors.success : BrandColors.danger,
        ),
        title: Text(
          ready
              ? 'Ready for the demo${warns > 0 ? ' ($warns to note)' : ''}'
              : '$fails check(s) must be fixed before the demo',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: const Text(
          'Warnings are acceptable for the prototype and are listed in the report '
          '(docs/limitations.md). Failures are not.',
        ),
      ),
    );
  }
}

class _CheckTile extends StatelessWidget {
  const _CheckTile({required this.check});

  final ReleaseCheck check;

  @override
  Widget build(BuildContext context) {
    final (icon, color, word) = switch (check.level) {
      ReleaseLevel.ok => (
          Icons.check_circle_outline,
          BrandColors.success,
          'OK'
        ),
      ReleaseLevel.warn => (
          Icons.warning_amber_outlined,
          BrandColors.warning,
          'Note'
        ),
      ReleaseLevel.fail => (Icons.cancel_outlined, BrandColors.danger, 'Fix'),
    };
    return ListTile(
      leading: Icon(icon, color: color, semanticLabel: word),
      title: Text(check.label),
      subtitle: Text(check.detail),
      trailing: Text(
        word,
        style: TextStyle(color: color, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _TermsTile extends ConsumerStatefulWidget {
  const _TermsTile({required this.terms});

  final ReleaseTerms terms;

  @override
  ConsumerState<_TermsTile> createState() => _TermsTileState();
}

class _TermsTileState extends ConsumerState<_TermsTile> {
  bool _saving = false;

  Future<void> _record() async {
    final t = widget.terms;
    final note = await askReason(
      context,
      title: 'Record legal review of ${_documentName(t)} v${t.version}',
      hint:
          'Who reviewed it and a reference, for example "Sapati legal, memo 12"',
      confirmLabel: 'Record review',
    );
    if (note == null || !mounted) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(adminReleaseRepositoryProvider)
          .recordTermsReview(termsId: t.id, note: note);
      ref.invalidate(releaseStatusProvider);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(adminErrorText(e))));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.terms;
    final name = _documentName(t);
    return ListTile(
      leading: Icon(
        t.reviewed ? Icons.fact_check_outlined : Icons.pending_actions_outlined,
        color: t.reviewed ? BrandColors.success : BrandColors.warning,
      ),
      title: Text(
        '${name[0].toUpperCase()}${name.substring(1)}, version ${t.version}',
      ),
      subtitle: Text(
        t.reviewed
            ? 'Reviewed ${Formatters.dateTime(t.reviewedAt!.toLocal())}'
                '${t.reviewedByName == null ? '' : ' by ${t.reviewedByName}'}: ${t.reviewNote ?? ''}'
            : 'Not reviewed yet. Shown to users as "'
                '${t.audience == TermsAudience.privacy ? HonestyTexts.privacyDraft : HonestyTexts.termsTemplate}"',
      ),
      trailing: t.reviewed
          ? null
          : TextButton(
              onPressed: _saving ? null : _record,
              child: const Text('Record review'),
            ),
    );
  }
}

class _AppStatusCard extends ConsumerStatefulWidget {
  const _AppStatusCard({required this.app});

  final AppStatus app;

  @override
  ConsumerState<_AppStatusCard> createState() => _AppStatusCardState();
}

class _AppStatusCardState extends ConsumerState<_AppStatusCard> {
  late final TextEditingController _version =
      TextEditingController(text: widget.app.minAppVersion ?? '');
  late final TextEditingController _notice =
      TextEditingController(text: widget.app.serviceNotice ?? '');
  final _formKey = GlobalKey<FormState>();
  bool _saving = false;

  @override
  void dispose() {
    _version.dispose();
    _notice.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() => _saving = true);
    final repo = ref.read(adminReleaseRepositoryProvider);
    try {
      if (_version.text.trim() != (widget.app.minAppVersion ?? '')) {
        await repo.setMinAppVersion(_version.text);
      }
      if (_notice.text.trim() != (widget.app.serviceNotice ?? '')) {
        await repo.setServiceNotice(_notice.text);
      }
      ref.invalidate(releaseStatusProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Saved. Apps show it the next time they start.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(adminErrorText(e))));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'App version and notice',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              const Text(
                'Apps older than the minimum version show "please update" on every tab. '
                'The notice is shown to everyone, for example when payment checks are paused.',
                style: TextStyle(color: BrandColors.textMuted),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: 240,
                child: AppTextField(
                  label: 'Minimum app version',
                  controller: _version,
                  helperText: 'For example 1.0.0',
                  validator: (v) => RegExp(r'^\d{1,3}\.\d{1,3}\.\d{1,3}$')
                          .hasMatch((v ?? '').trim())
                      ? null
                      : 'Use three numbers, for example 1.0.0.',
                ),
              ),
              const SizedBox(height: 12),
              AppTextField(
                label: 'Service notice (empty = none)',
                controller: _notice,
                maxLines: 3,
                validator: (v) => (v ?? '').trim().length > 280
                    ? 'At most 280 characters.'
                    : null,
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: PrimaryButton(
                  label: 'Save',
                  loading: _saving,
                  onPressed: _save,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _documentName(ReleaseTerms t) => t.audience == TermsAudience.privacy
    ? 'privacy policy'
    : '${t.audience.label.toLowerCase()} terms';

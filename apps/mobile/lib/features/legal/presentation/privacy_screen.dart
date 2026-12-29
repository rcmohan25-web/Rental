import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../application/legal_providers.dart';

/// The published privacy policy. Says so when it is a draft or not published.
class PrivacyScreen extends ConsumerWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = ref.watch(legalInfoProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy policy')),
      body: info.when(
        loading: () => const LoadingView(message: 'Loading the policy'),
        error: (_, __) => ErrorState(
          message: 'The policy could not be loaded. Please try again.',
          onRetry: () => ref.invalidate(legalInfoProvider),
        ),
        data: (data) => _Policy(policy: data.privacy),
      ),
    );
  }
}

class _Policy extends StatelessWidget {
  const _Policy({required this.policy});

  final PrivacyPolicy? policy;

  @override
  Widget build(BuildContext context) {
    final p = policy;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (p == null) ...[
          const _Label(HonestyTexts.privacyNotPublished),
          const SizedBox(height: 16),
          const Text(HonestyTexts.privacySummary),
          const SizedBox(height: 12),
          const Text(HonestyTexts.deletionKeepsRecords),
        ] else ...[
          if (!p.reviewed) ...[
            const _Label(HonestyTexts.privacyDraft),
            const SizedBox(height: 16),
          ],
          Text(
            'Version ${p.version}, '
            '${Formatters.date(p.publishedAt.toLocal())}',
            style: const TextStyle(color: BrandColors.textMuted),
          ),
          const SizedBox(height: 12),
          SelectableText(p.body),
        ],
      ],
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.info_outline, color: BrandColors.info),
        title: Text(text, style: const TextStyle(fontSize: 14)),
      ),
    );
  }
}

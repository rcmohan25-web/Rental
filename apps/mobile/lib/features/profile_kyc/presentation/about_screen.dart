import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

import '../../../shared/app_status.dart';

/// About Rental (Build 0.8): version, who runs it, what is manual in this prototype, privacy in short,
/// support and the open source licences. Every statement here follows docs/honesty-rules.md.
class AboutScreen extends ConsumerWidget {
  const AboutScreen({super.key});

  static const List<(IconData, String)> _honesty = [
    (Icons.payments_outlined, HonestyTexts.manualPaymentDetail),
    (Icons.account_balance_wallet_outlined, HonestyTexts.payoutsRecorded),
    (Icons.badge_outlined, HonestyTexts.identityManual),
    (Icons.gavel_outlined, HonestyTexts.legalOffline),
    (Icons.description_outlined, HonestyTexts.termsTemplate),
    (Icons.check_box_outlined, HonestyTexts.tickIsAcceptance),
    (Icons.notifications_none, HonestyTexts.notificationsInApp),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final version = ref.watch(currentAppVersionProvider);
    final status = ref.watch(appStatusProvider);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text('About ${AppConstants.appName}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(AppConstants.appName, style: text.headlineSmall),
          const SizedBox(height: 4),
          Text(
            'Version $version. Run by ${AppConstants.companyName} '
            '(${AppConstants.companyDomain}).',
            key: const Key('about-version'),
          ),
          const SizedBox(height: 4),
          status.when(
            loading: () => const SizedBox(height: 20),
            error: (_, __) => const SizedBox.shrink(),
            data: (s) => Text(
              s.needsUpdate(version)
                  ? 'An update is required: version ${s.minAppVersion} or newer.'
                  : 'This version is supported.',
              style: TextStyle(
                color: s.needsUpdate(version)
                    ? BrandColors.danger
                    : BrandColors.success,
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text('A prototype, honestly', style: text.titleMedium),
          const SizedBox(height: 8),
          for (final (icon, line) in _honesty)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(icon, color: BrandColors.navy),
              title: Text(line, style: const TextStyle(fontSize: 14)),
            ),
          const SizedBox(height: 12),
          Text('Your data in short', style: text.titleMedium),
          const SizedBox(height: 8),
          const Text(
            'Your ID and face photo are private: only Sapati admins see them, to check your '
            'identity. Handover ID and face photos of a booking without a dispute are deleted '
            '30 days after it is completed. Phone numbers and the exact pickup address are '
            'shared only between the two people of a booking, and only after the payment is '
            'verified.',
          ),
          const SizedBox(height: 8),
          const Text(HonestyTexts.deletionKeepsRecords),
          const SizedBox(height: 20),
          Text('Help', style: text.titleMedium),
          const SizedBox(height: 8),
          const SelectableText('Support: ${AppConstants.supportEmail}'),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            icon: const Icon(Icons.article_outlined),
            label: const Text('Open source licences'),
            onPressed: () => showLicensePage(
              context: context,
              applicationName: AppConstants.appName,
              applicationVersion: version,
              applicationLegalese: '(c) ${AppConstants.companyName}',
            ),
          ),
        ],
      ),
    );
  }
}

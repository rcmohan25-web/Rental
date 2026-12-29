import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';
import 'package:url_launcher/url_launcher.dart';

import '../application/legal_providers.dart';

/// How to reach Sapati, and who Sapati is. Also open before sign-in, so that
/// someone who cannot log in still finds help.
class HelpScreen extends ConsumerWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = ref.watch(legalInfoProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Help and contact')),
      body: info.when(
        loading: () => const LoadingView(message: 'Loading contact details'),
        // Never leave someone who needs help without an address.
        error: (_, __) => _Help(
          company: const CompanyDetails(),
          onRetry: () => ref.invalidate(legalInfoProvider),
        ),
        data: (data) => _Help(company: data.company),
      ),
    );
  }
}

class _Help extends StatelessWidget {
  const _Help({required this.company, this.onRetry});

  final CompanyDetails company;

  /// Set when the details could not be loaded.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final email = company.supportEmail ?? AppConstants.supportEmail;
    final phone = company.supportPhone;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Contact support', style: text.titleMedium),
        const SizedBox(height: 8),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.mail_outline),
                title: Text(email),
                subtitle: const Text('Write an e-mail'),
                onTap: () => unawaited(
                  _open(context, Uri(scheme: 'mailto', path: email), email),
                ),
              ),
              if (phone != null) ...[
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.phone_outlined),
                  title: Text(phone),
                  subtitle: const Text('Call'),
                  onTap: () => unawaited(
                    _open(
                      context,
                      Uri(
                        scheme: 'tel',
                        path: phone.replaceAll(RegExp('[^0-9+]'), ''),
                      ),
                      phone,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text('Who runs Rental', style: text.titleMedium),
        const SizedBox(height: 8),
        if (onRetry != null)
          Card(
            child: ListTile(
              leading: const Icon(Icons.error_outline),
              title: const Text('The company details could not be loaded.'),
              trailing: TextButton(
                onPressed: onRetry,
                child: const Text('Retry'),
              ),
            ),
          )
        else
          _Company(company: company),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          icon: const Icon(Icons.privacy_tip_outlined),
          label: const Text('Privacy policy'),
          onPressed: () => context.push('/privacy'),
        ),
      ],
    );
  }
}

class _Company extends StatelessWidget {
  const _Company({required this.company});

  final CompanyDetails company;

  @override
  Widget build(BuildContext context) {
    final rows = [
      ('Company', company.name ?? AppConstants.companyName),
      ('Registration number', company.registrationNumber),
      ('PAN or VAT number', company.pan),
      ('E-commerce listing number', company.listingNumber),
      ('Address', company.address),
      ('Contact person', company.contactPerson),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (label, value) in rows)
              if (value != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: const TextStyle(
                          fontSize: 12,
                          color: BrandColors.textMuted,
                        ),
                      ),
                      SelectableText(value),
                    ],
                  ),
                ),
            if (!company.hasRegistration)
              const Text(
                HonestyTexts.companyNotRegistered,
                style: TextStyle(color: BrandColors.textMuted),
              ),
          ],
        ),
      ),
    );
  }
}

/// Opens the mail or phone app. Without one, copies the address instead.
Future<void> _open(BuildContext context, Uri uri, String value) async {
  final messenger = ScaffoldMessenger.of(context);
  var opened = false;
  try {
    opened = await launchUrl(uri);
  } on PlatformException {
    opened = false;
  }
  if (opened) return;
  await Clipboard.setData(ClipboardData(text: value));
  messenger.showSnackBar(SnackBar(content: Text('Copied: $value')));
}

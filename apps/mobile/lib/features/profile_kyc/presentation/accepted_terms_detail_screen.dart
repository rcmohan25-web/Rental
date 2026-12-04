import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../application/terms_pdf.dart';

/// The full text of one accepted terms version, with "Share as PDF" and "Print" (Build 0.8).
class AcceptedTermsDetailScreen extends StatefulWidget {
  const AcceptedTermsDetailScreen({required this.accepted, super.key});

  /// Null when the screen was opened without data (for example after a restart): shows a hint.
  final AcceptedTerms? accepted;

  @override
  State<AcceptedTermsDetailScreen> createState() =>
      _AcceptedTermsDetailScreenState();
}

class _AcceptedTermsDetailScreenState extends State<AcceptedTermsDetailScreen> {
  bool _busy = false;

  Future<void> _share(AcceptedTerms a, {required bool print}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final bytes = await buildTermsPdf(a);
      if (print) {
        await Printing.layoutPdf(
          name: termsPdfFileName(a),
          onLayout: (_) async => bytes,
        );
      } else {
        await Printing.sharePdf(bytes: bytes, filename: termsPdfFileName(a));
      }
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('The PDF could not be created. Please try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.accepted;
    if (a == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Accepted terms')),
        body: const EmptyState(
          title: 'Open this from the list',
          message: 'Go to Profile, then "Terms you accepted".',
          icon: Icons.description_outlined,
        ),
      );
    }
    final audience = a.terms.audience?.wire ?? 'general';
    return Scaffold(
      appBar: AppBar(
        title: Text('Version ${a.terms.version}'),
        actions: [
          IconButton(
            tooltip: 'Print',
            icon: const Icon(Icons.print_outlined),
            onPressed: _busy ? null : () => _share(a, print: true),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            '${audience[0].toUpperCase()}${audience.substring(1)} terms',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            '${a.itemTitle}, ${Formatters.dateRange(a.startDate, a.endDate)}\n'
            'Accepted as ${a.asRenter ? 'Renter' : 'Borrower'} on '
            '${Formatters.dateTime(a.acceptedAt.toLocal())} '
            '(app ${a.appVersion.isEmpty ? '-' : a.appVersion})',
            style: const TextStyle(color: BrandColors.textMuted),
          ),
          if (a.archived) ...[
            const SizedBox(height: 8),
            const Text(
              'A newer version has been published since. This booking stays under '
              'the version you accepted, shown here.',
              style: TextStyle(color: BrandColors.warning),
            ),
          ],
          const SizedBox(height: 12),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                '${HonestyTexts.termsTemplate} ${HonestyTexts.tickIsAcceptance}',
                style: TextStyle(fontSize: 12),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SelectableText(a.terms.body),
          const SizedBox(height: 24),
          PrimaryButton(
            label: 'Share as PDF',
            icon: Icons.picture_as_pdf_outlined,
            loading: _busy,
            onPressed: () => _share(a, print: false),
          ),
        ],
      ),
    );
  }
}

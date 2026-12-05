import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../../shared/friendly_errors.dart';
import '../application/agreement_providers.dart';

/// The rental agreement of one booking (Build 1.7): summary, print or share the PDF with signature lines, and check
/// a printed copy by its fingerprint.
class AgreementScreen extends ConsumerStatefulWidget {
  const AgreementScreen({required this.bookingId, super.key});

  final String bookingId;

  @override
  ConsumerState<AgreementScreen> createState() => _AgreementScreenState();
}

class _AgreementScreenState extends ConsumerState<AgreementScreen> {
  bool _busy = false;

  Future<void> _pdf(RentalAgreement a, {required bool print}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final bytes = await buildAgreementPdf(a);
      if (print) {
        await Printing.layoutPdf(
          name: agreementPdfFileName(a),
          onLayout: (_) async => bytes,
        );
      } else {
        await Printing.sharePdf(
          bytes: bytes,
          filename: agreementPdfFileName(a),
        );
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

  Future<void> _check() async {
    final controller = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Check a printed copy'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: 'Fingerprint from the printed page',
          ),
          maxLines: 3,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Check'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null || value.trim().isEmpty || !mounted) return;
    try {
      final ok = await ref
          .read(agreementRepositoryProvider)
          .verify(widget.bookingId, value);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? 'It matches: the printed copy is this agreement.'
                : 'It does not match. The printed copy may have been changed.',
          ),
        ),
      );
    } on Object catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(agreementProvider(widget.bookingId));
    return Scaffold(
      appBar: AppBar(title: const Text('Rental agreement')),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => e is AppException && e.code == 'AGREEMENT_NOT_READY'
            ? const EmptyState(
                title: 'Not ready yet',
                message: 'The agreement is issued once the payment is '
                    'verified.',
                icon: Icons.hourglass_empty,
              )
            : ErrorState(
                message: friendlyError(e),
                onRetry: () =>
                    ref.invalidate(agreementProvider(widget.bookingId)),
              ),
        data: (a) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            GradientHeader(
              title: a.agreementNumber,
              subtitle:
                  '${a.itemTitle}, ${Formatters.dateRange(a.startDate, a.endDate)}',
              icon: Icons.description_outlined,
            ),
            const SizedBox(height: 12),
            SoftCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Line('Renter', a.renter.printedName),
                  _Line('Borrower', a.borrower.printedName),
                  _Line('Borrower paid', Formatters.npr(a.borrowerTotal)),
                  _Line('Renter receives', Formatters.npr(a.renterEarning)),
                  _Line(
                    'Issued',
                    Formatters.dateTime(a.issuedAt.toLocal()),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Fingerprint',
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  SelectableText(
                    a.groupedFingerprint,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      color: BrandColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'The PDF lists both parties, the booking and the money, the '
              'terms each of you accepted, and has signature lines for both. '
              'Signing is optional: the accepted terms apply either way.',
              style: TextStyle(color: BrandColors.textMuted),
            ),
            const SizedBox(height: 16),
            PrimaryButton(
              label: 'Print or save PDF',
              loading: _busy,
              onPressed: () => _pdf(a, print: true),
            ),
            const SizedBox(height: 8),
            SecondaryButton(
              label: 'Share PDF',
              icon: Icons.ios_share,
              onPressed: _busy ? null : () => _pdf(a, print: false),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _check,
              icon: const Icon(Icons.verified_outlined),
              label: const Text('Check a printed copy'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 130,
              child: Text(
                label,
                style: const TextStyle(color: BrandColors.textMuted),
              ),
            ),
            Expanded(
              child: Text(
                value,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      );
}

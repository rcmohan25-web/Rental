import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_error_messages.dart';
import '../../shell/application/admin_providers.dart';

/// Rental agreements (Build 1.7): open a booking's agreement by its id, print it (signature lines for both
/// parties) and check a printed copy's fingerprint. Opening one is audited (print_agreement).
class AgreementsScreen extends ConsumerStatefulWidget {
  const AgreementsScreen({this.initialBookingId, super.key});

  final String? initialBookingId;

  @override
  ConsumerState<AgreementsScreen> createState() => _AgreementsScreenState();
}

class _AgreementsScreenState extends ConsumerState<AgreementsScreen> {
  final _id = TextEditingController();
  final _fingerprint = TextEditingController();
  RentalAgreement? _agreement;
  String? _error;
  String? _checkResult;
  bool _busy = false;

  static final RegExp _uuid = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  @override
  void initState() {
    super.initState();
    final initial = widget.initialBookingId;
    if (initial != null && initial.isNotEmpty) {
      _id.text = initial;
      WidgetsBinding.instance.addPostFrameCallback((_) => _open());
    }
  }

  @override
  void dispose() {
    _id.dispose();
    _fingerprint.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    final id = _id.text.trim();
    if (!_uuid.hasMatch(id)) {
      setState(
        () => _error = 'Paste a booking id (from Orders or Settlement).',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _checkResult = null;
    });
    try {
      final a = await ref.read(adminAgreementRepositoryProvider).agreement(id);
      if (!mounted) return;
      setState(() {
        _agreement = a;
        _busy = false;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _agreement = null;
        _busy = false;
        _error = e is AppException && e.code == 'AGREEMENT_NOT_READY'
            ? 'No agreement yet: it is issued once the payment is verified.'
            : adminErrorText(e);
      });
    }
  }

  Future<void> _print(RentalAgreement a) async {
    try {
      final bytes = await buildAgreementPdf(a);
      await Printing.layoutPdf(
        name: agreementPdfFileName(a),
        onLayout: (_) async => bytes,
      );
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The PDF could not be created.')),
      );
    }
  }

  Future<void> _check(RentalAgreement a) async {
    try {
      final ok = await ref
          .read(adminAgreementRepositoryProvider)
          .verify(a.bookingId, _fingerprint.text);
      if (!mounted) return;
      setState(
        () => _checkResult = ok
            ? 'It matches: the printed copy is this agreement.'
            : 'It does not match. The printed copy may have been changed.',
      );
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _checkResult = adminErrorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = _agreement;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Rental agreements',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 4),
        const Text(
          'One frozen agreement per booking, from payment verified on. '
          'Opening it here is recorded in the audit log.',
          style: TextStyle(color: BrandColors.textMuted),
        ),
        const SizedBox(height: 16),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Row(
            children: [
              Expanded(
                child: AppTextField(
                  label: 'Booking id',
                  controller: _id,
                  textInputAction: TextInputAction.search,
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 140,
                child: PrimaryButton(
                  label: 'Open',
                  loading: _busy,
                  onPressed: _open,
                ),
              ),
            ],
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: const TextStyle(color: BrandColors.danger)),
        ],
        if (a != null) ...[
          const SizedBox(height: 20),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: SoftCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${a.agreementNumber}: ${a.itemTitle}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(Formatters.dateRange(a.startDate, a.endDate)),
                  Text('Renter: ${a.renter.printedName}'),
                  Text('Borrower: ${a.borrower.printedName}'),
                  Text(
                    'Borrower paid ${Formatters.npr(a.borrowerTotal)}, '
                    'Renter receives ${Formatters.npr(a.renterEarning)}',
                  ),
                  Text(
                    'Issued ${Formatters.dateTime(a.issuedAt.toLocal())}',
                    style: const TextStyle(color: BrandColors.textMuted),
                  ),
                  const SizedBox(height: 8),
                  SelectableText(
                    'Fingerprint ${a.groupedFingerprint}',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      color: BrandColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: 220,
                    child: PrimaryButton(
                      label: 'Print agreement',
                      icon: Icons.print_outlined,
                      onPressed: () => _print(a),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Check a printed copy',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: AppTextField(
                          label: 'Fingerprint from the page',
                          controller: _fingerprint,
                        ),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 140,
                        child: SecondaryButton(
                          label: 'Check',
                          onPressed: () => _check(a),
                        ),
                      ),
                    ],
                  ),
                  if (_checkResult != null) ...[
                    const SizedBox(height: 8),
                    Text(_checkResult!),
                  ],
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

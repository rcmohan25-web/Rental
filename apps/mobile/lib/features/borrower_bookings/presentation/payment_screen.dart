import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../../config/app_env.dart';
import '../../../shared/image_selector.dart';
import '../../delivery/application/delivery_providers.dart';
import '../../gateway_payment/application/gateway_providers.dart';
import '../../item_details/application/booking_error_messages.dart';
import '../../item_details/application/idempotency.dart';
import '../application/booking_providers.dart';

/// Manual payment: scan the Sapati QR, pay the exact total, upload the screenshot and the
/// reference, tick the borrower terms. Honest labels throughout: nothing here moves money.
/// Owner: Smaran.
class PaymentScreen extends ConsumerStatefulWidget {
  const PaymentScreen({required this.bookingId, super.key});

  final String bookingId;

  @override
  ConsumerState<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends ConsumerState<PaymentScreen> {
  final _reference = TextEditingController();
  PaymentChannel _channel = PaymentChannel.esewa;
  ImageUpload? _proof;
  bool _accepted = false;
  bool _busy = false;
  final String _retryKey = generateIdempotencyKey();
  String? _error;

  @override
  void dispose() {
    _reference.dispose();
    super.dispose();
  }

  Future<PhotoSource?> _askSource() => showModalBottomSheet<PhotoSource>(
        context: context,
        builder: (sheet) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Choose from gallery'),
                onTap: () => Navigator.of(sheet).pop(PhotoSource.gallery),
              ),
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text('Take a photo'),
                onTap: () => Navigator.of(sheet).pop(PhotoSource.camera),
              ),
            ],
          ),
        ),
      );

  Future<void> _pickProof() async {
    setState(() => _error = null);
    final source = await _askSource();
    if (source == null) return;
    try {
      final photo = await ref.read(imageSelectorProvider).pick(source);
      if (photo == null || !mounted) return;
      setState(() => _proof = photo);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = friendlyBookingError(e));
    }
  }

  void _readTerms(TermsDocument terms) {
    showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('Borrower terms (version ${terms.version})'),
        content: SingleChildScrollView(child: Text(terms.body)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _submit() async {
    final proof = _proof;
    final terms = ref.read(borrowerTermsProvider(widget.bookingId)).value;
    if (proof == null || terms == null || !_accepted || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(borrowerPaymentRepositoryProvider).submitPaymentProof(
            bookingId: widget.bookingId,
            termsId: terms.id,
            termsAccepted: _accepted,
            channel: _channel,
            reference: _reference.text.trim(),
            proof: proof,
            appVersion: AppEnv.appVersion,
            // Build 1.1: one key per screen visit, so a double tap or a retry
            // after a lost response creates one payment.
            idempotencyKey: _retryKey,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Payment proof sent. An admin will check it.'),
        ),
      );
      context.go('/bookings/${widget.bookingId}');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = friendlyBookingError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bookings = ref.watch(myBookingsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Pay for your booking')),
      body: bookings.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorState(
          onRetry: () => ref.invalidate(myBookingsProvider),
        ),
        data: (list) {
          final matches = list.where((b) => b.id == widget.bookingId);
          if (matches.isEmpty) {
            return const EmptyState(
              title: 'Booking not found',
              icon: Icons.search_off,
            );
          }
          final b = matches.first;
          if (b.status != BookingStatus.awaitingPayment) {
            return EmptyState(
              title: 'Payment is not open',
              message: 'This booking is ${b.status.label.toLowerCase()}.',
              icon: Icons.lock_outline,
              action: SecondaryButton(
                label: 'Back to booking',
                onPressed: () => context.go('/bookings/${b.id}'),
              ),
            );
          }
          return _form(context, b);
        },
      ),
    );
  }

  Widget _form(BuildContext context, Booking b) {
    final terms = ref.watch(borrowerTermsProvider(b.id));
    final ready = _accepted &&
        _proof != null &&
        _reference.text.trim().isNotEmpty &&
        terms.value != null;
    // Build 1.3: eSewa in test mode (no admin check). Build 1.4: instant bookings are paid online only,
    // and the Renter needs a delivery address before anyone pays.
    final options = ref.watch(paymentOptionsProvider).value;
    final gatewayOn = options?.gatewayOn ?? false;
    final delivery =
        ref.watch(bookingDeliveryProvider((id: b.id, status: b.status))).value;
    final needsAddress = (options?.deliveryAddressRequired ?? true) &&
        delivery != null &&
        !delivery.hasAddress;
    final online = <Widget>[
      if (needsAddress)
        Card(
          child: ListTile(
            leading: const Icon(Icons.location_on_outlined),
            title: const Text('Add the delivery address first'),
            subtitle: const Text(HonestyTexts.deliveryByRenter),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/delivery/address?booking=${b.id}'),
          ),
        ),
      if (gatewayOn)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pay online with eSewa',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                const StatusChip(
                  label: HonestyTexts.gatewayTestMode,
                  tone: StatusTone.warning,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Confirmed straight away, no admin check. No proof to '
                  'upload.',
                ),
                const SizedBox(height: 12),
                PrimaryButton(
                  label: 'Pay ${Formatters.npr(b.borrowerPays)} with eSewa',
                  onPressed: needsAddress
                      ? null
                      : () => context.push('/pay/esewa/${b.id}'),
                ),
              ],
            ),
          ),
        ),
    ];
    if (b.instant) {
      return SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(HonestyTexts.instantBooking),
            const SizedBox(height: 12),
            ...online,
            if (!gatewayOn)
              const EmptyState(
                title: 'Online payment is off',
                message: 'Instant bookings are paid with eSewa only. Please '
                    'try again later or cancel the booking.',
                icon: Icons.cloud_off,
              ),
          ],
        ),
      );
    }
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ...online,
          if (online.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Text(HonestyTexts.qrStillManual),
            const SizedBox(height: 16),
          ],
          const StatusChip(
            label: HonestyTexts.manualPayment,
            tone: StatusTone.info,
          ),
          const SizedBox(height: 8),
          const Text(HonestyTexts.manualPaymentDetail),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Pay exactly ${Formatters.npr(b.borrowerPays)}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    'Rental fee ${Formatters.npr(b.rentalFee)} + refundable '
                    'deposit ${Formatters.npr(b.deposit)}'
                    '${b.deliveryFee > 0 ? ' + delivery ${Formatters.npr(b.deliveryFee)}' : ''}',
                    style: const TextStyle(color: BrandColors.textMuted),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Payment channel',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final c in PaymentChannel.values)
                ChoiceChip(
                  label: Text(c.label),
                  selected: c == _channel,
                  onSelected: (_) => setState(() => _channel = c),
                ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(HonestyTexts.paymentQrInstruction),
          const SizedBox(height: 8),
          Center(
            child: Image.asset(
              _channel.qrAsset,
              height: 220,
              errorBuilder: (_, __, ___) => Container(
                height: 120,
                alignment: Alignment.center,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  border: Border.all(color: BrandColors.border),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'The ${_channel.label} QR image has not been added to the app '
                  'yet. Ask Sapati for it.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          AppTextField(
            label: 'Payment reference',
            controller: _reference,
            helperText: 'The transaction or reference number of your payment.',
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          Card(
            child: InkWell(
              onTap: _pickProof,
              borderRadius: BorderRadius.circular(AppTheme.radius),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(
                        width: 72,
                        height: 72,
                        child: _proof == null
                            ? const ColoredBox(
                                color: BrandColors.border,
                                child: Icon(Icons.add_a_photo_outlined),
                              )
                            : Image.memory(
                                _proof!.bytes,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) =>
                                    const Icon(Icons.image_outlined),
                              ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _proof == null
                            ? 'Payment screenshot (tap to add)'
                            : 'Screenshot added. Tap to replace.',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          terms.when(
            loading: () => const SizedBox(height: 56, child: LoadingView()),
            error: (e, _) => ErrorState(
              message: friendlyBookingError(e),
              onRetry: () => ref.invalidate(borrowerTermsProvider(b.id)),
            ),
            data: (t) => TermsCheckbox(
              value: _accepted,
              onChanged: (v) => setState(() => _accepted = v),
              label: 'I have read and accept the borrower terms',
              onReadTerms: () => _readTerms(t),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: BrandColors.danger)),
          ],
          const SizedBox(height: 16),
          PrimaryButton(
            label: 'Submit payment proof',
            loading: _busy,
            onPressed: ready ? _submit : null,
          ),
        ],
      ),
    );
  }
}

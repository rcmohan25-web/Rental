import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../config/app_env.dart';
import '../../borrower_bookings/application/booking_providers.dart';
import '../../delivery/application/delivery_providers.dart';
import '../../item_details/application/booking_error_messages.dart';
import '../../item_details/application/idempotency.dart';
import '../application/gateway_providers.dart';

enum _Stage { form, paying, checking, done }

/// Build 1.3: pay a booking with eSewa in TEST MODE. The Borrower ticks the borrower terms, the eSewa page
/// opens in a web view, and the app asks the server (which asks eSewa) whether the money arrived. Only the
/// server's answer verifies the booking. Owner: Smaran (built by Mohan).
class EsewaCheckoutScreen extends ConsumerStatefulWidget {
  const EsewaCheckoutScreen({required this.bookingId, super.key});

  final String bookingId;

  @override
  ConsumerState<EsewaCheckoutScreen> createState() =>
      _EsewaCheckoutScreenState();
}

class _EsewaCheckoutScreenState extends ConsumerState<EsewaCheckoutScreen> {
  bool _accepted = false;
  _Stage _stage = _Stage.form;
  String? _message;
  GatewayCheckout? _checkout;
  WebViewController? _web;

  // One key per screen visit: a double tap on "Continue" opens one attempt.
  final String _retryKey = generateIdempotencyKey();

  Future<void> _start(Booking b, TermsDocument terms) async {
    setState(() {
      _stage = _Stage.paying;
      _message = null;
    });
    try {
      final checkout = await ref.read(gatewayRepositoryProvider).start(
            bookingId: b.id,
            termsId: terms.id,
            termsAccepted: _accepted,
            appVersion: AppEnv.appVersion,
            idempotencyKey: _retryKey,
          );
      if (!mounted) return;
      _checkout = checkout;
      if (checkout.formUrl.isEmpty) {
        // Offline fakes: no eSewa page, the attempt is checked straight away.
        await _verify(null);
        return;
      }
      final controller = WebViewController();
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await controller.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            final url = request.url;
            if (url.startsWith(checkout.successUrl)) {
              unawaited(_verify(Uri.parse(url).queryParameters['data']));
              return NavigationDecision.prevent;
            }
            if (url.startsWith(checkout.failureUrl)) {
              unawaited(_verify(null));
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      );
      await controller.loadHtmlString(esewaFormHtml(checkout));
      if (!mounted) return;
      setState(() => _web = controller);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _stage = _Stage.form;
        _message = friendlyBookingError(e);
      });
    }
  }

  /// [intentId] defaults to the attempt opened on this screen; "Check payment status" after a restart
  /// uses the newest open attempt of the booking.
  Future<void> _verify(String? data, {String? intentId}) async {
    final id = intentId ?? _checkout?.intentId;
    if (id == null || !mounted) return;
    setState(() {
      _stage = _Stage.checking;
      _web = null;
      _message = null;
    });
    try {
      final result = await ref
          .read(gatewayRepositoryProvider)
          .verify(id, callbackData: data);
      if (!mounted) return;
      ref.invalidate(latestGatewayPaymentProvider(widget.bookingId));
      if (result.result.isPaid) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Paid with eSewa (test mode). Your booking is '
                'confirmed.'),
          ),
        );
        context.go('/bookings/${widget.bookingId}');
        return;
      }
      setState(() {
        _stage = _Stage.done;
        _message = switch (result.result) {
          GatewayResult.pending =>
            'eSewa has not confirmed the payment yet. If you paid, tap '
                '"Check payment status" in a minute.',
          GatewayResult.failed =>
            'The eSewa payment was cancelled. Nothing was charged. You can '
                'try again.',
          GatewayResult.refundDue =>
            'eSewa received a payment that could not be used for this '
                'booking. Sapati will return it by hand.',
          _ => null,
        };
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _stage = _Stage.done;
        _message = friendlyBookingError(e);
      });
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

  @override
  Widget build(BuildContext context) {
    final web = _web;
    if (_stage == _Stage.paying && web != null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('eSewa (test mode)'),
          actions: [
            TextButton(
              onPressed: () => unawaited(_verify(null)),
              child: const Text('I have paid'),
            ),
          ],
        ),
        body: WebViewWidget(controller: web),
      );
    }
    final bookings = ref.watch(myBookingsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Pay with eSewa')),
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
          return _body(context, matches.first);
        },
      ),
    );
  }

  Widget _body(BuildContext context, Booking b) {
    final terms = ref.watch(borrowerTermsProvider(b.id));
    final delivery =
        ref.watch(bookingDeliveryProvider((id: b.id, status: b.status))).value;
    final options = ref.watch(paymentOptionsProvider).value;
    final needsAddress = (options?.deliveryAddressRequired ?? true) &&
        delivery != null &&
        !delivery.hasAddress;
    final busy = _stage == _Stage.paying || _stage == _Stage.checking;
    final latest = ref.watch(latestGatewayPaymentProvider(b.id)).value;
    final openIntent = _checkout?.intentId ??
        (latest != null && latest.status == 'pending' ? latest.intentId : null);
    final hold = b.paymentHoldUntil;
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const StatusChip(
            label: HonestyTexts.gatewayTestMode,
            tone: StatusTone.warning,
          ),
          const SizedBox(height: 8),
          const Text(HonestyTexts.gatewayTestModeDetail),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Total ${Formatters.npr(b.borrowerPays)}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    'Rental fee ${Formatters.npr(b.rentalFee)} + refundable '
                    'deposit ${Formatters.npr(b.deposit)}'
                    '${b.deliveryFee > 0 ? ' + delivery ${Formatters.npr(b.deliveryFee)}' : ''}',
                    style: const TextStyle(color: BrandColors.textMuted),
                  ),
                  if (b.instant && hold != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Instant booking: pay before '
                      '${TimeOfDay.fromDateTime(hold.toLocal()).format(context)}'
                      ' or the dates are released.',
                      style: const TextStyle(color: BrandColors.warning),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (b.status != BookingStatus.awaitingPayment) ...[
            const SizedBox(height: 16),
            EmptyState(
              title: 'Payment is not open',
              message: 'This booking is ${b.status.label.toLowerCase()}.',
              icon: Icons.lock_outline,
              action: SecondaryButton(
                label: 'Back to booking',
                onPressed: () => context.go('/bookings/${b.id}'),
              ),
            ),
          ] else ...[
            if (needsAddress) ...[
              const SizedBox(height: 16),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.location_on_outlined),
                  title: const Text('Add the delivery address first'),
                  subtitle: const Text(HonestyTexts.deliveryByRenter),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () =>
                      context.push('/delivery/address?booking=${b.id}'),
                ),
              ),
            ],
            const SizedBox(height: 16),
            terms.when(
              loading: () => const SizedBox(height: 56, child: LoadingView()),
              error: (e, _) => ErrorState(
                message: friendlyBookingError(e),
                onRetry: () => ref.invalidate(borrowerTermsProvider(b.id)),
              ),
              data: (t) => TermsCheckbox(
                value: _accepted,
                enabled: !busy,
                onChanged: (v) => setState(() => _accepted = v),
                label: 'I have read and accept the borrower terms',
                onReadTerms: () => _readTerms(t),
              ),
            ),
            if (_message != null) ...[
              const SizedBox(height: 8),
              Text(
                _message!,
                style: const TextStyle(color: BrandColors.danger),
              ),
            ],
            const SizedBox(height: 16),
            if (_stage == _Stage.checking)
              const LoadingView(message: 'Checking with eSewa')
            else ...[
              PrimaryButton(
                label: 'Continue to eSewa',
                icon: Icons.account_balance_wallet_outlined,
                loading: _stage == _Stage.paying,
                onPressed: _accepted && !needsAddress && terms.value != null
                    ? () => _start(b, terms.value!)
                    : null,
              ),
              if (openIntent != null) ...[
                const SizedBox(height: 8),
                SecondaryButton(
                  label: 'Check payment status',
                  icon: Icons.refresh,
                  onPressed: () =>
                      unawaited(_verify(null, intentId: openIntent)),
                ),
              ],
            ],
          ],
        ],
      ),
    );
  }
}

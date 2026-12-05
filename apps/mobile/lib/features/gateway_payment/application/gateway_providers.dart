import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_data/rental_data.dart';

/// Build 1.3: eSewa in test mode. The one place this feature picks its repository.
/// Owner: Smaran (Borrower screens), built by Mohan.
final gatewayRepositoryProvider = Provider<GatewayPaymentRepository>(
  (ref) => RentalBackend.gatewayPayments(),
);

/// Whether eSewa is offered, the instant-booking hold and the address rule.
final paymentOptionsProvider = FutureProvider.autoDispose<PaymentOptions>(
  (ref) => ref.watch(gatewayRepositoryProvider).options(),
);

/// The newest eSewa attempt of a booking (null when none).
final latestGatewayPaymentProvider =
    FutureProvider.autoDispose.family<GatewayPayment?, String>(
  (ref, bookingId) => ref.watch(gatewayRepositoryProvider).latest(bookingId),
);

/// The HTML page that posts the signed fields to eSewa as soon as it loads.
/// Values are escaped; nothing else runs on the page.
String esewaFormHtml(GatewayCheckout checkout) {
  String esc(String v) => v
      .replaceAll('&', '&amp;')
      .replaceAll('"', '&quot;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');
  final inputs = [
    for (final e in checkout.fields.entries)
      '<input type="hidden" name="${esc(e.key)}" value="${esc(e.value)}">',
  ].join();
  return '<!DOCTYPE html><html><head><meta name="viewport" '
      'content="width=device-width, initial-scale=1"></head>'
      '<body onload="document.forms[0].submit()">'
      '<p style="font-family:sans-serif;text-align:center;margin-top:40px">'
      'Opening eSewa (test mode)</p>'
      '<form method="POST" action="${esc(checkout.formUrl)}">$inputs</form>'
      '</body></html>';
}

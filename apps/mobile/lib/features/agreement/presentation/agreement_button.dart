import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../application/agreement_providers.dart';

/// "Rental agreement" on a booking, from payment_verified on. Build 1.7.
class AgreementButton extends StatelessWidget {
  const AgreementButton({required this.booking, super.key});

  final Booking booking;

  @override
  Widget build(BuildContext context) {
    if (!agreementAvailable(booking.status)) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SecondaryButton(
        label: 'Rental agreement (PDF)',
        icon: Icons.description_outlined,
        onPressed: () => context.push('/agreement/${booking.id}'),
      ),
    );
  }
}

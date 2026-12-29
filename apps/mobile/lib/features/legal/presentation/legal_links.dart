import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// "Privacy policy" and "Help and contact", under the sign-up and log-in forms.
class LegalLinks extends StatelessWidget {
  const LegalLinks({super.key});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      children: [
        TextButton(
          onPressed: () => context.push('/privacy'),
          child: const Text('Privacy policy'),
        ),
        TextButton(
          onPressed: () => context.push('/help'),
          child: const Text('Help and contact'),
        ),
      ],
    );
  }
}

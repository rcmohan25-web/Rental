import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

import '../application/admin_providers.dart';

/// Sign-in page of Rental Admin. Only Sapati staff accounts get further.
class AdminLoginScreen extends ConsumerStatefulWidget {
  const AdminLoginScreen({this.denied = false, super.key});

  /// True when a signed-in account was refused because it is not an admin.
  final bool denied;

  @override
  ConsumerState<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends ConsumerState<AdminLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(adminAuthRepositoryProvider)
          .signIn(email: _email.text, password: _password.text);
      // The router redirect takes it from here.
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e is AppException && e.code == 'INVALID_CREDENTIALS'
            ? 'Wrong e-mail or password.'
            : 'Could not sign in. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final message = _error ??
        (widget.denied ? 'This account is not a Sapati admin.' : null);
    final form = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 400),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Align(
                  alignment: Alignment.centerLeft,
                  child: RentalMark(
                    size: 44,
                    color: BrandColors.navy,
                    semanticLabel: null,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  AppConstants.adminTitle,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 4),
                const Text('Sign in with your Sapati staff account.'),
                const SizedBox(height: 20),
                AppTextField(
                  label: 'E-mail',
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Enter your e-mail.' : null,
                ),
                const SizedBox(height: 12),
                AppTextField(
                  label: 'Password',
                  controller: _password,
                  obscureText: true,
                  validator: (v) =>
                      (v ?? '').isEmpty ? 'Enter your password.' : null,
                ),
                if (message != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    message,
                    style: const TextStyle(color: BrandColors.danger),
                  ),
                ],
                const SizedBox(height: 20),
                PrimaryButton(
                  label: 'Sign in',
                  loading: _busy,
                  onPressed: _submit,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    // Build 1.7: new login without the photo. Wide screens: a navy gradient panel with the drawn R on the left.
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, box) {
          if (box.maxWidth < 900) {
            return DecoratedBox(
              decoration: const BoxDecoration(
                gradient: AppTheme.headerGradient,
              ),
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: form,
                ),
              ),
            );
          }
          return Row(
            children: [
              const Expanded(flex: 6, child: _BrandPanel()),
              Expanded(
                flex: 5,
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(32),
                    child: form,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Left half of the wide login page: gradient, the R and what the panel is for (no photo).
class _BrandPanel extends StatelessWidget {
  const _BrandPanel();

  @override
  Widget build(BuildContext context) {
    const white = TextStyle(
      fontFamily: AppTheme.fontFamily,
      color: Colors.white,
    );
    return DecoratedBox(
      decoration: const BoxDecoration(gradient: AppTheme.headerGradient),
      child: Padding(
        padding: const EdgeInsets.all(56),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const RentalMark(size: 72, semanticLabel: null),
            const SizedBox(height: 28),
            Text(
              AppConstants.adminTitle,
              style: white.copyWith(fontSize: 36, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            Text(
              'Verify IDs, orders and payments, settle returns and keep the '
              'platform healthy, in one place.',
              style: white.copyWith(fontSize: 17, color: Colors.white70),
            ),
            const SizedBox(height: 32),
            for (final line in const [
              'ID checks and order approval',
              'Payments, eSewa (test mode) and settlement',
              'Disputes, reports and moderation',
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    const Icon(
                      Icons.check_circle,
                      color: BrandColors.hotPink,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Text(line, style: white.copyWith(fontSize: 15)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

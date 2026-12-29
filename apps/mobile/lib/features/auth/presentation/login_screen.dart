import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

import '../../../shared/auth_brand_top.dart';
import '../../legal/presentation/legal_links.dart';
import '../application/auth_error_messages.dart';
import '../application/auth_providers.dart';
import 'confirm_email_screen.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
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
          .read(authRepositoryProvider)
          .signIn(email: _email.text, password: _password.text);
      // The router redirect moves a signed-in user to Explore.
    } catch (e) {
      if (!mounted) return;
      if (e is AppException && e.code == 'EMAIL_NOT_CONFIRMED') {
        context.go(confirmEmailLocation(_email.text));
        return;
      }
      setState(() {
        _busy = false;
        _error = friendlyAuthError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // The form sits at the bottom of a navy screen (approved mockups).
    return Scaffold(
      body: BottomFormPanel(
        top: AuthBrandTop(
          title: 'Welcome back',
          subtitle: 'Log in to borrow and lend in the Kathmandu Valley.',
          onBack: () => context.go('/welcome'),
        ),
        form: Form(
          key: _formKey,
          child: AutofillGroup(
            child: Column(
              children: [
                AppTextField(
                  label: 'E-mail',
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.email],
                  validator: validateEmail,
                ),
                const SizedBox(height: 12),
                AppTextField(
                  label: 'Password',
                  controller: _password,
                  obscureText: true,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.password],
                  onSubmitted: (_) => _submit(),
                  validator: (v) =>
                      (v ?? '').isEmpty ? 'Enter your password.' : null,
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  FormError(_error!),
                ],
                const SizedBox(height: 20),
                PrimaryButton(
                  label: 'Log in',
                  loading: _busy,
                  onPressed: _submit,
                ),
                TextButton(
                  onPressed: () => context.go('/forgot-password'),
                  child: const Text('Forgot password?'),
                ),
                TextButton(
                  onPressed: () => context.go('/sign-up'),
                  child: const Text('New here? Create an account'),
                ),
                const LegalLinks(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

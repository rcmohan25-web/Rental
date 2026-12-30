import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

import '../../../shared/auth_brand_top.dart';
import '../../legal/presentation/legal_links.dart';
import '../application/auth_error_messages.dart';
import '../application/auth_providers.dart';
import 'confirm_email_screen.dart';

/// Step 1 of sign-up: only what an account needs. Step 2 is the optional ID upload (`/sign-up/id`). The mobile
/// number is asked for before the first request, message or listing (`ensureIdSubmitted`).
class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({super.key});

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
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
      final result = await ref.read(authRepositoryProvider).signUp(
            email: _email.text,
            password: _password.text,
            fullName: _name.text,
          );
      if (!mounted) return;
      if (result.needsEmailConfirmation) {
        context.go(confirmEmailLocation(_email.text));
      } else {
        context.go('/sign-up/id');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = friendlyAuthError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // The sign-up form sits at the bottom of a navy screen (approved mockups).
    return Scaffold(body: _buildForm());
  }

  Widget _buildForm() {
    return BottomFormPanel(
      top: AuthBrandTop(
        title: 'Create your account',
        subtitle: 'Borrow and lend in Kathmandu, Lalitpur and Bhaktapur.',
        onBack: () => context.go('/welcome'),
      ),
      form: Form(
        key: _formKey,
        child: AutofillGroup(
          child: Column(
            children: [
              AppTextField(
                label: 'Full name',
                controller: _name,
                autofillHints: const [AutofillHints.name],
                textInputAction: TextInputAction.next,
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'Enter your name.' : null,
              ),
              const SizedBox(height: 12),
              AppTextField(
                label: 'E-mail',
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                textInputAction: TextInputAction.next,
                validator: validateEmail,
              ),
              const SizedBox(height: 12),
              AppTextField(
                label: 'Password',
                controller: _password,
                obscureText: true,
                autofillHints: const [AutofillHints.newPassword],
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submit(),
                helperText: 'At least 8 characters.',
                validator: validatePassword,
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                FormError(_error!),
              ],
              const SizedBox(height: 20),
              PrimaryButton(
                label: 'Create account',
                loading: _busy,
                onPressed: _submit,
              ),
              TextButton(
                onPressed: () => context.go('/login'),
                child: const Text('Already have an account? Log in'),
              ),
              const LegalLinks(),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

import '../../../shared/auth_brand_top.dart';
import '../application/auth_error_messages.dart';
import '../application/auth_providers.dart';

enum _Step { email, code, password }

/// Forgot password in three steps on one screen: e-mail address, code from the e-mail, new password.
/// The code signs in, so the user ends in the app and every other device is signed out.
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  _Step _step = _Step.email;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final auth = ref.read(authRepositoryProvider);
    try {
      switch (_step) {
        case _Step.email:
          await auth.sendPasswordResetCode(_email.text);
          _step = _Step.code;
        case _Step.code:
          await auth.confirmPasswordResetCode(
            email: _email.text,
            code: _code.text,
          );
          _step = _Step.password;
        case _Step.password:
          await auth.setNewPassword(_password.text);
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            successMessage('Your new password is saved.'),
          );
          context.go('/explore');
          return;
      }
    } catch (e) {
      _error = friendlyAuthError(e);
    }
    if (mounted) setState(() => _busy = false);
  }

  void _back() {
    if (_step == _Step.code) {
      setState(() {
        _step = _Step.email;
        _code.clear();
        _error = null;
      });
    } else {
      // Signed in already after the code: the guard then moves on to Explore.
      context.go('/login');
    }
  }

  @override
  Widget build(BuildContext context) {
    final (title, subtitle, button) = switch (_step) {
      _Step.email => (
          'Forgot password',
          'We send a code to your e-mail address.',
          'Send code',
        ),
      _Step.code => (
          'Check your e-mail',
          'If ${_email.text.trim()} has an account, a code is on its way. '
              'It works for one hour.',
          'Continue',
        ),
      _Step.password => (
          'New password',
          'Your other devices will be signed out.',
          'Save new password',
        ),
    };
    return Scaffold(
      body: BottomFormPanel(
        top: AuthBrandTop(title: title, subtitle: subtitle, onBack: _back),
        form: Form(
          key: _formKey,
          child: Column(
            children: [
              switch (_step) {
                _Step.email => AppTextField(
                    key: const Key('reset-email'),
                    label: 'E-mail',
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.done,
                    validator: validateEmail,
                  ),
                _Step.code => AppTextField(
                    key: const Key('reset-code'),
                    label: 'Code from the e-mail',
                    controller: _code,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    helperText: 'No e-mail? Look in the spam folder.',
                    validator: validateCode,
                  ),
                _Step.password => AppTextField(
                    label: 'New password',
                    controller: _password,
                    obscureText: true,
                    autofillHints: const [AutofillHints.newPassword],
                    textInputAction: TextInputAction.done,
                    helperText: 'At least 8 characters.',
                    validator: validatePassword,
                  ),
              },
              if (_error != null) ...[
                const SizedBox(height: 12),
                FormError(_error!),
              ],
              const SizedBox(height: 20),
              PrimaryButton(label: button, loading: _busy, onPressed: _submit),
              if (_step == _Step.email)
                TextButton(
                  onPressed: () => context.go('/login'),
                  child: const Text('Back to log in'),
                ),
              if (_step == _Step.code)
                TextButton(
                  onPressed: _busy ? null : _back,
                  child: const Text('Send a new code'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

import '../../../shared/auth_brand_top.dart';
import '../application/auth_error_messages.dart';
import '../application/auth_providers.dart';

String confirmEmailLocation(String email) => Uri(
      path: '/confirm-email',
      queryParameters: {'email': email.trim()},
    ).toString();

/// Asks for the code that proves the e-mail address is the user's own. Reached after sign-up, and
/// from Log in when the address was never confirmed.
class ConfirmEmailScreen extends ConsumerStatefulWidget {
  const ConfirmEmailScreen({required this.email, super.key});

  final String email;

  @override
  ConsumerState<ConfirmEmailScreen> createState() => _ConfirmEmailScreenState();
}

class _ConfirmEmailScreenState extends ConsumerState<ConfirmEmailScreen> {
  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) _error = friendlyAuthError(e);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _confirm() async {
    if (!_formKey.currentState!.validate()) return;
    await _run(() async {
      await ref
          .read(authRepositoryProvider)
          .confirmSignUp(email: widget.email, code: _code.text);
      if (mounted) context.go('/sign-up/id');
    });
  }

  Future<void> _resend() => _run(() async {
        await ref.read(authRepositoryProvider).resendSignUpCode(widget.email);
        if (!mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('New code sent.')));
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: BottomFormPanel(
        top: AuthBrandTop(
          title: 'Confirm your e-mail',
          subtitle: 'Enter the code we sent to ${widget.email}.',
          onBack: () => context.go('/login'),
        ),
        form: Form(
          key: _formKey,
          child: Column(
            children: [
              AppTextField(
                label: 'Code from the e-mail',
                controller: _code,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                validator: validateCode,
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: const TextStyle(color: BrandColors.danger),
                ),
              ],
              const SizedBox(height: 20),
              PrimaryButton(
                label: 'Confirm',
                loading: _busy,
                onPressed: _confirm,
              ),
              TextButton(
                onPressed: _busy ? null : _resend,
                child: const Text('Send a new code'),
              ),
              // The server does not say that an address is taken, so nobody can find out who has an account.
              const Text(
                'No e-mail? Look in the spam folder. If you already have an '
                'account with this address, log in or reset the password.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: BrandColors.textMuted),
              ),
              TextButton(
                onPressed: () => context.go('/login'),
                child: const Text('Go to log in'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

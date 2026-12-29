import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

import '../../auth/application/auth_error_messages.dart';
import '../../auth/application/auth_providers.dart';
import 'change_password_screen.dart' show wrongCurrentPassword;

/// Profile > Change e-mail. Needs the current password, then one code from the old address and one
/// from the new address, so neither a borrowed phone nor a typing mistake can move the account.
class ChangeEmailScreen extends ConsumerStatefulWidget {
  const ChangeEmailScreen({super.key});

  @override
  ConsumerState<ChangeEmailScreen> createState() => _ChangeEmailScreenState();
}

class _ChangeEmailScreenState extends ConsumerState<ChangeEmailScreen> {
  final _formKey = GlobalKey<FormState>();
  final _newEmail = TextEditingController();
  final _password = TextEditingController();
  final _oldCode = TextEditingController();
  final _newCode = TextEditingController();
  late final String _oldEmail =
      ref.read(authRepositoryProvider).currentEmail ?? '';
  bool _sent = false;
  bool _oldConfirmed = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _newEmail.dispose();
    _password.dispose();
    _oldCode.dispose();
    _newCode.dispose();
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
      if (!_sent) {
        await auth.requestEmailChange(
          currentPassword: _password.text,
          newEmail: _newEmail.text,
        );
        _sent = true;
      } else {
        // A code works once, so an accepted one is not sent again when the other was wrong.
        if (!_oldConfirmed) {
          await auth.confirmEmailChange(email: _oldEmail, code: _oldCode.text);
          _oldConfirmed = true;
        }
        await auth.confirmEmailChange(
          email: _newEmail.text,
          code: _newCode.text,
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('You now log in with ${_newEmail.text.trim()}.'),
          ),
        );
        context.go('/profile');
        return;
      }
    } catch (e) {
      _error = friendlyAuthError(
        e,
        overrides: {
          ...wrongCurrentPassword,
          'EMAIL_TAKEN': 'This e-mail already has an account.',
        },
      );
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final newEmail = _newEmail.text.trim();
    return Scaffold(
      appBar: AppBar(title: const Text('Change e-mail')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (!_sent) ...[
              Text(
                'You log in with $_oldEmail. We send a code to this address '
                'and to the new one.',
              ),
              const SizedBox(height: 16),
              AppTextField(
                key: const Key('new-email'),
                label: 'New e-mail',
                controller: _newEmail,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                validator: validateEmail,
              ),
              const SizedBox(height: 12),
              AppTextField(
                key: const Key('email-password'),
                label: 'Current password',
                controller: _password,
                obscureText: true,
                textInputAction: TextInputAction.done,
                validator: (v) =>
                    (v ?? '').isEmpty ? 'Enter your current password.' : null,
              ),
            ] else ...[
              const Text(
                'Enter both codes. They work for one hour. Until then '
                'you keep logging in with your old address.',
              ),
              const SizedBox(height: 16),
              AppTextField(
                key: const Key('old-code'),
                label: 'Code sent to $_oldEmail',
                controller: _oldCode,
                enabled: !_oldConfirmed,
                helperText: _oldConfirmed ? 'Accepted.' : null,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                validator: validateCode,
              ),
              const SizedBox(height: 12),
              AppTextField(
                key: const Key('new-code'),
                label: 'Code sent to $newEmail',
                controller: _newCode,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                validator: validateCode,
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: BrandColors.danger)),
            ],
            const SizedBox(height: 20),
            PrimaryButton(
              label: _sent ? 'Change e-mail' : 'Send codes',
              loading: _busy,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}

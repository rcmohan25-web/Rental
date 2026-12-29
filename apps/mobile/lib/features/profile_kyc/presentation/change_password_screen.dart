import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

import '../../auth/application/auth_error_messages.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/presentation/new_password_fields.dart';

/// Shown when the "Current password" field is wrong (the login text would name the e-mail too).
const Map<String, String> wrongCurrentPassword = {
  'INVALID_CREDENTIALS': 'Your current password is not correct.',
};

/// Profile > Change password. Needs the current password; signs the other devices out.
class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() =>
      _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _password = TextEditingController();
  final _repeat = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _password.dispose();
    _repeat.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).changePassword(
            currentPassword: _current.text,
            newPassword: _password.text,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Your new password is saved.')),
      );
      context.go('/profile');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = friendlyAuthError(e, overrides: wrongCurrentPassword);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Change password')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('Your other devices will be signed out.'),
            const SizedBox(height: 16),
            AppTextField(
              label: 'Current password',
              controller: _current,
              obscureText: true,
              textInputAction: TextInputAction.next,
              validator: (v) =>
                  (v ?? '').isEmpty ? 'Enter your current password.' : null,
            ),
            const SizedBox(height: 12),
            NewPasswordFields(password: _password, repeat: _repeat),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: BrandColors.danger)),
            ],
            const SizedBox(height: 20),
            PrimaryButton(
              label: 'Save new password',
              loading: _busy,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}

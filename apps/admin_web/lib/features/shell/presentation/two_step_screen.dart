import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../application/admin_providers.dart';
import 'admin_sign_in_frame.dart';
import 'qr_code.dart';

/// The second sign-in step: enter the code of the authenticator app, or set the
/// app up first.
class TwoStepScreen extends ConsumerStatefulWidget {
  const TwoStepScreen({super.key});

  @override
  ConsumerState<TwoStepScreen> createState() => _TwoStepScreenState();
}

class _TwoStepScreenState extends ConsumerState<TwoStepScreen> {
  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();
  TwoStepStatus? _status;
  TwoStepKey? _key;
  bool _failed = false;
  bool _busy = false;
  String? _error;

  TwoStepRepository get _repository => ref.read(adminTwoStepRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      var status = await _repository.status();
      TwoStepKey? key;
      if (status == TwoStepStatus.setupNeeded ||
          status == TwoStepStatus.offered) {
        try {
          key = await _repository.startSetup();
        } on AppException catch (e) {
          if (e.code != 'TWO_STEP_REQUIRED') rethrow;
          // The app was set up in another browser in the meantime.
          status = await _repository.status();
        }
      }
      if (!mounted) return;
      if (status == TwoStepStatus.done) return context.go('/');
      setState(() {
        _status = status;
        _key = key;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _retry() {
    setState(() => _failed = false);
    _load();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final key = _key;
    try {
      if (key == null) {
        await _repository.enterCode(_code.text);
      } else {
        await _repository.finishSetup(key, _code.text);
      }
      if (mounted) context.go('/');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = switch (e is AppException ? e.code : null) {
          'INVALID_CODE' =>
            'That code is not right. Enter the one the app shows now, and '
                'check that the time on your phone is set automatically.',
          'TOO_MANY_REQUESTS' => 'Too many tries. Wait a few minutes.',
          'NETWORK' => 'No connection. Check your internet and try again.',
          _ => 'Could not check the code. Please try again.',
        };
      });
    }
  }

  void _skip() {
    ref.read(adminGateProvider).skipTwoStepSetup();
    context.go('/');
  }

  @override
  Widget build(BuildContext context) => AdminSignInFrame(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Two-step sign-in',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 4),
            if (_failed)
              ErrorState(onRetry: _retry)
            else if (_status == null)
              const SizedBox(
                height: 160,
                child: LoadingView(message: 'Checking your account'),
              )
            else
              _form(context),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => ref.read(adminAuthRepositoryProvider).signOut(),
              child: const Text('Sign out'),
            ),
          ],
        ),
      );

  Widget _form(BuildContext context) {
    final key = _key;
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (key == null)
            const Text('Enter the code your authenticator app shows for Rental '
                'Admin.')
          else
            ..._setup(context, key),
          const SizedBox(height: 16),
          AppTextField(
            label: '6-digit code',
            controller: _code,
            keyboardType: TextInputType.number,
            validator: (v) => RegExp(r'^\d{6}$').hasMatch((v ?? '').trim())
                ? null
                : 'Enter the 6 digits.',
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: BrandColors.danger)),
          ],
          const SizedBox(height: 16),
          PrimaryButton(
            label: key == null ? 'Continue' : 'Turn on',
            loading: _busy,
            onPressed: _submit,
          ),
          if (_status == TwoStepStatus.offered) ...[
            const SizedBox(height: 4),
            TextButton(onPressed: _skip, child: const Text('Not now')),
          ],
          if (key == null) ...[
            const SizedBox(height: 12),
            const Text(
              'Lost your phone? Ask the owner of the platform to reset the '
              'second step of your account.',
              style: TextStyle(color: BrandColors.textMuted),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _setup(BuildContext context, TwoStepKey key) => [
        const Text(
          'Admins see IDs and handle money, so a stolen password alone must '
          'not open this panel. Scan the code with an authenticator app, for '
          'example Google Authenticator, then enter the 6 digits it shows.',
        ),
        const SizedBox(height: 12),
        Center(
          child: QrCodeView(
            data: key.uri,
            semanticLabel: 'QR code for your authenticator app',
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Cannot scan? Type this key into the app:',
          style: TextStyle(color: BrandColors.textMuted),
        ),
        Row(
          children: [
            Expanded(child: Text(_grouped(key.secret))),
            IconButton(
              tooltip: 'Copy the key',
              icon: const Icon(Icons.copy),
              onPressed: () =>
                  Clipboard.setData(ClipboardData(text: key.secret)),
            ),
          ],
        ),
      ];

  static String _grouped(String secret) => [
        for (var i = 0; i < secret.length; i += 4)
          secret.substring(i, (i + 4).clamp(0, secret.length)),
      ].join(' ');
}

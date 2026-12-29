import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

import '../application/auth_error_messages.dart';

/// "New password" and "Repeat new password", for the forgotten and the changed password.
class NewPasswordFields extends StatelessWidget {
  const NewPasswordFields({
    required this.password,
    required this.repeat,
    super.key,
  });

  final TextEditingController password;
  final TextEditingController repeat;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AppTextField(
          label: 'New password',
          controller: password,
          obscureText: true,
          textInputAction: TextInputAction.next,
          helperText: 'At least 8 characters.',
          validator: validatePassword,
        ),
        const SizedBox(height: 12),
        AppTextField(
          label: 'Repeat new password',
          controller: repeat,
          obscureText: true,
          textInputAction: TextInputAction.done,
          validator: (v) =>
              v == password.text ? null : 'Passwords do not match.',
        ),
      ],
    );
  }
}

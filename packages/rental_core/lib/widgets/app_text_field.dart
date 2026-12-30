import 'package:material_ui/material_ui.dart';

/// Labelled text field with validation support. A password field has a button that shows what was typed.
class AppTextField extends StatefulWidget {
  const AppTextField({
    required this.label,
    this.controller,
    this.validator,
    this.keyboardType,
    this.obscureText = false,
    this.helperText,
    this.hintText,
    this.maxLines = 1,
    this.enabled = true,
    this.onChanged,
    this.textInputAction,
    this.autofillHints,
    this.onSubmitted,
    super.key,
  });

  final String label;
  final TextEditingController? controller;
  final String? Function(String?)? validator;
  final TextInputType? keyboardType;
  final bool obscureText;
  final String? helperText;
  final String? hintText;
  final int maxLines;
  final bool enabled;
  final ValueChanged<String>? onChanged;
  final TextInputAction? textInputAction;

  /// `AutofillHints`, so that the phone or browser can fill the field in.
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onSubmitted;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  bool _shown = false;

  @override
  Widget build(BuildContext context) {
    final secret = widget.obscureText;
    return TextFormField(
      controller: widget.controller,
      validator: widget.validator,
      keyboardType: widget.keyboardType,
      obscureText: secret && !_shown,
      // Never teach a password to the keyboard, also not while it is shown.
      autocorrect: !secret,
      enableSuggestions: !secret,
      maxLines: secret ? 1 : widget.maxLines,
      enabled: widget.enabled,
      onChanged: widget.onChanged,
      onFieldSubmitted: widget.onSubmitted,
      textInputAction: widget.textInputAction,
      autofillHints: widget.autofillHints,
      decoration: InputDecoration(
        labelText: widget.label,
        helperText: widget.helperText,
        // Large text needs more lines; the default cuts it off after one.
        helperMaxLines: 6,
        errorMaxLines: 6,
        hintText: widget.hintText,
        suffixIcon: secret
            ? IconButton(
                tooltip: _shown ? 'Hide password' : 'Show password',
                icon: Icon(
                  _shown
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
                onPressed: () => setState(() => _shown = !_shown),
              )
            : null,
      ),
    );
  }
}

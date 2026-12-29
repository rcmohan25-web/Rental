import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../../shared/friendly_errors.dart';
import '../application/complaint_providers.dart';

/// Send a complaint to Sapati. Afterwards the screen shows its number and the
/// date of the answer.
class ComplaintFormScreen extends ConsumerStatefulWidget {
  const ComplaintFormScreen({this.bookingId, super.key});

  /// Set when the form was opened from a booking.
  final String? bookingId;

  @override
  ConsumerState<ComplaintFormScreen> createState() =>
      _ComplaintFormScreenState();
}

class _ComplaintFormScreenState extends ConsumerState<ComplaintFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _text = TextEditingController();
  ComplaintCategory? _category;
  bool _busy = false;
  String? _error;
  Complaint? _sent;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final sent = await ref.read(complaintRepositoryProvider).submit(
            category: _category!,
            description: _text.text.trim(),
            bookingId: widget.bookingId,
          );
      ref.invalidate(myComplaintsProvider);
      if (mounted) setState(() => _sent = sent);
    } catch (e) {
      if (!mounted) return;
      setState(
        () => _error = friendlyError(
          e,
          overrides: const {
            'RATE_LIMITED':
                'You already have ${ComplaintLimits.maxOpen} complaints '
                    'without an answer. Wait for one of them, or write to '
                    'support.',
            'NOT_ALLOWED': 'You can only name your own booking.',
          },
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sent = _sent;
    return Scaffold(
      appBar: AppBar(title: const Text('Send a complaint')),
      body: sent == null ? _form() : _Sent(complaint: sent),
    );
  }

  Widget _form() {
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            widget.bookingId == null
                ? 'Tell Sapati what went wrong. You get a number and a date by '
                    'which an admin answers.'
                : 'Tell Sapati what went wrong with this booking. You get a '
                    'number and a date by which an admin answers.',
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<ComplaintCategory>(
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'What is it about?'),
            items: [
              for (final c in ComplaintCategory.values)
                DropdownMenuItem(value: c, child: Text(c.label)),
            ],
            onChanged: _busy ? null : (c) => _category = c,
            validator: (c) => c == null ? 'Choose one.' : null,
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _text,
            enabled: !_busy,
            minLines: 5,
            maxLines: 12,
            maxLength: ComplaintLimits.maxText,
            decoration: const InputDecoration(
              labelText: 'What happened?',
              alignLabelWithHint: true,
              helperText: 'Say what would solve it. Never write passwords or '
                  'card details here.',
              helperMaxLines: 3,
            ),
            validator: (v) => (v ?? '').trim().length < ComplaintLimits.minText
                ? 'Write at least ${ComplaintLimits.minText} characters.'
                : null,
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: BrandColors.danger)),
          ],
          const SizedBox(height: 20),
          PrimaryButton(
            label: 'Send complaint',
            loading: _busy,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}

class _Sent extends StatelessWidget {
  const _Sent({required this.complaint});

  final Complaint complaint;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Icon(
          Icons.mark_email_read_outlined,
          size: 56,
          color: BrandColors.success,
        ),
        const SizedBox(height: 12),
        Text(
          'Sapati received your complaint',
          textAlign: TextAlign.center,
          style: text.titleLarge,
        ),
        const SizedBox(height: 16),
        SelectableText(
          complaint.number,
          textAlign: TextAlign.center,
          style: text.headlineSmall,
        ),
        const SizedBox(height: 16),
        Text(
          'You get an answer by ${Formatters.date(complaint.dueAt.toLocal())}. '
          'It appears here in the app, and you get a notification.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        PrimaryButton(
          label: 'See my complaints',
          onPressed: () => context.pushReplacement('/complaints'),
        ),
      ],
    );
  }
}

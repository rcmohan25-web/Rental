import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

/// The Peer-to-Peer terms with the tick, shown before the first message under a version. Returns the id of
/// the version that was ticked, or null when closed. The server records it together with the message.
Future<String?> showPeerTermsSheet(BuildContext context, PeerTerms terms) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _PeerTermsSheet(terms),
    );

class _PeerTermsSheet extends StatefulWidget {
  const _PeerTermsSheet(this.terms);

  final PeerTerms terms;

  @override
  State<_PeerTermsSheet> createState() => _PeerTermsSheetState();
}

class _PeerTermsSheetState extends State<_PeerTermsSheet> {
  bool _accepted = false;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Peer-to-Peer terms (version ${widget.terms.version})',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            const Text(
              HonestyTexts.termsTemplate,
              style: TextStyle(fontSize: 12, color: BrandColors.textMuted),
            ),
            const SizedBox(height: 8),
            Flexible(
              child: SingleChildScrollView(child: Text(widget.terms.body)),
            ),
            const SizedBox(height: 8),
            TermsCheckbox(
              value: _accepted,
              onChanged: (v) => setState(() => _accepted = v),
              label: 'I have read and accept these terms',
            ),
            const SizedBox(height: 8),
            PrimaryButton(
              label: 'Accept and send message',
              onPressed: _accepted
                  ? () => Navigator.of(context).pop(widget.terms.id)
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

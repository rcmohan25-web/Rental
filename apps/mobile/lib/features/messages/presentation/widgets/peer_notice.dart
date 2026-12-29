import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

/// "Sapati does not handle money here", on the listing and above every conversation.
class PeerNotice extends StatelessWidget {
  const PeerNotice({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: BrandColors.background,
        border: Border.all(color: BrandColors.border),
        borderRadius: BorderRadius.circular(AppTheme.radius),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 20, color: BrandColors.info),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              HonestyTexts.peerToPeer,
              style: TextStyle(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

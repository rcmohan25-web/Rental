import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

/// Picks the optional screenshot of a payout or refund transfer (browser file picker on the web).
/// Tests override [payoutProofPickerProvider]. Owner: Mohan (Build 0.7).
abstract class PayoutProofPicker {
  /// Null when cancelled. Throws AppException IMAGE_TOO_LARGE (over 5 MB) or UNSUPPORTED_FILE.
  Future<ImageUpload?> pick();
}

class BrowserPayoutProofPicker implements PayoutProofPicker {
  BrowserPayoutProofPicker({ImagePicker? picker})
      : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<ImageUpload?> pick() async {
    final file = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 85,
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    if (bytes.length > AppConstants.maxUploadBytes) {
      throw const AppException('Too large.', code: 'IMAGE_TOO_LARGE');
    }
    final name = file.name.toLowerCase();
    final type = file.mimeType ??
        (name.endsWith('.png')
            ? 'image/png'
            : name.endsWith('.webp')
                ? 'image/webp'
                : 'image/jpeg');
    if (!const {'image/jpeg', 'image/png', 'image/webp'}.contains(type)) {
      throw const AppException('Unsupported.', code: 'UNSUPPORTED_FILE');
    }
    return ImageUpload(bytes: bytes, fileName: file.name, contentType: type);
  }
}

final payoutProofPickerProvider = Provider<PayoutProofPicker>(
  (ref) => BrowserPayoutProofPicker(),
);

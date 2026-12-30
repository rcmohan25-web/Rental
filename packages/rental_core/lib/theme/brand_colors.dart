import 'package:material_ui/material_ui.dart';

/// Brand colours from the business notes (see docs/brand/README.md).
abstract final class BrandColors {
  static const Color navy = Color(0xFF0F1B3D);

  /// The brand pink: logo, icons and decoration. White on it is only 3.3:1, so never put text on it or
  /// write text with it; use [pinkStrong].
  static const Color hotPink = Color(0xFFFF3D8B);

  /// The pink of buttons, badges and pink words: 4.9:1 with white, 4.6:1 on the page background.
  static const Color pinkStrong = Color(0xFFD61F69);
  static const Color background = Color(0xFFF7F8FC);
  static const Color surface = Color(0xFFFFFFFF);

  static const Color textPrimary = Color(0xFF0F1B3D);
  static const Color textMuted = Color(0xFF5B6478);
  static const Color border = Color(0xFFE1E4EE);

  /// The edge of an input field, which must be visible by itself (3:1). [border] is for decoration.
  static const Color inputBorder = Color(0xFF7D8598);

  static const Color success = Color(0xFF16724A);
  static const Color warning = Color(0xFF8F5600);
  static const Color danger = Color(0xFFC62828);
  static const Color info = Color(0xFF1565C0);

  // UI refresh, mockups approved 5 Dec 2026.
  /// Lighter navy at the end of the header gradient.
  static const Color navyLight = Color(0xFF233366);

  /// Soft pink tint behind selected chips and badges.
  static const Color pinkTint = Color(0xFFFFE3EF);

  /// Card shadow (navy at 8%).
  static const Color shadow = Color(0x140F1B3D);
}

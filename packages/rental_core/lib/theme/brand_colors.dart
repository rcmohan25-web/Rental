import 'package:material_ui/material_ui.dart';

/// Brand colours from the business notes (see docs/brand/README.md).
abstract final class BrandColors {
  static const Color navy = Color(0xFF0F1B3D);
  static const Color hotPink = Color(0xFFFF3D8B);
  static const Color background = Color(0xFFF7F8FC);
  static const Color surface = Color(0xFFFFFFFF);

  static const Color textPrimary = Color(0xFF0F1B3D);
  static const Color textMuted = Color(0xFF5B6478);
  static const Color border = Color(0xFFE1E4EE);

  static const Color success = Color(0xFF1E8E5A);
  static const Color warning = Color(0xFFB26A00);
  static const Color danger = Color(0xFFC62828);
  static const Color info = Color(0xFF1565C0);

  // Build 1.7 (UI refresh, mockups approved 5 Dec 2026).
  /// Lighter navy at the end of the header gradient.
  static const Color navyLight = Color(0xFF233366);

  /// Soft pink tint behind selected chips and badges.
  static const Color pinkTint = Color(0xFFFFE3EF);

  /// Card shadow (navy at 8%).
  static const Color shadow = Color(0x140F1B3D);
}

import 'package:material_ui/material_ui.dart';

import 'brand_colors.dart';

/// The single app theme (light first). Both apps use [AppTheme.light].
/// Plus Jakarta Sans, rounder corners, borderless cards with a soft shadow, navy
/// gradient headers ([headerGradient]) and a floating navy bottom bar. The navy and hot-pink brand is unchanged.
abstract final class AppTheme {
  /// Inputs and buttons.
  static const double radius = 14;

  /// Cards and sheets.
  static const double cardRadius = 20;

  /// Bundled in rental_core (pubspec `fonts:`).
  static const String fontFamily = 'packages/rental_core/PlusJakartaSans';

  /// Navy gradient of the screen headers and the admin login panel.
  static const LinearGradient headerGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [BrandColors.navy, BrandColors.navyLight],
  );

  /// Soft shadow under cards and the floating bottom bar.
  static const List<BoxShadow> softShadow = [
    BoxShadow(color: BrandColors.shadow, blurRadius: 18, offset: Offset(0, 6)),
  ];

  /// A button is as wide as its label. Full width breaks a page that puts it in a row; [PrimaryButton] and
  /// [SecondaryButton] ask for it themselves.
  static const Size _button = Size(64, 48);

  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(
      seedColor: BrandColors.navy,
      brightness: Brightness.light,
    ).copyWith(
      primary: BrandColors.navy,
      onPrimary: Colors.white,
      secondary: BrandColors.pinkStrong,
      onSecondary: Colors.white,
      surface: BrandColors.surface,
      onSurface: BrandColors.textPrimary,
      error: BrandColors.danger,
      onError: Colors.white,
      outline: BrandColors.inputBorder,
      outlineVariant: BrandColors.border,
    );

    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
    );

    final base = ThemeData(useMaterial3: true, fontFamily: fontFamily);
    final text = base.textTheme
        .copyWith(
          headlineSmall: base.textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w800),
          titleLarge:
              base.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          titleMedium:
              base.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          titleSmall:
              base.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          labelLarge:
              base.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
        )
        .apply(
          bodyColor: BrandColors.textPrimary,
          displayColor: BrandColors.textPrimary,
        );

    return ThemeData(
      useMaterial3: true,
      fontFamily: fontFamily,
      colorScheme: scheme,
      textTheme: text,
      scaffoldBackgroundColor: BrandColors.background,
      appBarTheme: const AppBarTheme(
        backgroundColor: BrandColors.navy,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: BrandColors.pinkStrong,
          foregroundColor: Colors.white,
          disabledBackgroundColor: BrandColors.border,
          disabledForegroundColor: BrandColors.textMuted,
          minimumSize: _button,
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
          shape: shape,
          elevation: 0,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: BrandColors.pinkStrong,
          foregroundColor: Colors.white,
          minimumSize: _button,
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
          shape: shape,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: BrandColors.navy,
          minimumSize: _button,
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
          side: const BorderSide(color: BrandColors.navy, width: 1.5),
          shape: shape,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: BrandColors.navy,
          minimumSize: const Size(48, 48),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: BrandColors.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          borderSide: const BorderSide(color: BrandColors.inputBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          borderSide: const BorderSide(color: BrandColors.inputBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          borderSide: const BorderSide(color: BrandColors.navy, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          borderSide: const BorderSide(color: BrandColors.danger),
        ),
      ),
      // Borderless cards with a soft navy shadow (the mockups).
      cardTheme: CardThemeData(
        color: BrandColors.surface,
        elevation: 3,
        shadowColor: BrandColors.shadow,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: BrandColors.surface,
        selectedColor: BrandColors.pinkTint,
        side: const BorderSide(color: BrandColors.border),
        labelStyle: const TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w600,
          color: BrandColors.navy,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      dividerTheme: const DividerThemeData(
        color: BrandColors.border,
        space: 1,
      ),
      badgeTheme: const BadgeThemeData(
        backgroundColor: BrandColors.pinkStrong,
        textColor: Colors.white,
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: BrandColors.pinkStrong,
        foregroundColor: Colors.white,
        extendedTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
      listTileTheme: const ListTileThemeData(iconColor: BrandColors.navy),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: BrandColors.navy,
        indicatorColor: BrandColors.pinkStrong,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontFamily: fontFamily,
            fontSize: 12,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
            color: Colors.white,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? Colors.white
                : Colors.white70,
          ),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: BrandColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(cardRadius)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: BrandColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: BrandColors.navy,
        contentTextStyle: const TextStyle(
          fontFamily: fontFamily,
          color: Colors.white,
        ),
        shape: shape,
      ),
    );
  }
}

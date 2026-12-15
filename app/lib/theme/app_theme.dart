import 'package:flutter/material.dart';

/// Design tokens from design.md: Deep Purple #6C4CF1, Accent Yellow #FFC93C,
/// Background #F7F5FF, 16px radius buttons, 44px board tokens.
class AppColors {
  const AppColors._();

  static const Color primary = Color(0xFF6C4CF1);
  static const Color primaryDark = Color(0xFF4B2FD6);
  static const Color primarySoft = Color(0xFFEDE8FF);
  static const Color accent = Color(0xFFFFC93C);
  static const Color background = Color(0xFFF7F5FF);
  static const Color surface = Colors.white;
  static const Color textPrimary = Color(0xFF241C4D);
  static const Color textMuted = Color(0xFF6E6790);
  static const Color success = Color(0xFF31B978);
  static const Color danger = Color(0xFFE5484D);

  // Dark mode
  static const Color darkBackground = Color(0xFF14112A);
  static const Color darkSurface = Color(0xFF1E1A3C);
  static const Color darkText = Color(0xFFF4F1FF);
  static const Color darkMuted = Color(0xFFA9A2C9);

  // Player seats: 0 red, 1 green, 2 yellow, 3 blue
  static const List<Color> seats = <Color>[
    Color(0xFFEF5350),
    Color(0xFF43B581),
    Color(0xFFFFC93C),
    Color(0xFF42A5F5),
  ];

  static const List<Color> seatSoft = <Color>[
    Color(0xFFFFEBEA),
    Color(0xFFE6F7EF),
    Color(0xFFFFF7DE),
    Color(0xFFE7F3FE),
  ];

  static Color seat(int index) => seats[index % seats.length];
  static Color seatSoftFor(int index) => seatSoft[index % seatSoft.length];

  static const List<String> seatNames = <String>[
    'Red',
    'Green',
    'Yellow',
    'Blue',
  ];
}

class AppRadii {
  const AppRadii._();
  static const double button = 16;
  static const double card = 20;
  static const double sheet = 28;
}

class AppTheme {
  const AppTheme._();

  /// Bundled typeface (design.md). Declared in pubspec.yaml.
  static const String fontFamily = 'Poppins';

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final bool isDark = brightness == Brightness.dark;
    final ColorScheme scheme = ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      brightness: brightness,
      primary: AppColors.primary,
      secondary: AppColors.accent,
      surface: isDark ? AppColors.darkSurface : AppColors.surface,
    );
    final Color bg = isDark ? AppColors.darkBackground : AppColors.background;
    final Color fg = isDark ? AppColors.darkText : AppColors.textPrimary;
    final Color muted = isDark ? AppColors.darkMuted : AppColors.textMuted;

    TextStyle t(double size, FontWeight weight, {Color? color}) => TextStyle(
          fontFamily: fontFamily,
          fontSize: size,
          fontWeight: weight,
          color: color ?? fg,
          height: 1.25,
          letterSpacing: 0.1,
        );

    return ThemeData(
      useMaterial3: true,
      fontFamily: fontFamily,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      canvasColor: bg,
      splashFactory: InkSparkle.splashFactory,
      textTheme: TextTheme(
        displaySmall: t(34, FontWeight.w800),
        headlineMedium: t(26, FontWeight.w800),
        headlineSmall: t(22, FontWeight.w700),
        titleLarge: t(18, FontWeight.w700),
        titleMedium: t(16, FontWeight.w600),
        bodyLarge: t(15, FontWeight.w500),
        bodyMedium: t(14, FontWeight.normal),
        bodySmall: t(12.5, FontWeight.normal, color: muted),
        labelLarge: t(16, FontWeight.w700),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        foregroundColor: fg,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: t(18, FontWeight.w700),
      ),
      cardTheme: CardThemeData(
        color: isDark ? AppColors.darkSurface : AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.card),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: isDark
              ? Colors.white12
              : AppColors.primary.withValues(alpha: 0.25),
          disabledForegroundColor: isDark ? Colors.white38 : Colors.white70,
          minimumSize: const Size.fromHeight(54),
          elevation: 0,
          textStyle: t(16, FontWeight.w700, color: Colors.white),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.button),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          minimumSize: const Size.fromHeight(54),
          textStyle: t(16, FontWeight.w700, color: AppColors.primary),
          side: const BorderSide(color: AppColors.primary, width: 1.6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.button),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.primary,
          textStyle: t(15, FontWeight.w600, color: AppColors.primary),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? Colors.white.withValues(alpha: 0.06) : Colors.white,
        hintStyle: TextStyle(color: muted),
        labelStyle: TextStyle(color: muted),
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.button),
          borderSide: BorderSide(
            color: isDark ? Colors.white24 : AppColors.primary.withValues(alpha: 0.22),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.button),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.button),
          borderSide: const BorderSide(color: AppColors.danger),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.button),
          borderSide: const BorderSide(color: AppColors.danger, width: 1.8),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.button),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: isDark ? Colors.white10 : Colors.white,
        selectedColor: AppColors.primary,
        labelStyle: TextStyle(color: fg, fontWeight: FontWeight.w600),
        secondaryLabelStyle: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
        ),
        side: BorderSide(
          color: isDark ? Colors.white24 : AppColors.primary.withValues(alpha: 0.18),
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      dividerTheme: DividerThemeData(
        color: isDark ? Colors.white12 : AppColors.primary.withValues(alpha: 0.10),
        thickness: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? AppColors.darkSurface : AppColors.textPrimary,
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.button),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: isDark ? AppColors.darkSurface : Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.sheet)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: isDark ? AppColors.darkSurface : Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.card),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? Colors.white : null,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColors.primary
              : muted.withValues(alpha: 0.3),
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.primary,
      ),
    );
  }
}

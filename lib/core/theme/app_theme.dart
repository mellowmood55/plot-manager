import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Semantic palette for dark cyan / light white themes.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.bg,
    required this.surface,
    required this.surfaceHigh,
    required this.accent,
    required this.accentGreen,
    required this.danger,
    required this.text,
    required this.muted,
    required this.onAccent,
    required this.pulseGlow,
  });

  final Color bg;
  final Color surface;
  final Color surfaceHigh;
  final Color accent;
  final Color accentGreen;
  final Color danger;
  final Color text;
  final Color muted;
  final Color onAccent;
  final Color pulseGlow;

  static const darkCyan = AppPalette(
    bg: Color(0xFF0A1620),
    surface: Color(0xFF122532),
    surfaceHigh: Color(0xFF1A3344),
    accent: Color(0xFF00C2D4),
    accentGreen: Color(0xFF2BB673),
    danger: Color(0xFFE85D4C),
    text: Color(0xFFF2F8FA),
    muted: Color(0xFF8AA8B0),
    onAccent: Color(0xFF041018),
    pulseGlow: Color(0xFF0E3A48),
  );

  static const lightWhite = AppPalette(
    bg: Color(0xFFFAFCFD),
    surface: Color(0xFFFFFFFF),
    surfaceHigh: Color(0xFFEEF4F6),
    accent: Color(0xFF008C99),
    accentGreen: Color(0xFF1F9A5C),
    danger: Color(0xFFD6453A),
    text: Color(0xFF122026),
    muted: Color(0xFF5A7078),
    onAccent: Color(0xFFFFFFFF),
    pulseGlow: Color(0xFFD6EEF2),
  );

  static AppPalette of(BuildContext context) {
    return Theme.of(context).extension<AppPalette>() ?? darkCyan;
  }

  @override
  AppPalette copyWith({
    Color? bg,
    Color? surface,
    Color? surfaceHigh,
    Color? accent,
    Color? accentGreen,
    Color? danger,
    Color? text,
    Color? muted,
    Color? onAccent,
    Color? pulseGlow,
  }) {
    return AppPalette(
      bg: bg ?? this.bg,
      surface: surface ?? this.surface,
      surfaceHigh: surfaceHigh ?? this.surfaceHigh,
      accent: accent ?? this.accent,
      accentGreen: accentGreen ?? this.accentGreen,
      danger: danger ?? this.danger,
      text: text ?? this.text,
      muted: muted ?? this.muted,
      onAccent: onAccent ?? this.onAccent,
      pulseGlow: pulseGlow ?? this.pulseGlow,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      bg: Color.lerp(bg, other.bg, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceHigh: Color.lerp(surfaceHigh, other.surfaceHigh, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentGreen: Color.lerp(accentGreen, other.accentGreen, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      text: Color.lerp(text, other.text, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      pulseGlow: Color.lerp(pulseGlow, other.pulseGlow, t)!,
    );
  }
}

/// Theme-aware colors via [of]/static fields track the active palette bound
/// by [MaterialApp.builder] so call sites recolor with the light/dark toggle.
/// Use *Const aliases only for compile-time default args.
class AppColors {
  AppColors._();

  static AppPalette _active = AppPalette.darkCyan;

  static void bind(AppPalette palette) => _active = palette;

  static AppPalette of(BuildContext context) => AppPalette.of(context);

  // Compile-time constants (dark cyan) for const constructor defaults.
  static const accentConst = Color(0xFF00C2D4);
  static const accentGreenConst = Color(0xFF2BB673);
  static const dangerConst = Color(0xFFE85D4C);
  static const mutedConst = Color(0xFF8AA8B0);
  static const textConst = Color(0xFFF2F8FA);
  static const bgConst = Color(0xFF0A1620);

  // Runtime theme-bound getters.
  static Color get bg => _active.bg;
  static Color get surface => _active.surface;
  static Color get surfaceHigh => _active.surfaceHigh;
  static Color get accent => _active.accent;
  static Color get accentGreen => _active.accentGreen;
  static Color get danger => _active.danger;
  static Color get text => _active.text;
  static Color get muted => _active.muted;
  static Color get onAccent => _active.onAccent;
}

ThemeData buildDarkTheme() => _buildTheme(Brightness.dark, AppPalette.darkCyan);

ThemeData buildLightTheme() =>
    _buildTheme(Brightness.light, AppPalette.lightWhite);

ThemeData buildAppTheme() => buildDarkTheme();

ThemeData _buildTheme(Brightness brightness, AppPalette palette) {
  final isDark = brightness == Brightness.dark;
  final baseText = GoogleFonts.comicNeueTextTheme(
    isDark ? ThemeData.dark().textTheme : ThemeData.light().textTheme,
  ).apply(bodyColor: palette.text, displayColor: palette.text);

  final scheme = isDark
      ? ColorScheme.dark(
          primary: palette.accent,
          secondary: palette.accentGreen,
          surface: palette.surface,
          error: palette.danger,
          onPrimary: palette.onAccent,
          onSecondary: Colors.white,
          onSurface: palette.text,
          onError: Colors.white,
        )
      : ColorScheme.light(
          primary: palette.accent,
          secondary: palette.accentGreen,
          surface: palette.surface,
          error: palette.danger,
          onPrimary: palette.onAccent,
          onSecondary: Colors.white,
          onSurface: palette.text,
          onError: Colors.white,
        );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    scaffoldBackgroundColor: palette.bg,
    colorScheme: scheme,
    extensions: [palette],
    textTheme: baseText,
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      foregroundColor: palette.text,
      titleTextStyle: GoogleFonts.comicNeue(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: palette.text,
      ),
      iconTheme: IconThemeData(color: palette.text),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: palette.surfaceHigh,
      hintStyle: TextStyle(color: palette.muted),
      labelStyle: TextStyle(color: palette.muted),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: palette.accent, width: 1.5),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: palette.accent,
        foregroundColor: palette.onAccent,
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: GoogleFonts.comicNeue(
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: palette.text,
        minimumSize: const Size.fromHeight(52),
        side: BorderSide(color: palette.muted),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: GoogleFonts.comicNeue(
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: palette.surface,
      indicatorColor: palette.accent.withValues(alpha: 0.25),
      labelTextStyle: WidgetStatePropertyAll(
        GoogleFonts.comicNeue(fontWeight: FontWeight.w600, fontSize: 12),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: palette.surfaceHigh,
      labelStyle: GoogleFonts.comicNeue(color: palette.text),
      side: BorderSide.none,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: palette.surfaceHigh,
      contentTextStyle: GoogleFonts.comicNeue(color: palette.text),
    ),
    dividerColor: palette.muted.withValues(alpha: 0.25),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: palette.accent,
      foregroundColor: palette.onAccent,
    ),
  );
}

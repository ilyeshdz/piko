import 'package:material_ui/material_ui.dart';

import '../ui/tokens.dart';

export '../ui/tokens.dart';

abstract final class PikoTheme {
  static ThemeData forPreset(PikoThemePreset preset) {
    final brightness = preset.isDark ? Brightness.dark : Brightness.light;
    return _build(brightness, PikoColors.forPreset(preset));
  }

  static ThemeData customized(
    PikoThemePreset preset, {
    required Color primaryColor,
    required String fontFamily,
    bool highContrast = false,
  }) {
    final base = PikoColors.forPreset(preset);
    final colors = base.copyWith(
      accent: primaryColor,
      accentHover: Color.lerp(primaryColor, Colors.white, 0.12)!,
      accentSoft: primaryColor.withValues(alpha: 0.16),
      textPrimary: highContrast
          ? (preset.isDark ? const Color(0xFFFFFFFF) : const Color(0xFF000000))
          : base.textPrimary,
      textSecondary: highContrast
          ? (preset.isDark ? const Color(0xFFE6EAF0) : const Color(0xFF17191D))
          : base.textSecondary,
      textMuted: highContrast
          ? (preset.isDark ? const Color(0xFFCFD5DE) : const Color(0xFF30343B))
          : base.textMuted,
    );
    final theme = _build(
      preset.isDark ? Brightness.dark : Brightness.light,
      colors,
    );
    if (fontFamily == 'Default') return theme;
    return theme.copyWith(
      textTheme: theme.textTheme.apply(fontFamily: fontFamily),
      primaryTextTheme: theme.primaryTextTheme.apply(fontFamily: fontFamily),
    );
  }

  static ThemeData dark() => _build(Brightness.dark, PikoColors.oled);
  static ThemeData light() => _build(Brightness.light, PikoColors.light);

  static ThemeData _build(Brightness brightness, PikoColors colors) {
    final scheme = ColorScheme.fromSeed(
      seedColor: colors.accent,
      brightness: brightness,
      primary: colors.accent,
      surface: colors.chatBg,
      error: colors.danger,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: colors.chatBg,
      dividerColor: colors.border,
      extensions: <ThemeExtension<dynamic>>[colors],
      splashFactory: NoSplash.splashFactory,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.composerBg,
        hintStyle: TextStyle(color: colors.textMuted, fontSize: 13),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 10,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(PikoRadii.md),
          borderSide: BorderSide(color: colors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(PikoRadii.md),
          borderSide: BorderSide(color: colors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(PikoRadii.md),
          borderSide: BorderSide(color: colors.accent, width: 1.5),
        ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts_lite.dart';

import '../ui/tokens.dart';

export '../ui/tokens.dart';

const List<String> kPikoEmojiFontFallback = <String>[
  'Apple Color Emoji',
  'Segoe UI Emoji',
  'Noto Color Emoji',
];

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
    Map<String, String> customColors = const <String, String>{},
  }) {
    final base = PikoColors.forPreset(preset).withHexValues(customColors);
    final accent = customColors.containsKey('accent')
        ? base.accent
        : primaryColor;
    final colors = base.copyWith(
      accent: accent,
      accentHover: customColors.containsKey('accentHover')
          ? base.accentHover
          : preset.isDark
          ? Color.lerp(accent, Colors.white, 0.12)!
          : Color.lerp(accent, Colors.black, 0.10)!,
      accentSoft: customColors.containsKey('accentSoft')
          ? base.accentSoft
          : accent.withValues(alpha: 0.16),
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
    if (GoogleFontsLite.fontsMap.containsKey(fontFamily)) {
      return theme.copyWith(
        textTheme: GoogleFontsLite.getTextTheme(
          fontFamily,
          theme.textTheme,
        ).apply(fontFamilyFallback: kPikoEmojiFontFallback),
        primaryTextTheme: GoogleFontsLite.getTextTheme(
          fontFamily,
          theme.primaryTextTheme,
        ).apply(fontFamilyFallback: kPikoEmojiFontFallback),
      );
    }
    return theme.copyWith(
      textTheme: theme.textTheme.apply(
        fontFamily: fontFamily,
        fontFamilyFallback: kPikoEmojiFontFallback,
      ),
      primaryTextTheme: theme.primaryTextTheme.apply(
        fontFamily: fontFamily,
        fontFamilyFallback: kPikoEmojiFontFallback,
      ),
    );
  }

  static ThemeData _build(Brightness brightness, PikoColors colors) {
    final scheme = ColorScheme.fromSeed(
      seedColor: colors.accent,
      brightness: brightness,
      primary: colors.accent,
      surface: colors.chatBg,
      error: colors.danger,
    );
    final baseTheme = brightness == Brightness.dark
        ? ThemeData.dark(useMaterial3: true)
        : ThemeData.light(useMaterial3: true);
    final textTheme = baseTheme.textTheme.apply(
      fontFamilyFallback: kPikoEmojiFontFallback,
    );
    final primaryTextTheme = baseTheme.primaryTextTheme.apply(
      fontFamilyFallback: kPikoEmojiFontFallback,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      textTheme: textTheme,
      primaryTextTheme: primaryTextTheme,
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

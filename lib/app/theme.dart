import 'package:material_ui/material_ui.dart';

/// Obsidian surface palette designed for a dense desktop chat layout.
class PikoColors extends ThemeExtension<PikoColors> {
  const PikoColors({
    required this.railBg,
    required this.sidebarBg,
    required this.chatBg,
    required this.composerBg,
    required this.footerBg,
    required this.searchBg,
    required this.hoverBg,
    required this.activeItemBg,
    required this.codePillBg,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accent,
    required this.accentSoft,
    required this.unreadBannerBg,
    required this.newDividerRed,
    required this.online,
    required this.idle,
    required this.dnd,
    required this.offline,
    required this.danger,
  });

  final Color railBg;
  final Color sidebarBg;
  final Color chatBg;
  final Color composerBg;
  final Color footerBg;
  final Color searchBg;
  final Color hoverBg;
  final Color activeItemBg;
  final Color codePillBg;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color accent;
  final Color accentSoft;
  final Color unreadBannerBg;
  final Color newDividerRed;
  final Color online;
  final Color idle;
  final Color dnd;
  final Color offline;
  final Color danger;

  static const PikoColors dark = PikoColors(
    railBg: Color(0xFF0E0F11),
    sidebarBg: Color(0xFF141517),
    chatBg: Color(0xFF191A1D),
    composerBg: Color(0xFF202226),
    footerBg: Color(0xFF111214),
    searchBg: Color(0xFF101113),
    hoverBg: Color(0xFF1F2125),
    activeItemBg: Color(0xFF26282D),
    codePillBg: Color(0xFF26282D),
    border: Color(0xFF222428),
    textPrimary: Color(0xFFF2F3F5),
    textSecondary: Color(0xFFB5BAC1),
    textMuted: Color(0xFF80848E),
    accent: Color(0xFF5865F2),
    accentSoft: Color(0x265865F2),
    unreadBannerBg: Color(0xFF9E7454),
    newDividerRed: Color(0xFFE05252),
    online: Color(0xFF23A55A),
    idle: Color(0xFFF0B232),
    dnd: Color(0xFFF23F43),
    offline: Color(0xFF6D727D),
    danger: Color(0xFFF23F43),
  );

  static const PikoColors light = PikoColors(
    railBg: Color(0xFFE3E5E9),
    sidebarBg: Color(0xFFF2F3F5),
    chatBg: Color(0xFFFFFFFF),
    composerBg: Color(0xFFEBEDEF),
    footerBg: Color(0xFFE6E8EC),
    searchBg: Color(0xFFE8EAEE),
    hoverBg: Color(0xFFE9EBEF),
    activeItemBg: Color(0xFFDCDFE5),
    codePillBg: Color(0xFFECEEF2),
    border: Color(0xFFDCDFE6),
    textPrimary: Color(0xFF111214),
    textSecondary: Color(0xFF474C56),
    textMuted: Color(0xFF6D727D),
    accent: Color(0xFF5865F2),
    accentSoft: Color(0x1F5865F2),
    unreadBannerBg: Color(0xFFA67855),
    newDividerRed: Color(0xFFD93F3F),
    online: Color(0xFF1F8E4D),
    idle: Color(0xFFC48A17),
    dnd: Color(0xFFD93337),
    offline: Color(0xFF949BA4),
    danger: Color(0xFFD93337),
  );

  Color presenceColor(String? status) {
    return switch (status) {
      'online' => online,
      'idle' => idle,
      'dnd' => dnd,
      _ => offline,
    };
  }

  @override
  PikoColors copyWith({
    Color? railBg,
    Color? sidebarBg,
    Color? chatBg,
    Color? composerBg,
    Color? footerBg,
    Color? searchBg,
    Color? hoverBg,
    Color? activeItemBg,
    Color? codePillBg,
    Color? border,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? accent,
    Color? accentSoft,
    Color? unreadBannerBg,
    Color? newDividerRed,
    Color? online,
    Color? idle,
    Color? dnd,
    Color? offline,
    Color? danger,
  }) {
    return PikoColors(
      railBg: railBg ?? this.railBg,
      sidebarBg: sidebarBg ?? this.sidebarBg,
      chatBg: chatBg ?? this.chatBg,
      composerBg: composerBg ?? this.composerBg,
      footerBg: footerBg ?? this.footerBg,
      searchBg: searchBg ?? this.searchBg,
      hoverBg: hoverBg ?? this.hoverBg,
      activeItemBg: activeItemBg ?? this.activeItemBg,
      codePillBg: codePillBg ?? this.codePillBg,
      border: border ?? this.border,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      accent: accent ?? this.accent,
      accentSoft: accentSoft ?? this.accentSoft,
      unreadBannerBg: unreadBannerBg ?? this.unreadBannerBg,
      newDividerRed: newDividerRed ?? this.newDividerRed,
      online: online ?? this.online,
      idle: idle ?? this.idle,
      dnd: dnd ?? this.dnd,
      offline: offline ?? this.offline,
      danger: danger ?? this.danger,
    );
  }

  @override
  PikoColors lerp(ThemeExtension<PikoColors>? other, double t) {
    if (other is! PikoColors) return this;
    return PikoColors(
      railBg: Color.lerp(railBg, other.railBg, t)!,
      sidebarBg: Color.lerp(sidebarBg, other.sidebarBg, t)!,
      chatBg: Color.lerp(chatBg, other.chatBg, t)!,
      composerBg: Color.lerp(composerBg, other.composerBg, t)!,
      footerBg: Color.lerp(footerBg, other.footerBg, t)!,
      searchBg: Color.lerp(searchBg, other.searchBg, t)!,
      hoverBg: Color.lerp(hoverBg, other.hoverBg, t)!,
      activeItemBg: Color.lerp(activeItemBg, other.activeItemBg, t)!,
      codePillBg: Color.lerp(codePillBg, other.codePillBg, t)!,
      border: Color.lerp(border, other.border, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      unreadBannerBg: Color.lerp(unreadBannerBg, other.unreadBannerBg, t)!,
      newDividerRed: Color.lerp(newDividerRed, other.newDividerRed, t)!,
      online: Color.lerp(online, other.online, t)!,
      idle: Color.lerp(idle, other.idle, t)!,
      dnd: Color.lerp(dnd, other.dnd, t)!,
      offline: Color.lerp(offline, other.offline, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
    );
  }
}

abstract final class PikoTheme {
  static ThemeData dark() => _build(Brightness.dark, PikoColors.dark);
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
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: colors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: colors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: colors.accent, width: 1.5),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 400),
        decoration: BoxDecoration(
          color: const Color(0xFF0A0B0D),
          borderRadius: BorderRadius.circular(6),
        ),
        textStyle: const TextStyle(color: Colors.white, fontSize: 12),
      ),
    );
  }
}

extension PikoColorsBuildContext on BuildContext {
  PikoColors get pikoColors =>
      Theme.of(this).extension<PikoColors>() ?? PikoColors.dark;
}

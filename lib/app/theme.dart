import 'package:material_ui/material_ui.dart';

/// Surface palette tokens for Piko's desktop shell.
class PikoColors extends ThemeExtension<PikoColors> {
  const PikoColors({
    required this.railBg,
    required this.sidebarBg,
    required this.chatBg,
    required this.composerBg,
    required this.hoverBg,
    required this.activeItemBg,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accent,
    required this.accentSoft,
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
  final Color hoverBg;
  final Color activeItemBg;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color accent;
  final Color accentSoft;
  final Color online;
  final Color idle;
  final Color dnd;
  final Color offline;
  final Color danger;

  static const PikoColors dark = PikoColors(
    railBg: Color(0xFF0E0F13),
    sidebarBg: Color(0xFF14161C),
    chatBg: Color(0xFF1A1D24),
    composerBg: Color(0xFF232732),
    hoverBg: Color(0xFF232630),
    activeItemBg: Color(0xFF2B2F3C),
    border: Color(0xFF262A35),
    textPrimary: Color(0xFFF3F4F6),
    textSecondary: Color(0xFFB6BCC8),
    textMuted: Color(0xFF7B8294),
    accent: Color(0xFF6366F1),
    accentSoft: Color(0x336366F1),
    online: Color(0xFF22C55E),
    idle: Color(0xFFF59E0B),
    dnd: Color(0xFFEF4444),
    offline: Color(0xFF64748B),
    danger: Color(0xFFEF4444),
  );

  static const PikoColors light = PikoColors(
    railBg: Color(0xFFE5E7EE),
    sidebarBg: Color(0xFFF0F2F6),
    chatBg: Color(0xFFFFFFFF),
    composerBg: Color(0xFFF3F4F8),
    hoverBg: Color(0xFFE7EAF1),
    activeItemBg: Color(0xFFDCE1EC),
    border: Color(0xFFDDE1EA),
    textPrimary: Color(0xFF14161D),
    textSecondary: Color(0xFF474E61),
    textMuted: Color(0xFF747C90),
    accent: Color(0xFF4F46E5),
    accentSoft: Color(0x1F4F46E5),
    online: Color(0xFF16A34A),
    idle: Color(0xFFD97706),
    dnd: Color(0xFFDC2626),
    offline: Color(0xFF94A3B8),
    danger: Color(0xFFDC2626),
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
    Color? hoverBg,
    Color? activeItemBg,
    Color? border,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? accent,
    Color? accentSoft,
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
      hoverBg: hoverBg ?? this.hoverBg,
      activeItemBg: activeItemBg ?? this.activeItemBg,
      border: border ?? this.border,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      accent: accent ?? this.accent,
      accentSoft: accentSoft ?? this.accentSoft,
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
      hoverBg: Color.lerp(hoverBg, other.hoverBg, t)!,
      activeItemBg: Color.lerp(activeItemBg, other.activeItemBg, t)!,
      border: Color.lerp(border, other.border, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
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
        hintStyle: TextStyle(color: colors.textMuted, fontSize: 13.5),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: colors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: colors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: colors.accent, width: 1.5),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 450),
        decoration: BoxDecoration(
          color: brightness == Brightness.dark
              ? const Color(0xFF0A0B0E)
              : const Color(0xFF1F2430),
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

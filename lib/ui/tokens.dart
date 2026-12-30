import 'package:material_ui/material_ui.dart';

/// Visual theme presets available inside Piko Settings → Appearance.
enum PikoThemePreset {
  oled('OLED Black', 'Pure pitch-black OLED surfaces'),
  obsidian('Obsidian', 'Soft charcoal dark contrast'),
  light('Light', 'Crisp daylight desktop surfaces');

  const PikoThemePreset(this.label, this.description);
  final String label;
  final String description;

  bool get isDark => this != PikoThemePreset.light;
}

/// Shared corner radii across Piko's desktop component kit.
abstract final class PikoRadii {
  static const double xs = 4;
  static const double sm = 6;
  static const double md = 8;
  static const double lg = 10;
  static const double xl = 12;
}

/// Snappy desktop animation timing and curves across Piko primitives.
abstract final class PikoMotion {
  static const Duration instant = Duration(milliseconds: 65);
  static const Duration fast = Duration(milliseconds: 90);
  static const Duration snappy = Duration(milliseconds: 115);
  static const Duration overlay = Duration(milliseconds: 130);
  static const Curve curve = Curves.easeOutCubic;
  static const Curve spring = Cubic(0.22, 1.12, 0.36, 1.0);
}

/// Design tokens for Piko's desktop UI.
class PikoColors extends ThemeExtension<PikoColors> {
  const PikoColors({
    required this.titlebarBg,
    required this.railBg,
    required this.sidebarBg,
    required this.chatBg,
    required this.surfaceElevated,
    required this.composerBg,
    required this.footerBg,
    required this.searchBg,
    required this.hoverBg,
    required this.activeItemBg,
    required this.codePillBg,
    required this.border,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accent,
    required this.accentHover,
    required this.accentSoft,
    required this.unreadBannerBg,
    required this.newDividerRed,
    required this.online,
    required this.idle,
    required this.dnd,
    required this.offline,
    required this.danger,
    required this.link,
    required this.reactionGold,
    required this.reactionGoldBright,
    required this.reactionBorder,
    required this.reactionBackground,
    required this.reactionBackgroundStrong,
    required this.reactionText,
    required this.reactionGlow,
  });

  final Color titlebarBg;
  final Color railBg;
  final Color sidebarBg;
  final Color chatBg;
  final Color surfaceElevated;
  final Color composerBg;
  final Color footerBg;
  final Color searchBg;
  final Color hoverBg;
  final Color activeItemBg;
  final Color codePillBg;
  final Color border;
  final Color borderStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color accent;
  final Color accentHover;
  final Color accentSoft;
  final Color unreadBannerBg;
  final Color newDividerRed;
  final Color online;
  final Color idle;
  final Color dnd;
  final Color offline;
  final Color danger;
  final Color link;
  final Color reactionGold;
  final Color reactionGoldBright;
  final Color reactionBorder;
  final Color reactionBackground;
  final Color reactionBackgroundStrong;
  final Color reactionText;
  final Color reactionGlow;

  static const String defaultAccentHex = '#A855FF';
  static const Color defaultAccent = Color(0xFFA855FF);

  /// Pure OLED pitch-black palette for OLED desktop displays.
  static const PikoColors oled = PikoColors(
    titlebarBg: Color(0xFF040406),
    railBg: Color(0xFF000000),
    sidebarBg: Color(0xFF060608),
    chatBg: Color(0xFF0B0B0D),
    surfaceElevated: Color(0xFF121216),
    composerBg: Color(0xFF141418),
    footerBg: Color(0xFF08080B),
    searchBg: Color(0xFF0B0B0E),
    hoverBg: Color(0xFF18181D),
    activeItemBg: Color(0xFF1E1E24),
    codePillBg: Color(0xFF1D1D23),
    border: Color(0xFF1C1C22),
    borderStrong: Color(0xFF2B2B34),
    textPrimary: Color(0xFFF3F4F6),
    textSecondary: Color(0xFFB4B7C0),
    textMuted: Color(0xFF787B85),
    accent: Color(0xFFA855FF),
    accentHover: Color(0xFFB369FF),
    accentSoft: Color(0x26A855FF),
    unreadBannerBg: Color(0xFF9E7454),
    newDividerRed: Color(0xFFE05252),
    online: Color(0xFF23A55A),
    idle: Color(0xFFF0B232),
    dnd: Color(0xFFF23F43),
    offline: Color(0xFF6D727D),
    danger: Color(0xFFF23F43),
    link: Color(0xFF5CAEFF),
    reactionGold: Color(0xFFF6C24A),
    reactionGoldBright: Color(0xFFFFE39A),
    reactionBorder: Color(0xFFF7C758),
    reactionBackground: Color(0x2BF6C24A),
    reactionBackgroundStrong: Color(0x45F6C24A),
    reactionText: Color(0xFFFFE6AD),
    reactionGlow: Color(0x6BF6C24A),
  );

  /// Softer dark charcoal alternative.
  static const PikoColors obsidian = PikoColors(
    titlebarBg: Color(0xFF0A0B0D),
    railBg: Color(0xFF0E0F11),
    sidebarBg: Color(0xFF141517),
    chatBg: Color(0xFF191A1D),
    surfaceElevated: Color(0xFF1F2126),
    composerBg: Color(0xFF202226),
    footerBg: Color(0xFF111214),
    searchBg: Color(0xFF101113),
    hoverBg: Color(0xFF1F2125),
    activeItemBg: Color(0xFF26282D),
    codePillBg: Color(0xFF26282D),
    border: Color(0xFF222428),
    borderStrong: Color(0xFF33363E),
    textPrimary: Color(0xFFF2F3F5),
    textSecondary: Color(0xFFB5BAC1),
    textMuted: Color(0xFF80848E),
    accent: Color(0xFFA855FF),
    accentHover: Color(0xFFB369FF),
    accentSoft: Color(0x26A855FF),
    unreadBannerBg: Color(0xFF9E7454),
    newDividerRed: Color(0xFFE05252),
    online: Color(0xFF23A55A),
    idle: Color(0xFFF0B232),
    dnd: Color(0xFFF23F43),
    offline: Color(0xFF6D727D),
    danger: Color(0xFFF23F43),
    link: Color(0xFF5CAEFF),
    reactionGold: Color(0xFFF6C24A),
    reactionGoldBright: Color(0xFFFFE39A),
    reactionBorder: Color(0xFFF7C758),
    reactionBackground: Color(0x2BF6C24A),
    reactionBackgroundStrong: Color(0x45F6C24A),
    reactionText: Color(0xFFFFE6AD),
    reactionGlow: Color(0x6BF6C24A),
  );

  /// Crisp light palette.
  static const PikoColors light = PikoColors(
    titlebarBg: Color(0xFFEAECEF),
    railBg: Color(0xFFE3E5E9),
    sidebarBg: Color(0xFFF2F3F5),
    chatBg: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFFFFFFF),
    composerBg: Color(0xFFEBEDEF),
    footerBg: Color(0xFFE6E8EC),
    searchBg: Color(0xFFE8EAEE),
    hoverBg: Color(0xFFE9EBEF),
    activeItemBg: Color(0xFFDCDFE5),
    codePillBg: Color(0xFFECEEF2),
    border: Color(0xFFDCDFE6),
    borderStrong: Color(0xFFC6CAD4),
    textPrimary: Color(0xFF111214),
    textSecondary: Color(0xFF474C56),
    textMuted: Color(0xFF6D727D),
    accent: Color(0xFFA855FF),
    accentHover: Color(0xFF974CE6),
    accentSoft: Color(0x1FA855FF),
    unreadBannerBg: Color(0xFFA67855),
    newDividerRed: Color(0xFFD93F3F),
    online: Color(0xFF1F8E4D),
    idle: Color(0xFFC48A17),
    dnd: Color(0xFFD93337),
    offline: Color(0xFF949BA4),
    danger: Color(0xFFD93337),
    link: Color(0xFF1D6CE0),
    reactionGold: Color(0xFFB47700),
    reactionGoldBright: Color(0xFF8C5B00),
    reactionBorder: Color(0xFFD49A17),
    reactionBackground: Color(0xFFFFF2CC),
    reactionBackgroundStrong: Color(0xFFFFE49A),
    reactionText: Color(0xFF684600),
    reactionGlow: Color(0x47D49A17),
  );

  static PikoColors forPreset(PikoThemePreset preset) {
    return switch (preset) {
      PikoThemePreset.oled => oled,
      PikoThemePreset.obsidian => obsidian,
      PikoThemePreset.light => light,
    };
  }

  /// Stable names used by `.design` theme files and the appearance editor.
  static const List<String> editableColorTokens = <String>[
    'titlebarBg',
    'railBg',
    'sidebarBg',
    'chatBg',
    'surfaceElevated',
    'composerBg',
    'footerBg',
    'searchBg',
    'hoverBg',
    'activeItemBg',
    'codePillBg',
    'border',
    'borderStrong',
    'textPrimary',
    'textSecondary',
    'textMuted',
    'accent',
    'accentHover',
    'accentSoft',
    'unreadBannerBg',
    'newDividerRed',
    'online',
    'idle',
    'dnd',
    'offline',
    'danger',
    'link',
    'reactionGold',
    'reactionGoldBright',
    'reactionBorder',
    'reactionBackground',
    'reactionBackgroundStrong',
    'reactionText',
    'reactionGlow',
  ];

  String colorHex(String token) {
    final value = switch (token) {
      'titlebarBg' => titlebarBg,
      'railBg' => railBg,
      'sidebarBg' => sidebarBg,
      'chatBg' => chatBg,
      'surfaceElevated' => surfaceElevated,
      'composerBg' => composerBg,
      'footerBg' => footerBg,
      'searchBg' => searchBg,
      'hoverBg' => hoverBg,
      'activeItemBg' => activeItemBg,
      'codePillBg' => codePillBg,
      'border' => border,
      'borderStrong' => borderStrong,
      'textPrimary' => textPrimary,
      'textSecondary' => textSecondary,
      'textMuted' => textMuted,
      'accent' => accent,
      'accentHover' => accentHover,
      'accentSoft' => accentSoft,
      'unreadBannerBg' => unreadBannerBg,
      'newDividerRed' => newDividerRed,
      'online' => online,
      'idle' => idle,
      'dnd' => dnd,
      'offline' => offline,
      'danger' => danger,
      'link' => link,
      'reactionGold' => reactionGold,
      'reactionGoldBright' => reactionGoldBright,
      'reactionBorder' => reactionBorder,
      'reactionBackground' => reactionBackground,
      'reactionBackgroundStrong' => reactionBackgroundStrong,
      'reactionText' => reactionText,
      'reactionGlow' => reactionGlow,
      _ => throw ArgumentError.value(
        token,
        'token',
        'Unknown Piko color token',
      ),
    };
    return '#${value.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}';
  }

  PikoColors withHexValues(Map<String, String> values) {
    final parsed = <String, Color>{};
    for (final entry in values.entries) {
      if (!editableColorTokens.contains(entry.key)) continue;
      final hex = entry.value.replaceFirst('#', '');
      if (!RegExp(r'^(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$').hasMatch(hex)) {
        continue;
      }
      final integer = int.parse(hex, radix: 16);
      parsed[entry.key] = Color(
        hex.length == 6 ? 0xFF000000 | integer : integer,
      );
    }
    return copyWith(
      titlebarBg: parsed['titlebarBg'],
      railBg: parsed['railBg'],
      sidebarBg: parsed['sidebarBg'],
      chatBg: parsed['chatBg'],
      surfaceElevated: parsed['surfaceElevated'],
      composerBg: parsed['composerBg'],
      footerBg: parsed['footerBg'],
      searchBg: parsed['searchBg'],
      hoverBg: parsed['hoverBg'],
      activeItemBg: parsed['activeItemBg'],
      codePillBg: parsed['codePillBg'],
      border: parsed['border'],
      borderStrong: parsed['borderStrong'],
      textPrimary: parsed['textPrimary'],
      textSecondary: parsed['textSecondary'],
      textMuted: parsed['textMuted'],
      accent: parsed['accent'],
      accentHover: parsed['accentHover'],
      accentSoft: parsed['accentSoft'],
      unreadBannerBg: parsed['unreadBannerBg'],
      newDividerRed: parsed['newDividerRed'],
      online: parsed['online'],
      idle: parsed['idle'],
      dnd: parsed['dnd'],
      offline: parsed['offline'],
      danger: parsed['danger'],
      link: parsed['link'],
      reactionGold: parsed['reactionGold'],
      reactionGoldBright: parsed['reactionGoldBright'],
      reactionBorder: parsed['reactionBorder'],
      reactionBackground: parsed['reactionBackground'],
      reactionBackgroundStrong: parsed['reactionBackgroundStrong'],
      reactionText: parsed['reactionText'],
      reactionGlow: parsed['reactionGlow'],
    );
  }

  Color presenceColor(String? status) {
    return switch (status) {
      'online' => online,
      'idle' => idle,
      'dnd' => dnd,
      _ => offline,
    };
  }

  String presenceLabel(String? status) {
    return switch (status) {
      'online' => 'Online',
      'idle' => 'Idle',
      'dnd' => 'Do Not Disturb',
      _ => 'Invisible',
    };
  }

  @override
  PikoColors copyWith({
    Color? titlebarBg,
    Color? railBg,
    Color? sidebarBg,
    Color? chatBg,
    Color? surfaceElevated,
    Color? composerBg,
    Color? footerBg,
    Color? searchBg,
    Color? hoverBg,
    Color? activeItemBg,
    Color? codePillBg,
    Color? border,
    Color? borderStrong,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? accent,
    Color? accentHover,
    Color? accentSoft,
    Color? unreadBannerBg,
    Color? newDividerRed,
    Color? online,
    Color? idle,
    Color? dnd,
    Color? offline,
    Color? danger,
    Color? link,
    Color? reactionGold,
    Color? reactionGoldBright,
    Color? reactionBorder,
    Color? reactionBackground,
    Color? reactionBackgroundStrong,
    Color? reactionText,
    Color? reactionGlow,
  }) {
    return PikoColors(
      titlebarBg: titlebarBg ?? this.titlebarBg,
      railBg: railBg ?? this.railBg,
      sidebarBg: sidebarBg ?? this.sidebarBg,
      chatBg: chatBg ?? this.chatBg,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      composerBg: composerBg ?? this.composerBg,
      footerBg: footerBg ?? this.footerBg,
      searchBg: searchBg ?? this.searchBg,
      hoverBg: hoverBg ?? this.hoverBg,
      activeItemBg: activeItemBg ?? this.activeItemBg,
      codePillBg: codePillBg ?? this.codePillBg,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      accent: accent ?? this.accent,
      accentHover: accentHover ?? this.accentHover,
      accentSoft: accentSoft ?? this.accentSoft,
      unreadBannerBg: unreadBannerBg ?? this.unreadBannerBg,
      newDividerRed: newDividerRed ?? this.newDividerRed,
      online: online ?? this.online,
      idle: idle ?? this.idle,
      dnd: dnd ?? this.dnd,
      offline: offline ?? this.offline,
      danger: danger ?? this.danger,
      link: link ?? this.link,
      reactionGold: reactionGold ?? this.reactionGold,
      reactionGoldBright: reactionGoldBright ?? this.reactionGoldBright,
      reactionBorder: reactionBorder ?? this.reactionBorder,
      reactionBackground: reactionBackground ?? this.reactionBackground,
      reactionBackgroundStrong:
          reactionBackgroundStrong ?? this.reactionBackgroundStrong,
      reactionText: reactionText ?? this.reactionText,
      reactionGlow: reactionGlow ?? this.reactionGlow,
    );
  }

  @override
  PikoColors lerp(ThemeExtension<PikoColors>? other, double t) {
    if (other is! PikoColors) return this;
    return PikoColors(
      titlebarBg: Color.lerp(titlebarBg, other.titlebarBg, t)!,
      railBg: Color.lerp(railBg, other.railBg, t)!,
      sidebarBg: Color.lerp(sidebarBg, other.sidebarBg, t)!,
      chatBg: Color.lerp(chatBg, other.chatBg, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      composerBg: Color.lerp(composerBg, other.composerBg, t)!,
      footerBg: Color.lerp(footerBg, other.footerBg, t)!,
      searchBg: Color.lerp(searchBg, other.searchBg, t)!,
      hoverBg: Color.lerp(hoverBg, other.hoverBg, t)!,
      activeItemBg: Color.lerp(activeItemBg, other.activeItemBg, t)!,
      codePillBg: Color.lerp(codePillBg, other.codePillBg, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentHover: Color.lerp(accentHover, other.accentHover, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      unreadBannerBg: Color.lerp(unreadBannerBg, other.unreadBannerBg, t)!,
      newDividerRed: Color.lerp(newDividerRed, other.newDividerRed, t)!,
      online: Color.lerp(online, other.online, t)!,
      idle: Color.lerp(idle, other.idle, t)!,
      dnd: Color.lerp(dnd, other.dnd, t)!,
      offline: Color.lerp(offline, other.offline, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      link: Color.lerp(link, other.link, t)!,
      reactionGold: Color.lerp(reactionGold, other.reactionGold, t)!,
      reactionGoldBright: Color.lerp(
        reactionGoldBright,
        other.reactionGoldBright,
        t,
      )!,
      reactionBorder: Color.lerp(reactionBorder, other.reactionBorder, t)!,
      reactionBackground: Color.lerp(
        reactionBackground,
        other.reactionBackground,
        t,
      )!,
      reactionBackgroundStrong: Color.lerp(
        reactionBackgroundStrong,
        other.reactionBackgroundStrong,
        t,
      )!,
      reactionText: Color.lerp(reactionText, other.reactionText, t)!,
      reactionGlow: Color.lerp(reactionGlow, other.reactionGlow, t)!,
    );
  }
}

extension PikoColorsBuildContext on BuildContext {
  PikoColors get pikoColors =>
      Theme.of(this).extension<PikoColors>() ?? PikoColors.oled;
}

/// Monospace stack that resolves on macOS, Windows and Linux. The bare
/// `monospace` family is not installed on macOS and falls back per glyph,
/// which renders IDs with mismatched digit shapes.
const String kPikoMonospaceFamily = 'Menlo';
const List<String> kPikoMonospaceFallback = <String>[
  'SF Mono',
  'Consolas',
  'DejaVu Sans Mono',
  'Roboto Mono',
  'Liberation Mono',
  'Courier New',
];

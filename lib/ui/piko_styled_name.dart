import 'package:material_ui/material_ui.dart';

import '../core/models/profile.dart';
import 'tokens.dart';

const List<String> _emojiFallback = <String>[
  'Apple Color Emoji',
  'Segoe UI Emoji',
  'Noto Color Emoji',
];

Color? _parseHex6(String? hex) {
  if (hex == null || hex.isEmpty) return null;
  final clean = hex.startsWith('#') ? hex.substring(1) : hex;
  if (clean.length != 6) return null;
  final value = int.tryParse(clean, radix: 16);
  if (value == null) return null;
  return Color(0xFF000000 | value);
}

/// Renders a user's display name honoring their Yapin `name_style` font enum,
/// solid or two-stop linear gradient color, and optional hover underline.
class PikoStyledName extends StatefulWidget {
  const PikoStyledName({
    super.key,
    required this.text,
    this.nameStyle,
    this.fallbackColor,
    this.fontSize = 13.5,
    this.fontWeight = FontWeight.w600,
    this.letterSpacing,
    this.maxLines = 1,
    this.overflow = TextOverflow.ellipsis,
    this.hoverUnderline = false,
  });

  final String text;
  final YapinNameStyle? nameStyle;
  final Color? fallbackColor;
  final double fontSize;
  final FontWeight fontWeight;
  final double? letterSpacing;
  final int maxLines;
  final TextOverflow overflow;
  final bool hoverUnderline;

  @override
  State<PikoStyledName> createState() => _PikoStyledNameState();
}

class _PikoStyledNameState extends State<PikoStyledName> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final style = _buildTextStyle(colors);
    final background = colors.surfaceElevated;
    final minimumContrast =
        widget.fontSize >= 18 &&
            widget.fontWeight.value >= FontWeight.w700.value
        ? 3.0
        : 4.5;
    final c1 = _readableColor(
      _parseHex6(widget.nameStyle?.color),
      background,
      minimumContrast,
    );
    final c2 = _readableColor(
      _parseHex6(widget.nameStyle?.color2),
      background,
      minimumContrast,
    );
    final underline = widget.hoverUnderline && _hovered;

    Widget child;
    if (c1 != null && c2 != null) {
      child = ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (bounds) => LinearGradient(
          colors: <Color>[c1, c2],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ).createShader(Rect.fromLTWH(0, 0, bounds.width, bounds.height)),
        child: Text(
          widget.text,
          maxLines: widget.maxLines,
          overflow: widget.overflow,
          style: style.copyWith(
            color: Colors.white,
            decoration: underline ? TextDecoration.underline : null,
            decorationColor: Colors.white,
          ),
        ),
      );
    } else {
      final resolvedColor = c1 ?? widget.fallbackColor ?? colors.textPrimary;
      child = Text(
        widget.text,
        maxLines: widget.maxLines,
        overflow: widget.overflow,
        style: style.copyWith(
          color: resolvedColor,
          decoration: underline ? TextDecoration.underline : null,
          decorationColor: resolvedColor,
        ),
      );
    }

    if (!widget.hoverUnderline) return child;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: child,
    );
  }

  Color? _readableColor(Color? color, Color background, double minimum) {
    if (color == null || _contrastRatio(color, background) >= minimum) {
      return color;
    }

    // Find the smallest lightness change that preserves the requested color
    // hue while making it readable on the elevated profile surface.
    final toward = background.computeLuminance() > 0.5
        ? const Color(0xFF000000)
        : const Color(0xFFFFFFFF);
    var low = 0.0;
    var high = 1.0;
    for (var i = 0; i < 16; i++) {
      final amount = (low + high) / 2;
      final candidate = Color.lerp(color, toward, amount)!;
      if (_contrastRatio(candidate, background) >= minimum) {
        high = amount;
      } else {
        low = amount;
      }
    }
    return Color.lerp(color, toward, high);
  }

  double _contrastRatio(Color foreground, Color background) {
    final first = foreground.computeLuminance();
    final second = background.computeLuminance();
    final lighter = first > second ? first : second;
    final darker = first > second ? second : first;
    return (lighter + 0.05) / (darker + 0.05);
  }

  TextStyle _buildTextStyle(PikoColors colors) {
    final fontKey = widget.nameStyle?.font;
    String? family;
    List<String> fallback = _emojiFallback;
    var resolvedWeight = widget.fontWeight;
    var resolvedSpacing = widget.letterSpacing;

    switch (fontKey) {
      case 'serif':
        family = 'Georgia';
        fallback = const <String>[
          'Times New Roman',
          'Noto Serif',
          ..._emojiFallback,
        ];
      case 'mono':
        family = 'Menlo';
        fallback = const <String>[
          'Cascadia Mono',
          'Consolas',
          'DejaVu Sans Mono',
          'monospace',
          ..._emojiFallback,
        ];
      case 'hand':
        family = 'Bradley Hand';
        fallback = const <String>[
          'Segoe Print',
          'Caveat',
          'cursive',
          ..._emojiFallback,
        ];
      case 'pixel':
        family = 'Menlo';
        fallback = const <String>[
          'Consolas',
          'DejaVu Sans Mono',
          'monospace',
          ..._emojiFallback,
        ];
        resolvedSpacing = (widget.letterSpacing ?? 0) + 0.6;
      case 'display':
        family = 'Avenir Next';
        fallback = const <String>[
          'Segoe UI',
          'Inter',
          'Noto Sans',
          'sans-serif',
          ..._emojiFallback,
        ];
        resolvedWeight = FontWeight.w800;
      case 'comic':
        family = 'Chalkboard SE';
        fallback = const <String>[
          'Comic Sans MS',
          'Noto Sans',
          'cursive',
          ..._emojiFallback,
        ];
      case 'rounded':
        family = 'SF Pro Rounded';
        fallback = const <String>[
          'Segoe UI',
          'Nunito',
          'Noto Sans',
          'sans-serif',
          ..._emojiFallback,
        ];
        resolvedWeight = FontWeight.w700;
      default:
        break;
    }

    return TextStyle(
      fontFamily: family,
      fontFamilyFallback: fallback,
      fontSize: widget.fontSize,
      fontWeight: resolvedWeight,
      letterSpacing: resolvedSpacing,
      color: widget.fallbackColor ?? colors.textPrimary,
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../core/models/profile.dart';
import 'piko_nameplate.dart';
import 'tokens.dart';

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
    this.nameBanner,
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

  /// Optional nameplate image path from Yapin's `name_banner` profile field.
  final String? nameBanner;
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
    final banner = widget.nameBanner?.trim();
    final hasNameplate =
        banner != null && banner.isNotEmpty && banner != 'none';
    final style = _buildTextStyle(colors).copyWith(
      shadows: hasNameplate
          ? const <Shadow>[
              Shadow(
                color: Color(0xB3000000),
                blurRadius: 2,
                offset: Offset(0, 1),
              ),
            ]
          : null,
    );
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
      final resolvedColor =
          c1 ??
          (hasNameplate
              ? Colors.white
              : widget.fallbackColor ?? colors.textPrimary);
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

    if (hasNameplate) {
      child = PikoNameplate(
        value: banner,
        minHeight: widget.fontSize * 1.35,
        child: child,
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
    var resolvedWeight = widget.fontWeight;
    var resolvedSpacing = widget.letterSpacing;

    switch (fontKey) {
      case 'serif':
        family = 'Georgia';
      case 'mono':
        family = 'Menlo';
      case 'hand':
        family = 'Bradley Hand';
      case 'pixel':
        family = 'Menlo';
        resolvedSpacing = (widget.letterSpacing ?? 0) + 0.6;
      case 'display':
        family = 'Avenir Next';
        resolvedWeight = FontWeight.w800;
      case 'comic':
        family = 'Chalkboard SE';
      case 'rounded':
        family = 'SF Pro Rounded';
        resolvedWeight = FontWeight.w700;
      default:
        break;
    }

    return TextStyle(
      fontFamily: family,
      fontSize: widget.fontSize,
      fontWeight: resolvedWeight,
      letterSpacing: resolvedSpacing,
      color: widget.fallbackColor ?? colors.textPrimary,
    );
  }
}

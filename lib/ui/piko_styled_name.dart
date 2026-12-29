import 'package:material_ui/material_ui.dart';

import '../core/models/profile.dart';
import 'tokens.dart';

Color? _parseHex6(String? hex) {
  if (hex == null || hex.isEmpty) return null;
  final clean = hex.startsWith('#') ? hex.substring(1) : hex;
  if (clean.length != 6) return null;
  final value = int.tryParse(clean, radix: 16);
  if (value == null) return null;
  return Color(0xFF000000 | value);
}

/// Renders a user's display name honoring their Yapin `name_style` font enum
/// and solid or two-stop linear gradient color.
class PikoStyledName extends StatelessWidget {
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
  });

  final String text;
  final YapinNameStyle? nameStyle;
  final Color? fallbackColor;
  final double fontSize;
  final FontWeight fontWeight;
  final double? letterSpacing;
  final int maxLines;
  final TextOverflow overflow;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final style = _buildTextStyle(colors);
    final c1 = _parseHex6(nameStyle?.color);
    final c2 = _parseHex6(nameStyle?.color2);

    if (c1 != null && c2 != null) {
      return ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (bounds) => LinearGradient(
          colors: <Color>[c1, c2],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ).createShader(Rect.fromLTWH(0, 0, bounds.width, bounds.height)),
        child: Text(
          text,
          maxLines: maxLines,
          overflow: overflow,
          style: style.copyWith(color: Colors.white),
        ),
      );
    }

    return Text(
      text,
      maxLines: maxLines,
      overflow: overflow,
      style: style.copyWith(color: c1 ?? fallbackColor ?? colors.textPrimary),
    );
  }

  TextStyle _buildTextStyle(PikoColors colors) {
    final fontKey = nameStyle?.font;
    String? family;
    var resolvedWeight = fontWeight;
    var resolvedSpacing = letterSpacing;

    switch (fontKey) {
      case 'serif':
        family = 'Georgia';
      case 'mono':
        family = 'Menlo';
      case 'hand':
        family = 'Bradley Hand';
      case 'pixel':
        family = 'Menlo';
        resolvedSpacing = (letterSpacing ?? 0) + 0.6;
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
      fontSize: fontSize,
      fontWeight: resolvedWeight,
      letterSpacing: resolvedSpacing,
      color: fallbackColor ?? colors.textPrimary,
    );
  }
}

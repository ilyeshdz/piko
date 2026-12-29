import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// Piko brand mark rendered from the shared branding SVG asset.
class PikoLogo extends StatelessWidget {
  const PikoLogo({
    super.key,
    this.size = 64,
    this.semanticLabel = 'Piko logo',
  });

  /// Height of the mark in logical pixels; width follows the SVG aspect ratio.
  final double size;
  final String? semanticLabel;

  static const String assetPath = 'assets/branding/piko_logo.svg';

  @override
  Widget build(BuildContext context) {
    final mark = SvgPicture.asset(
      assetPath,
      height: size,
      fit: BoxFit.contain,
      excludeFromSemantics: true,
    );

    if (semanticLabel == null) return mark;

    return Semantics(
      label: semanticLabel,
      image: true,
      child: mark,
    );
  }
}

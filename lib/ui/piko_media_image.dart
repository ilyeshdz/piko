import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// Unified network media widget supporting SVG, animated GIF, and raster images
/// without distorting non-square assets or stripping GIF animation frames.
class PikoMediaImage extends StatelessWidget {
  const PikoMediaImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.alignment = Alignment.center,
    this.cacheWidth,
    this.errorWidget,
    this.placeholderWidget,
  });

  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Alignment alignment;
  final int? cacheWidth;
  final Widget? errorWidget;
  final Widget? placeholderWidget;

  @override
  Widget build(BuildContext context) {
    final cleanPath = url.toLowerCase().split('?').first.split('#').first;
    final isSvg = cleanPath.endsWith('.svg');
    final isGif = cleanPath.endsWith('.gif');

    if (isSvg) {
      return SvgPicture.network(
        url,
        width: width,
        height: height,
        fit: fit,
        alignment: alignment,
        placeholderBuilder: placeholderWidget != null
            ? (_) => placeholderWidget!
            : null,
        errorBuilder: (_, _, _) => errorWidget ?? const SizedBox.shrink(),
      );
    }

    return Image.network(
      url,
      width: width,
      height: height,
      cacheWidth: isGif ? null : cacheWidth,
      fit: fit,
      alignment: alignment,
      errorBuilder: (_, _, _) => errorWidget ?? const SizedBox.shrink(),
    );
  }
}

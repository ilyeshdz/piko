import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import 'piko_image_cache.dart';

/// Unified network media widget supporting SVG, animated GIF/WebP, and raster
/// images with bounded aspect-preserving decoding.
class PikoMediaImage extends StatelessWidget {
  const PikoMediaImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.alignment = Alignment.center,
    this.cacheWidth,
    this.cacheHeight,
    this.opacity,
    this.errorWidget,
    this.placeholderWidget,
  });

  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Alignment alignment;
  final int? cacheWidth;
  final int? cacheHeight;
  final Animation<double>? opacity;
  final Widget? errorWidget;
  final Widget? placeholderWidget;

  @override
  Widget build(BuildContext context) {
    final cleanPath = url.toLowerCase().split('?').first.split('#').first;
    final isSvg = cleanPath.endsWith('.svg');

    if (isSvg) {
      final svgOpacity = opacity?.value;
      return SvgPicture.network(
        url,
        width: width,
        height: height,
        fit: fit,
        alignment: alignment,
        colorFilter: svgOpacity != null && svgOpacity < 1.0
            ? ColorFilter.mode(
                Colors.white.withValues(alpha: svgOpacity.clamp(0.0, 1.0)),
                BlendMode.modulate,
              )
            : null,
        placeholderBuilder: placeholderWidget != null
            ? (_) => placeholderWidget!
            : null,
        errorBuilder: (_, _, _) => errorWidget ?? const SizedBox.shrink(),
      );
    }

    final maxW = cacheWidth != null
        ? PikoImageCache.quantize(cacheWidth!)
        : null;
    final maxH = cacheHeight != null
        ? PikoImageCache.quantize(cacheHeight!)
        : (maxW != null ? PikoImageCache.quantize(maxW * 2, max: 1024) : null);

    return Image(
      image: PikoImageCache.boundedNetworkProvider(
        url,
        maxWidth: maxW,
        maxHeight: maxH,
      ),
      width: width,
      height: height,
      fit: fit,
      alignment: alignment,
      opacity: opacity,
      filterQuality: FilterQuality.low,
      errorBuilder: (_, _, _) => errorWidget ?? const SizedBox.shrink(),
    );
  }
}

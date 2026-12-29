import 'package:material_ui/material_ui.dart';

import 'piko_image_cache.dart';
import 'tokens.dart';

/// Rounded square server icon with bounded image decoding and initials
/// fallback.
class PikoServerIcon extends StatelessWidget {
  const PikoServerIcon({
    super.key,
    required this.initials,
    this.imageUrl,
    this.size = 42,
    this.borderRadius = PikoRadii.lg,
    this.selected = false,
    this.fontSize,
    this.backgroundColor,
    this.borderColor,
    this.borderWidth = 1,
  });

  final String initials;
  final String? imageUrl;
  final double size;
  final double borderRadius;
  final bool selected;
  final double? fontSize;
  final Color? backgroundColor;
  final Color? borderColor;
  final double borderWidth;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final decodePx = PikoImageCache.quantize(
      (size * 2).round(),
      min: 64,
      max: 256,
    );

    final fallback = Center(
      child: Text(
        initials,
        style: TextStyle(
          color: selected ? Colors.white : colors.textPrimary,
          fontWeight: FontWeight.w700,
          fontSize: fontSize ?? (size >= 36 ? 13.5 : 8.5),
        ),
      ),
    );

    final innerRadius = borderColor != null
        ? (borderRadius - borderWidth).clamp(0.0, borderRadius)
        : borderRadius;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(borderRadius),
        border: borderColor != null
            ? Border.all(color: borderColor!, width: borderWidth)
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(innerRadius),
        child: imageUrl != null
            ? Image(
                image: PikoImageCache.boundedNetworkProvider(
                  imageUrl!,
                  maxWidth: decodePx,
                  maxHeight: decodePx,
                ),
                width: size,
                height: size,
                fit: BoxFit.cover,
                filterQuality: FilterQuality.low,
                errorBuilder: (_, _, _) => fallback,
              )
            : fallback,
      ),
    );
  }
}

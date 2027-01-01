import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../core/network/yapin_media_url.dart';
import 'piko_cosmetics_scope.dart';
import 'piko_image_cache.dart';
import 'tokens.dart';

/// Circular desktop avatar with initials fallback, bucketed resized network
/// image, thick card cutout ring, presence dot, and real Yapin `avatar_deco`
/// SVG/PNG asset rendering.
class PikoAvatar extends StatelessWidget {
  const PikoAvatar({
    super.key,
    required this.initials,
    this.imageUrl,
    this.imageProvider,
    this.radius = 16,
    this.tint,
    this.presenceStatus,
    this.cutoutColor,
    this.showRing = false,
    this.decoration,
    this.ignoreCosmeticsScope = false,
    this.opacity = 1.0,
  });

  final String initials;
  final String? imageUrl;
  final ImageProvider? imageProvider;
  final double radius;
  final Color? tint;
  final String? presenceStatus;
  final Color? cutoutColor;
  final bool showRing;

  /// Optional Yapin decoration token:
  /// - `c:<path>` (community decoration asset in R2 `avatars` bucket)
  /// - `fx:<effect>` (`glow`, `rainbow`, `fire`, `ice`, `gold`, `sparkle`, `galaxy`, `neon`, `hearts`, `toxic`)
  /// - built-in SVG asset slug (`flames`, `crown`, `halo`, `horns`, `cat`, `wings`, `headphones`, `laurel`, `snow`, `hearts`, `stars`, `lightning`)
  final String? decoration;
  final bool ignoreCosmeticsScope;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final clampedOpacity = opacity.clamp(0.0, 1.0);
    final imageOpacity = clampedOpacity < 1.0
        ? AlwaysStoppedAnimation<double>(clampedOpacity)
        : null;
    final accent = tint ?? colors.accent;
    final ring = cutoutColor ?? colors.sidebarBg;
    final outerSize = radius * 2 + (showRing ? 8 : 0);
    final dotSize = (radius * 0.62).clamp(8.0, 18.0);
    final decodePx = PikoImageCache.avatarBucket(radius);
    final initialsWidget = Container(
      width: radius * 2,
      height: radius * 2,
      color: accent.withValues(alpha: 0.24 * clampedOpacity),
      alignment: Alignment.center,
      child: Text(
        initials,
        style: TextStyle(
          color: accent.withValues(alpha: accent.a * clampedOpacity),
          fontSize: radius * 0.72,
          fontWeight: FontWeight.w700,
        ),
      ),
    );

    final avatar = ClipOval(
      child: SizedBox(
        width: radius * 2,
        height: radius * 2,
        child: imageProvider != null
            ? Image(
                image: PikoImageCache.boundedProvider(
                  imageProvider!,
                  maxWidth: decodePx,
                  maxHeight: decodePx,
                ),
                width: radius * 2,
                height: radius * 2,
                fit: BoxFit.cover,
                opacity: imageOpacity,
                filterQuality: FilterQuality.low,
                errorBuilder: (_, _, _) => initialsWidget,
              )
            : imageUrl != null
            ? PikoDecorativeImage(
                url: imageUrl!,
                size: radius * 2,
                decodePx: decodePx,
                opacity: imageOpacity,
                fallback: initialsWidget,
              )
            : initialsWidget,
      ),
    );

    final showDeco =
        ignoreCosmeticsScope ||
        PikoCosmeticsScope.of(context).effectiveAvatarDecorations;
    final deco = showDeco ? decoration?.trim() : null;
    Widget? decoOverlay;
    if (deco != null && deco.isNotEmpty) {
      if (deco.startsWith('fx:')) {
        final fxColors = _effectColors(deco.substring(3).toLowerCase());
        if (fxColors != null) {
          final fxSize = radius * 2 + 6;
          decoOverlay = IgnorePointer(
            child: CustomPaint(
              size: Size.square(fxSize),
              painter: _FxRingPainter(
                colors: clampedOpacity < 1.0
                    ? fxColors
                          .map((c) => c.withValues(alpha: c.a * clampedOpacity))
                          .toList()
                    : fxColors,
                strokeWidth: radius >= 24 ? 2.6 : 1.8,
                glowBlur: radius >= 24 ? 6 : 3,
              ),
            ),
          );
        }
      } else {
        final resolved = YapinMediaUrlBuilder.resolveAvatarDecoration(deco);
        final fallbackIcon = _builtInFallbackOverlay(
          deco.toLowerCase(),
          ring,
          clampedOpacity,
        );
        if (resolved != null) {
          final decoSize = outerSize * (deco.startsWith('c:') ? 1.24 : 1.28);
          final decoDecodePx = PikoImageCache.avatarBucket(decoSize / 2);
          decoOverlay = IgnorePointer(
            child: OverflowBox(
              maxWidth: decoSize,
              maxHeight: decoSize,
              child: resolved.isSvg
                  ? SvgPicture.network(
                      resolved.url,
                      width: decoSize,
                      height: decoSize,
                      fit: BoxFit.contain,
                      colorFilter: clampedOpacity < 1.0
                          ? ColorFilter.mode(
                              Colors.white.withValues(alpha: clampedOpacity),
                              BlendMode.modulate,
                            )
                          : null,
                      placeholderBuilder: (_) => const SizedBox.shrink(),
                      errorBuilder: (_, _, _) =>
                          fallbackIcon ?? const SizedBox.shrink(),
                    )
                  : Builder(
                      builder: (context) {
                        final paused = !TickerMode.valuesOf(context).enabled;
                        final source = resolved.url;
                        return Image(
                          gaplessPlayback: true,
                          key: ValueKey(source),
                          image: PikoImageCache.decorativeProvider(
                            source,
                            paused: paused,
                            maxWidth: decoDecodePx,
                            maxHeight: decoDecodePx,
                          ),
                          width: decoSize,
                          height: decoSize,
                          fit: BoxFit.contain,
                          opacity: imageOpacity,
                          filterQuality: FilterQuality.low,
                          errorBuilder: (_, _, _) =>
                              fallbackIcon ?? const SizedBox.shrink(),
                        );
                      },
                    ),
            ),
          );
        } else {
          decoOverlay = fallbackIcon;
        }
      }
    }

    final dotColor = presenceStatus != null
        ? colors.presenceColor(presenceStatus!)
        : null;

    final result = SizedBox(
      width: outerSize,
      height: outerSize,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: <Widget>[
          if (showRing)
            Container(
              width: outerSize,
              height: outerSize,
              decoration: BoxDecoration(color: ring, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: avatar,
            )
          else
            avatar,
          ?decoOverlay,
          if (dotColor != null)
            Positioned(
              right: showRing ? 1 : -1,
              bottom: showRing ? 1 : -1,
              child: Container(
                width: dotSize,
                height: dotSize,
                decoration: BoxDecoration(
                  color: dotColor.withValues(
                    alpha: dotColor.a * clampedOpacity,
                  ),
                  shape: BoxShape.circle,
                  border: Border.all(color: ring, width: dotSize >= 14 ? 3 : 2),
                ),
              ),
            ),
        ],
      ),
    );
    if (ignoreCosmeticsScope ||
        (imageUrl == null && imageProvider == null && decoOverlay == null)) {
      return result;
    }
    return PikoDecorativeMotion(child: result);
  }

  Widget? _builtInFallbackOverlay(
    String name,
    Color ring,
    double clampedOpacity,
  ) {
    final spec = _builtInDeco(name);
    if (spec == null) return null;
    return IgnorePointer(
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: <Widget>[
          Container(
            width: radius * 2 + 3,
            height: radius * 2 + 3,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: spec.color.withValues(alpha: 0.85 * clampedOpacity),
                width: radius >= 24 ? 2.5 : 1.6,
              ),
            ),
          ),
          Positioned(
            top: radius >= 24 ? -7 : -4,
            child: Container(
              padding: EdgeInsets.all(radius >= 24 ? 2 : 1),
              decoration: BoxDecoration(color: ring, shape: BoxShape.circle),
              child: Icon(
                spec.icon,
                size: radius >= 24 ? 15 : 10,
                color: spec.color.withValues(
                  alpha: spec.color.a * clampedOpacity,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Color>? _effectColors(String name) {
    switch (name) {
      case 'glow':
        return const <Color>[
          Color(0xFF60A5FA),
          Color(0xFF818CF8),
          Color(0xFF60A5FA),
        ];
      case 'rainbow':
        return const <Color>[
          Color(0xFFEF4444),
          Color(0xFFF59E0B),
          Color(0xFF10B981),
          Color(0xFF3B82F6),
          Color(0xFFA855F7),
          Color(0xFFEF4444),
        ];
      case 'fire':
        return const <Color>[
          Color(0xFFEF4444),
          Color(0xFFF97316),
          Color(0xFFFACC15),
          Color(0xFFEF4444),
        ];
      case 'ice':
        return const <Color>[
          Color(0xFF06B6D4),
          Color(0xFFBAE6FD),
          Color(0xFF38BDF8),
          Color(0xFF06B6D4),
        ];
      case 'gold':
        return const <Color>[
          Color(0xFFF59E0B),
          Color(0xFFFDE68A),
          Color(0xFFD97706),
          Color(0xFFF59E0B),
        ];
      case 'sparkle':
        return const <Color>[
          Color(0xFFF472B6),
          Color(0xFFFEF08A),
          Color(0xFFC084FC),
          Color(0xFFF472B6),
        ];
      case 'galaxy':
        return const <Color>[
          Color(0xFF6366F1),
          Color(0xFFA855F7),
          Color(0xFFEC4899),
          Color(0xFF6366F1),
        ];
      case 'neon':
        return const <Color>[
          Color(0xFF22D3EE),
          Color(0xFF818CF8),
          Color(0xFFF472B6),
          Color(0xFF22D3EE),
        ];
      case 'hearts':
        return const <Color>[
          Color(0xFFFB7185),
          Color(0xFFF43F5E),
          Color(0xFFFDA4AF),
          Color(0xFFFB7185),
        ];
      case 'toxic':
        return const <Color>[
          Color(0xFF4ADE80),
          Color(0xFFA3E635),
          Color(0xFF16A34A),
          Color(0xFF4ADE80),
        ];
      default:
        return null;
    }
  }

  ({IconData icon, Color color})? _builtInDeco(String name) {
    switch (name) {
      case 'flames':
        return (icon: LucideIcons.flame, color: const Color(0xFFF97316));
      case 'crown':
        return (icon: LucideIcons.crown, color: const Color(0xFFF59E0B));
      case 'halo':
        return (icon: LucideIcons.sun, color: const Color(0xFFFDE047));
      case 'horns':
        return (icon: LucideIcons.flame, color: const Color(0xFFEF4444));
      case 'cat':
        return (icon: LucideIcons.pawPrint, color: const Color(0xFFF472B6));
      case 'wings':
        return (icon: LucideIcons.wind, color: const Color(0xFFBAE6FD));
      case 'headphones':
        return (icon: LucideIcons.headphones, color: const Color(0xFF818CF8));
      case 'laurel':
        return (icon: LucideIcons.leaf, color: const Color(0xFF34D399));
      case 'snow':
        return (icon: LucideIcons.snowflake, color: const Color(0xFF7DD3FC));
      case 'hearts':
        return (icon: LucideIcons.heart, color: const Color(0xFFFB7185));
      case 'stars':
        return (icon: LucideIcons.sparkles, color: const Color(0xFFFBBF24));
      case 'lightning':
        return (icon: LucideIcons.bolt, color: const Color(0xFFFACC15));
      default:
        return null;
    }
  }
}

class _FxRingPainter extends CustomPainter {
  const _FxRingPainter({
    required this.colors,
    required this.strokeWidth,
    required this.glowBlur,
  });

  final List<Color> colors;
  final double strokeWidth;
  final double glowBlur;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final center = rect.center;
    final radius = (size.shortestSide - strokeWidth) / 2;
    if (radius <= 0) return;

    final shader = SweepGradient(colors: colors).createShader(rect);
    final glowPaint = Paint()
      ..shader = shader
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth + 1
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, glowBlur);
    canvas.drawCircle(center, radius, glowPaint);

    final ringPaint = Paint()
      ..shader = shader
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, ringPaint);
  }

  @override
  bool shouldRepaint(covariant _FxRingPainter oldDelegate) =>
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.glowBlur != glowBlur ||
      oldDelegate.colors.length != colors.length ||
      !_sameColors(oldDelegate.colors, colors);

  bool _sameColors(List<Color> a, List<Color> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

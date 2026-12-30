import 'package:flutter/scheduler.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// Shared cache tuning, decode-size bucketing, and bounded image providers
/// so static images, animated GIFs/WebPs, and SVGs stay lean on desktop RAM.
abstract final class PikoImageCache {
  static const int defaultMaxEntries = 96;
  static const int defaultMaxBytes = 32 << 20;
  // The bundled Fluent emoji set contains hundreds of separate SVGs. Keep
  // enough compiled vectors resident to avoid reparsing them during fast
  // picker scrolling, while retaining a bounded memory budget.
  static const int defaultSvgMaxEntries = 1024;
  static const int defaultSvgMaxBytes = 24 << 20;

  static const List<int> _buckets = <int>[64, 128, 256, 384, 512, 768, 1024];

  static bool _trimScheduled = false;

  /// Applies desktop RAM budgets to both Flutter's raster [ImageCache] and
  /// `flutter_svg`'s compiled vector cache.
  static void configureCaches() {
    PaintingBinding.instance.imageCache.maximumSize = defaultMaxEntries;
    PaintingBinding.instance.imageCache.maximumSizeBytes = defaultMaxBytes;
    svg.cache.maximumSize = defaultSvgMaxEntries;
    svg.cache.maximumByteSize = defaultSvgMaxBytes;
  }

  /// Drops offscreen keep-alive raster entries without touching images
  /// currently mounted in the tree.
  static void trimKeepAlive() {
    PaintingBinding.instance.imageCache.clear();
  }

  /// Schedules [trimKeepAlive] after the current frame so it is safe to call
  /// from widget `dispose()` callbacks.
  static void scheduleTrimKeepAlive() {
    if (_trimScheduled) return;
    _trimScheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _trimScheduled = false;
      trimKeepAlive();
    });
  }

  /// Clears raster and SVG caches (optionally including live raster refs).
  static void clearAll({bool includeLive = false}) {
    PaintingBinding.instance.imageCache.clear();
    if (includeLive) {
      PaintingBinding.instance.imageCache.clearLiveImages();
    }
    svg.cache.clear();
  }

  /// Maps avatar radii onto three shared pixel buckets (`64`, `128`, `256`) so
  /// the same avatar URL is fetched and cached once across headers, replies,
  /// sidebars, member rows, and profile cards.
  static int avatarBucket(double radius) {
    if (radius <= 18) return 64;
    if (radius <= 34) return 128;
    return 256;
  }

  /// Rounds a requested pixel size up to a shared cache bucket, clamped to
  /// `[min, max]`.
  static int quantize(int px, {int min = 64, int max = 1024}) {
    final target = px < min ? min : (px > max ? max : px);
    for (final bucket in _buckets) {
      if (bucket >= target) {
        return bucket > max ? max : bucket;
      }
    }
    return max;
  }

  /// Wraps a [NetworkImage] in a non-upscaling [ResizeImage] using
  /// [ResizeImagePolicy.fit] so aspect ratio and multi-frame GIF/WebP
  /// animation are preserved while bounding decoded RGBA memory.
  static ImageProvider<Object> boundedNetworkProvider(
    String url, {
    int? maxWidth,
    int? maxHeight,
  }) {
    return boundedProvider(
      NetworkImage(url),
      maxWidth: maxWidth,
      maxHeight: maxHeight,
    );
  }

  /// Wraps any [ImageProvider] in a non-upscaling [ResizeImage] using
  /// [ResizeImagePolicy.fit] when at least one dimension bound is provided.
  static ImageProvider<Object> boundedProvider(
    ImageProvider<Object> provider, {
    int? maxWidth,
    int? maxHeight,
  }) {
    if (maxWidth == null && maxHeight == null) {
      return provider;
    }
    return ResizeImage(
      provider,
      width: maxWidth,
      height: maxHeight,
      policy: ResizeImagePolicy.fit,
      allowUpscaling: false,
    );
  }
}

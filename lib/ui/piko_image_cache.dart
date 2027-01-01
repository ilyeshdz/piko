import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// Shared cache tuning, decode-size bucketing, and bounded image providers
/// so static images, animated GIFs/WebPs, and SVGs stay lean on desktop RAM.
abstract final class PikoImageCache {
  static const int defaultMaxEntries = 96;
  static const int defaultMaxBytes = 16 << 20;
  // The bundled Fluent emoji set contains hundreds of separate SVGs. Keep
  // enough compiled vectors resident to avoid reparsing them during fast
  // picker scrolling, while retaining a bounded memory budget.
  static const int defaultSvgMaxEntries = 256;
  static const int defaultSvgMaxBytes = 8 << 20;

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

  /// Drops offscreen keep-alive raster entries and compiled SVG cache entries
  /// when the window is hidden, minimized, or occluded. Mounted live raster
  /// images remain retained, and SVGs re-parse on demand when visible again.
  static void trimBackgroundCaches() {
    PaintingBinding.instance.imageCache.clear();
    svg.cache.clear();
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

  /// Use a one-frame key only for paused media that may be animated.
  /// Preserve signed URLs verbatim when fetching the resource.
  static ImageProvider<Object> decorativeProvider(
    String url, {
    required bool paused,
    required int maxWidth,
    required int maxHeight,
  }) {
    if (paused) {
      final path = Uri.tryParse(url)?.path.toLowerCase() ?? '';
      if (path.endsWith('.gif') ||
          (path.endsWith('.webp') && !path.endsWith('.still.webp'))) {
        return PikoStillImage(
          NetworkImage(url),
          width: maxWidth,
          height: maxHeight,
        );
      }
    }
    return boundedNetworkProvider(
      url,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
    );
  }

  /// Wraps a [NetworkImage] in a non-upscaling [ResizeImage] using
  /// [ResizeImagePolicy.fit]. Multi-frame codecs may ignore the bounds.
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

/// A single, display-sized frame with its own cache key. Flutter's animated
/// codec ignores requested decode dimensions, even under a ResizeImage.
/// Listening to an uncached stream lets us release the full codec as soon
/// as the thumbnail is ready. Normal playback uses the original provider.
class PikoStillImage extends ImageProvider<PikoStillImage> {
  const PikoStillImage(this.source, {required this.width, required this.height})
    : assert(width > 0 && height > 0);

  final ImageProvider<Object> source;
  final int width;
  final int height;

  @override
  Future<PikoStillImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    PikoStillImage key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(_load(decode));

  Future<ImageInfo> _load(ImageDecoderCallback decode) async {
    final provider = ResizeImage(
      source,
      width: width,
      height: height,
      policy: ResizeImagePolicy.fit,
    );
    final key = await provider.obtainKey(ImageConfiguration.empty);
    final stream = provider.loadImage(key, decode);
    final first = Completer<ImageInfo>();
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        stream.removeListener(listener);
        first.complete(info);
      },
      onError: (Object error, StackTrace? stack) {
        stream.removeListener(listener);
        first.completeError(error, stack);
      },
    );
    stream.addListener(listener);
    final frame = await first.future;
    final image = frame.image;
    if (image.width <= width && image.height <= height) return frame;
    final ratio = math.min(width / image.width, height / image.height);
    final w = math.max(1, (image.width * ratio).round());
    final h = math.max(1, (image.height * ratio).round());
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawImageRect(
      image,
      ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      ui.Paint()..filterQuality = ui.FilterQuality.medium,
    );
    final picture = recorder.endRecording();
    try {
      return ImageInfo(image: await picture.toImage(w, h), scale: frame.scale);
    } finally {
      picture.dispose();
      frame.dispose();
    }
  }

  @override
  bool operator ==(Object other) =>
      other is PikoStillImage &&
      other.source == source &&
      other.width == width &&
      other.height == height;

  @override
  int get hashCode => Object.hash(source, width, height);
}

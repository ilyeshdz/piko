import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../core/network/yapin_media_url.dart';
import '../core/platform/memory_budget.dart';

/// Shared cache tuning, decode-size bucketing, Skia GPU cache caps, and
/// bounded image providers so static images, animated GIFs/WebPs, previews,
/// and SVGs stay lean on desktop RAM and GPU memory.
abstract final class PikoImageCache {
  static const int defaultMaxEntries = 56;
  static const int defaultMaxBytes = 8 << 20;
  // Skia's default desktop Metal resource cache can retain ~96–256 MiB of
  // unreferenced textures across multi-server sessions. Cap it tightly.
  static const int activeSkiaResourceCacheBytes = 12 << 20;
  static const int backgroundSkiaResourceCacheBytes = 3 << 20;
  // Compiled vector cache budget for bundled Fluent emojis and remote SVGs.
  static const int defaultSvgMaxEntries = 80;
  static const int defaultSvgMaxBytes = 3 << 20;

  static PikoMemoryBudget _budget = PikoMemoryBudget.standard;
  static PikoMemoryBudget get activeBudget => _budget;

  static const int _maxFailedVariants = 512;
  static const List<int> _buckets = <int>[
    64,
    96,
    128,
    192,
    256,
    320,
    384,
    512,
    768,
    1024,
  ];

  static final Set<String> _failedVariants = <String>{};
  static bool _trimScheduled = false;
  static bool _skiaTrimPending = false;

  /// Applies desktop RAM and GPU cache budgets to Flutter's raster [ImageCache],
  /// Skia's Metal resource cache, and `flutter_svg`'s compiled vector cache.
  static void configureCaches({PikoMemoryBudget? budget}) {
    if (budget != null) {
      _budget = budget;
    }
    PaintingBinding.instance.imageCache.maximumSize =
        _budget.imageCacheMaxEntries;
    PaintingBinding.instance.imageCache.maximumSizeBytes =
        _budget.imageCacheMaxBytes;
    setSkiaResourceCacheLimit(_budget.skiaActiveMaxBytes);
    svg.cache.maximumSize = _budget.svgMaxEntries;
    svg.cache.maximumByteSize = _budget.svgMaxBytes;
  }

  /// Sets Skia's GPU resource cache byte cap safely (no-op when unsupported).
  static void setSkiaResourceCacheLimit(int maxBytes) {
    unawaited(
      SystemChannels.skia
          .invokeMethod<void>('Skia.setResourceCacheMaxBytes', maxBytes)
          .catchError((Object _) {}),
    );
  }

  /// Restores active Skia GPU cache budget when the window returns foreground.
  static void restoreForegroundCaches() {
    setSkiaResourceCacheLimit(_budget.skiaActiveMaxBytes);
  }

  /// Drops offscreen keep-alive raster entries without touching images
  /// currently mounted in the tree, trims oversized SVG caches, and pulses
  /// Skia's cache ceiling so unreferenced Metal textures release promptly.
  static void trimKeepAlive() {
    PaintingBinding.instance.imageCache.clear();
    if (svg.cache.count > (_budget.svgMaxEntries ~/ 2)) {
      svg.cache.clear();
    }
    _pulseSkiaResourceCacheTrim();
  }

  /// Trims transient raster/SVG/Skia caches, optionally forcing full SVG
  /// eviction and keeping Skia at its low background limit under critical OS
  /// memory pressure.
  static void trimTransientCaches({
    bool clearSvg = false,
    bool aggressive = false,
  }) {
    PaintingBinding.instance.imageCache.clear();
    if (clearSvg || svg.cache.count > (_budget.svgMaxEntries ~/ 2)) {
      svg.cache.clear();
    }
    if (aggressive) {
      setSkiaResourceCacheLimit(_budget.skiaBackgroundMaxBytes);
    } else {
      _pulseSkiaResourceCacheTrim();
    }
  }

  static void _pulseSkiaResourceCacheTrim() {
    if (_skiaTrimPending) return;
    _skiaTrimPending = true;
    setSkiaResourceCacheLimit(_budget.skiaBackgroundMaxBytes);
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _skiaTrimPending = false;
      setSkiaResourceCacheLimit(_budget.skiaActiveMaxBytes);
    });
  }

  /// Drops offscreen keep-alive raster entries, compiled SVG cache entries,
  /// and lowers Skia's GPU resource cache while the window is hidden,
  /// minimized, or occluded. Mounted live raster images remain retained.
  static void trimBackgroundCaches() {
    PaintingBinding.instance.imageCache.clear();
    svg.cache.clear();
    setSkiaResourceCacheLimit(_budget.skiaBackgroundMaxBytes);
  }

  /// Schedules [trimKeepAlive] after the current frame so it is safe to call
  /// from widget `dispose()` callbacks or `ref.listen` transitions.
  static void scheduleTrimKeepAlive() {
    if (_trimScheduled) return;
    _trimScheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _trimScheduled = false;
      trimKeepAlive();
    });
  }

  /// Clears raster and SVG caches (optionally including live raster refs)
  /// and purges Skia's unreferenced GPU resources.
  static void clearAll({bool includeLive = false}) {
    PaintingBinding.instance.imageCache.clear();
    if (includeLive) {
      PaintingBinding.instance.imageCache.clearLiveImages();
    }
    svg.cache.clear();
    _pulseSkiaResourceCacheTrim();
  }

  /// Returns whether a derived CDN variant URL previously failed to load.
  static bool isKnownFailedVariant(String url) => _failedVariants.contains(url);

  /// Records a failed derived CDN variant URL in a bounded memo set so future
  /// loads skip directly to the original URL without repeating 404 requests.
  static void markVariantFailed(String url) {
    if (_failedVariants.length >= _maxFailedVariants &&
        !_failedVariants.contains(url)) {
      _failedVariants.remove(_failedVariants.first);
    }
    _failedVariants.add(url);
  }

  @visibleForTesting
  static void resetFailedVariantsForTest() {
    _failedVariants.clear();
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

  /// Computes a lean aspect-preserving decode bound for inline previews so
  /// thumbnails and chat images decode tightly (default long edge `<= 320 px`)
  /// and fetch matching CDN thumbnails when available.
  static ImageProvider<Object> previewProvider(
    String url, {
    required double displayWidth,
    required double displayHeight,
    int maxLongEdge = 320,
    bool paused = false,
  }) {
    final safeW = displayWidth.isFinite && displayWidth > 0
        ? displayWidth
        : maxLongEdge.toDouble();
    final safeH = displayHeight.isFinite && displayHeight > 0
        ? displayHeight
        : maxLongEdge.toDouble();
    final scale = math.min(1.0, math.min(maxLongEdge / safeW, maxLongEdge / safeH));
    final maxW = quantize((safeW * scale).round(), min: 64, max: maxLongEdge);
    final maxH = quantize((safeH * scale).round(), min: 64, max: maxLongEdge);
    if (paused) {
      return decorativeProvider(
        url,
        paused: true,
        maxWidth: maxW,
        maxHeight: maxH,
      );
    }
    return boundedNetworkProvider(url, maxWidth: maxW, maxHeight: maxH);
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
      final still = YapinMediaUrlBuilder.decorativeStill(url);
      if (still != null && !isKnownFailedVariant(still)) {
        return boundedProvider(
          PikoFallbackNetworkImage(primaryUrl: still, fallbackUrl: url),
          maxWidth: maxWidth,
          maxHeight: maxHeight,
        );
      }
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

  /// Wraps a [NetworkImage] (or verified responsive CDN variant with automatic
  /// fallback to [url]) in a non-upscaling [ResizeImage] using
  /// [ResizeImagePolicy.fit]. Multi-frame codecs may ignore the bounds.
  static ImageProvider<Object> boundedNetworkProvider(
    String url, {
    int? maxWidth,
    int? maxHeight,
  }) {
    final targetPx = math.max(maxWidth ?? 0, maxHeight ?? 0);
    final variant = targetPx > 0
        ? YapinMediaUrlBuilder.responsiveVariant(url, targetWidthPx: targetPx)
        : null;
    final ImageProvider<Object> baseProvider =
        (variant != null && !isKnownFailedVariant(variant))
        ? PikoFallbackNetworkImage(primaryUrl: variant, fallbackUrl: url)
        : NetworkImage(url);
    return boundedProvider(
      baseProvider,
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

/// Network image provider that prefers a smaller CDN variant URL and falls back
/// seamlessly to [fallbackUrl] on error while memoizing failed variants.
@immutable
class PikoFallbackNetworkImage extends ImageProvider<PikoFallbackNetworkImage> {
  const PikoFallbackNetworkImage({
    required this.primaryUrl,
    required this.fallbackUrl,
  });

  final String primaryUrl;
  final String fallbackUrl;

  @override
  Future<PikoFallbackNetworkImage> obtainKey(
    ImageConfiguration configuration,
  ) => SynchronousFuture<PikoFallbackNetworkImage>(this);

  @override
  ImageStreamCompleter loadImage(
    PikoFallbackNetworkImage key,
    ImageDecoderCallback decode,
  ) {
    final startWithFallback = PikoImageCache.isKnownFailedVariant(primaryUrl);
    return _FallbackImageStreamCompleter(
      primaryUrl: primaryUrl,
      fallbackUrl: fallbackUrl,
      startWithFallback: startWithFallback,
      decode: decode,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PikoFallbackNetworkImage &&
      other.primaryUrl == primaryUrl &&
      other.fallbackUrl == fallbackUrl;

  @override
  int get hashCode => Object.hash(primaryUrl, fallbackUrl);
}

class _FallbackImageStreamCompleter extends ImageStreamCompleter {
  _FallbackImageStreamCompleter({
    required this.primaryUrl,
    required this.fallbackUrl,
    required bool startWithFallback,
    required this.decode,
  }) {
    addOnLastListenerRemovedCallback(_detach);
    _attach(startWithFallback ? fallbackUrl : primaryUrl, isFallback: startWithFallback);
  }

  final String primaryUrl;
  final String fallbackUrl;
  final ImageDecoderCallback decode;

  ImageStreamCompleter? _activeStream;
  ImageStreamListener? _activeListener;
  bool _disposed = false;

  Future<void> _attach(String url, {required bool isFallback}) async {
    final provider = NetworkImage(url);
    NetworkImage key;
    try {
      key = await provider.obtainKey(ImageConfiguration.empty);
    } on Object catch (error, stack) {
      if (_disposed) return;
      if (!isFallback) {
        PikoImageCache.markVariantFailed(primaryUrl);
        await _attach(fallbackUrl, isFallback: true);
        return;
      }
      reportError(exception: error, stack: stack);
      return;
    }
    if (_disposed) return;

    final stream = provider.loadImage(key, decode);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (ImageInfo info, bool synchronousCall) {
        if (_disposed) {
          info.dispose();
          return;
        }
        setImage(info.clone());
      },
      onChunk: (ImageChunkEvent event) {
        if (!_disposed) reportImageChunkEvent(event);
      },
      onError: (Object error, StackTrace? stack) {
        stream.removeListener(listener);
        if (identical(_activeStream, stream)) {
          _activeStream = null;
          _activeListener = null;
        }
        if (_disposed) return;
        if (!isFallback) {
          PikoImageCache.markVariantFailed(primaryUrl);
          unawaited(_attach(fallbackUrl, isFallback: true));
          return;
        }
        reportError(exception: error, stack: stack);
      },
    );
    _activeStream = stream;
    _activeListener = listener;
    stream.addListener(listener);
  }

  void _detach() {
    _disposed = true;
    final stream = _activeStream;
    final listener = _activeListener;
    _activeStream = null;
    _activeListener = null;
    if (stream != null && listener != null) {
      stream.removeListener(listener);
    }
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
